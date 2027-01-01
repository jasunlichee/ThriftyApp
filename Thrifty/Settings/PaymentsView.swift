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
            if let error = manager.paymentSyncError {
                Section { Text(error).font(.caption).foregroundStyle(.secondary) }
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
        manager.currentUser.removePayments(ids)
        manager.saveData()
    }
}

struct PaymentBankIcon: View {
    let bank: String?
    var body: some View {
        Group {
            if let brand = BankBrand.matching(bank) {
                Image(brand.assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(brand.name)
            } else {
                Image(systemName: "creditcard")
                    .font(.system(size: 22))
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 36, height: 36)
    }
}

struct RecurringPaymentIcon: View {
    let payment: ScheduledPayment
    @EnvironmentObject private var manager: FirebaseService

    var body: some View {
        let brand = RecurringServiceBrand.matching(payment.merchant ?? payment.name)
        let logo = payment.logo ?? brand?.id
        let category = payment.category ?? MoneyboardClassifier.category(for: payment.merchant ?? payment.name) ?? "Monthly"
        let appearance = manager.currentUser.categoryAppearance(for: category)
        Group {
            if let asset = RecurringServiceBrand.assetName(logo) {
                Image(asset).renderingMode(.original).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(brand?.name ?? payment.name)
                    .accessibilityIdentifier("payment.serviceLogo." + (logo ?? ""))
            } else {
                Image(systemName: appearance.icon)
                    .resizable().scaledToFit().frame(width: 20, height: 20)
                    .frame(width: 36, height: 36)
                    .foregroundStyle(appearance.foregroundColor)
                    .background(appearance.color, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(category)
            }
        }.frame(width: 36, height: 36)
    }
}

private struct PaymentRow: View {
    let payment: ScheduledPayment
    var body: some View {
        HStack(spacing: 12) {
            if payment.kind == .card {
                PaymentBankIcon(bank: payment.bank)
            } else {
                RecurringPaymentIcon(payment: payment)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(payment.displayName).font(.headline)
                if !payment.isActive {
                    Text("Paused").font(.caption).foregroundColor(.secondary)
                } else if let due = payment.nextDueDate() ?? payment.anchorDate() {
                    Text(payment.frequency == .monthly
                         ? "Monthly · Due \(due.formatted(.dateTime.month(.abbreviated).day()))"
                         : "Due \(due.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundColor(.secondary)
                } else {
                    Text(payment.kind == .card ? "Set a monthly due day" : "Set a payment date")
                        .font(.caption).foregroundColor(.secondary)
                }
                if payment.isMoneyboardDetected {
                    Text("Detected in Moneyboard")
                        .font(.caption2).foregroundStyle(.secondary)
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
    @State private var monthlyDay = PaymentDates.calendar.component(.day, from: Date())
    @State private var frequency: PaymentFrequency = .monthly
    @State private var active = true
    @State private var initialized = false
    private let banks = BankBrand.all.map(\.name) + ["Citi Costco"]
    private var usesMonthlyDay: Bool { kind == .card || frequency == .monthly }

    private var scheduledDueDate: String? {
        guard hasDate else { return nil }
        if usesMonthlyDay {
            return PaymentDates.monthlyAnchor(day: monthlyDay, preserving: existing?.dueDate)
        }
        return PaymentDates.isoString(dueDate)
    }

    private var draft: ScheduledPayment? {
        let amount = amountText.isEmpty ? nil : Purchase.validAmount(amountText)
        guard amountText.isEmpty || amount != nil else { return nil }
        let bank = bank.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = card.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind == .card, existing == nil, (bank.isEmpty || card.count != 4) { return nil }
        var result = ScheduledPayment(id: existing?.id ?? UUID(), kind: kind,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            bank: bank.isEmpty ? nil : bank, card: card.isEmpty ? nil : card,
            amountMinor: amount.map { Int(($0 * 100).rounded()) }, dueDate: scheduledDueDate,
            frequency: kind == .card ? .monthly : frequency, isActive: active,
            statementClose: existing?.statementClose, sourceKey: existing?.sourceKey,
            category: existing?.category, logo: existing?.logo, moneyboardOverrides: existing?.moneyboardOverrides,
            merchant: existing?.merchant)
        result.preserveLocalEdits(comparedTo: existing)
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
            Section(usesMonthlyDay ? "Monthly due date" : "Due date") {
                if kind == .recurring {
                    Picker("Repeats", selection: $frequency) {
                        ForEach(PaymentFrequency.allCases) { Text($0.title).tag($0) }
                    }.accessibilityIdentifier("payment.frequency")
                }
                Toggle(usesMonthlyDay ? "Set monthly due day" : "Set payment date", isOn: $hasDate)
                    .accessibilityIdentifier("payment.hasDate")
                if hasDate {
                    if usesMonthlyDay {
                        MonthlyDueDayWheel(day: $monthlyDay)
                    } else {
                        DatePicker("Payment date", selection: $dueDate, displayedComponents: [.date])
                    }
                }
                if kind == .recurring {
                    Toggle("Active", isOn: $active)
                }
                if usesMonthlyDay && hasDate {
                    Text(monthlyDay > 28
                         ? "Repeats automatically every month. Shorter months use their last day."
                         : "Repeats automatically every month.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if existing?.isMoneyboardMonthly == true {
                Section { Text("From Moneyboard. Your edits here are kept when syncing.").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .scrollDismissesKeyboard(.interactively)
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
                monthlyDay = PaymentDates.calendar.component(.day, from: dueDate)
                frequency = existing.frequency; active = existing.isActive
            }
        }
    }
}

private struct MonthlyDueDayWheel: View {
    @Binding var day: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Every month on day \(day)")
                .font(.subheadline).foregroundStyle(.secondary)
            Picker("Monthly due day", selection: $day) {
                ForEach(1...31, id: \.self) { number in
                    Text("\(number)").tag(number)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(height: 216)
            .clipped()
            .accessibilityIdentifier("payment.monthlyDay")
        }
    }
}
