import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct PaymentsView: View {
    @EnvironmentObject private var manager: FirebaseService
    @State private var showImporter = false
    @State private var importMessage: String?
    @State private var notificationsDenied = false

    private var cards: [ScheduledPayment] { items(.card) }
    private var recurring: [ScheduledPayment] { items(.recurring) }

    var body: some View {
        List {
            Section {
                Toggle("Notify me one day before", isOn: Binding(
                    get: { manager.currentUser.paymentRemindersEnabled == true },
                    set: { enabled in
                        manager.currentUser.paymentRemindersEnabled = enabled
                        manager.saveData()
                        if enabled && !manager.isLocalPreview {
                            Task {
                                notificationsDenied = !((try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false)
                                NotificationsManager.shared.schedulePaymentReminders(for: manager.currentUser)
                            }
                        }
                    }))
                    .accessibilityIdentifier("payments.reminders")
                if manager.currentUser.paymentRemindersEnabled == true {
                    Text("At 10 AM the day before each payment.").font(.caption).foregroundColor(.secondary)
                }
                if notificationsDenied {
                    Button("Enable notifications in Settings") { NotificationsManager.shared.openNotificationSettings() }
                }
            }
            Section("Cards") {
                ForEach(cards) { payment in
                    NavigationLink(destination: PaymentEditorView(existing: payment, kind: .card)) { PaymentRow(payment: payment) }
                }
                .onDelete { remove($0, from: cards) }
                NavigationLink(destination: PaymentEditorView(kind: .card)) {
                    Label("Add card", systemImage: "plus.circle")
                }.accessibilityIdentifier("payments.addCard")
            }
            Section("Recurring payments") {
                ForEach(recurring) { payment in
                    NavigationLink(destination: PaymentEditorView(existing: payment, kind: .recurring)) { PaymentRow(payment: payment) }
                }
                .onDelete { remove($0, from: recurring) }
                NavigationLink(destination: PaymentEditorView(kind: .recurring)) {
                    Label("Add recurring payment", systemImage: "plus.circle")
                }.accessibilityIdentifier("payments.addRecurring")
            }
        }
        .navigationTitle("Payments")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Import Moneyboard data") { showImporter = true }
                } label: { Label("More", systemImage: "ellipsis.circle") }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessible = url.startAccessingSecurityScopedResource()
                defer { if accessible { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey])
                guard (values.fileSize ?? 0) <= 10_000_000 else { throw MoneyboardPaymentsImport.ImportError.invalid }
                var user = manager.currentUser
                let report = try MoneyboardPaymentsImport.apply(Data(contentsOf: url), to: &user)
                manager.currentUser = user
                manager.saveData()
                importMessage = report.message
            } catch {
                if (error as? CocoaError)?.code != .userCancelled {
                    importMessage = MoneyboardPaymentsImport.ImportError.invalid.localizedDescription
                }
            }
        }
        .alert("Moneyboard import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("OK", role: .cancel) { importMessage = nil }
        } message: { Text(importMessage ?? "") }
    }

    private func items(_ kind: PaymentKind) -> [ScheduledPayment] {
        (manager.currentUser.payments ?? []).filter { $0.kind == kind }.sorted {
            let first = $0.nextDueDate() ?? .distantFuture
            let second = $1.nextDueDate() ?? .distantFuture
            return first == second ? $0.displayName < $1.displayName : first < second
        }
    }
    private func remove(_ offsets: IndexSet, from items: [ScheduledPayment]) {
        let ids = Set(offsets.map { items[$0].id })
        manager.currentUser.payments?.removeAll { ids.contains($0.id) }
        manager.saveData()
    }
}

private struct PaymentRow: View {
    let payment: ScheduledPayment
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: payment.kind == .card ? "creditcard" : "repeat")
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(payment.displayName).font(.headline)
                if !payment.isActive {
                    Text("Paused").font(.caption).foregroundColor(.secondary)
                } else if let due = payment.nextDueDate() ?? payment.anchorDate() {
                    Text("Due \(due.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundColor(.secondary)
                } else {
                    Text("Set a payment date").font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            if let amount = payment.amountMinor {
                Text("$" + Purchase.toString(for: Double(amount) / 100)).font(.subheadline)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct PaymentEditorView: View {
    var existing: ScheduledPayment? = nil
    let kind: PaymentKind
    @EnvironmentObject private var manager: FirebaseService
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bank = ""
    @State private var card = ""
    @State private var amountText = ""
    @State private var hasDate = true
    @State private var dueDate = Date()
    @State private var frequency: PaymentFrequency = .monthly
    @State private var active = true
    @State private var initialized = false
    private let banks = ["Chase", "Citi Costco", "Wells Fargo"]

    private var draft: ScheduledPayment? {
        let amount = amountText.isEmpty ? nil : Purchase.validAmount(amountText)
        guard amountText.isEmpty || amount != nil else { return nil }
        let bank = bank.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = card.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind == .card, existing == nil, (bank.isEmpty || card.count != 4) { return nil }
        let result = ScheduledPayment(id: existing?.id ?? UUID(), kind: kind,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            bank: bank.isEmpty ? nil : bank, card: card.isEmpty ? nil : card,
            amountMinor: amount.map { Int(($0 * 100).rounded()) }, dueDate: hasDate ? PaymentDates.isoString(dueDate) : nil,
            frequency: kind == .card ? .monthly : frequency, isActive: active,
            statementClose: existing?.statementClose, sourceKey: existing?.sourceKey)
        return manager.currentUser.canSavePayment(result) ? result : nil
    }

    var body: some View {
        Form {
            Section(kind == .card ? "Card" : "Payment") {
                TextField(kind == .card ? "Card name (optional)" : "Payment name", text: $name)
                    .accessibilityIdentifier("payment.name")
                if kind == .card {
                    Picker("Bank", selection: $bank) {
                        Text("Choose bank").tag("")
                        ForEach(Array(Set(banks + (bank.isEmpty ? [] : [bank]))).sorted(), id: \.self) { Text($0).tag($0) }
                    }.accessibilityIdentifier("payment.bank")
                    TextField("Last four digits", text: $card).keyboardType(.numberPad)
                        .accessibilityIdentifier("payment.card")
                }
                TextField("Amount (optional)", text: $amountText).keyboardType(.decimalPad)
                    .accessibilityIdentifier("payment.amount")
                if !amountText.isEmpty && Purchase.validAmount(amountText) == nil {
                    Text("Enter a positive amount with up to two decimal places.").foregroundColor(.red)
                }
            }
            Section("Due date") {
                Toggle("Set payment date", isOn: $hasDate)
                if hasDate {
                    DatePicker("Payment date", selection: $dueDate, displayedComponents: [.date])
                }
                if kind == .recurring {
                    Picker("Repeats", selection: $frequency) {
                        ForEach(PaymentFrequency.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Active", isOn: $active)
                } else {
                    Text("Repeats monthly. A new statement can update this card’s date.").font(.caption)
                }
            }
        }
        .navigationTitle(existing == nil ? (kind == .card ? "Add card" : "Add recurring payment") : "Edit payment")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let payment = draft else { return }
                    guard manager.currentUser.savePayment(payment) else { return }
                    manager.saveData()
                    dismiss()
                }
                .disabled(draft == nil)
                .accessibilityIdentifier("payment.save")
            }
        }
        .onAppear {
            guard !initialized else { return }
            initialized = true
            if let existing = existing {
                name = existing.name; bank = existing.bank ?? ""; card = existing.card ?? ""
                amountText = existing.amountMinor.map { Purchase.toString(for: Double($0) / 100) } ?? ""
                hasDate = existing.dueDate != nil
                dueDate = existing.anchorDate() ?? Date()
                frequency = existing.frequency; active = existing.isActive
            }
        }
    }
}
