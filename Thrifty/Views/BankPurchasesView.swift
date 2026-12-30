import SwiftUI
import UserNotifications

enum BankShortcutSetup {
    static let testTemplateURL = URL(string: "https://www.icloud.com/shortcuts/25927e87aa9045f3b009a4acb9e4e2e8")!
    static let captureTemplateURL = URL(string: "https://www.icloud.com/shortcuts/f4da9eecc5c94196bc4794fe60ada495")!
    static let templateBundleIdentifier = "jasunlichee.Thrifty.Trip"
    static var templateMatchesApp: Bool { Bundle.main.bundleIdentifier == templateBundleIdentifier }
    static let manageURL = URL(string: "shortcuts://")!
    static var usesTestTemplate: Bool { captureTemplateURL == testTemplateURL }
}

struct BankPurchaseSettingsLinks: View {
    @EnvironmentObject private var manager: FirebaseService

    var body: some View {
        Group {
            SettingsLink(name: "Bank purchases", icon: "creditcard", destination: BankPurchasesSettingsView())
                .accessibilityIdentifier("settings.bankPurchases")
            if manager.canAccessNotificationTestTools {
                SettingsLink(name: "Notification Test tools", icon: "wrench.and.screwdriver", destination: NotificationTestToolsView())
                    .accessibilityIdentifier("settings.notificationTools")
            }
        }
    }
}

struct BankPurchasesSettingsView: View {
    @EnvironmentObject private var manager: FirebaseService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var captureEnabled = false
    @State private var errorMessage: String?
    private let store = BankCaptureStore.shared

    var body: some View {
        List {
            if #available(iOS 27.0, *) {
                Section {
                    Toggle("Capture bank purchases", isOn: Binding(get: { captureEnabled }, set: setCaptureEnabled))
                        .accessibilityIdentifier("bank.capture")
                }
                if captureEnabled {
                    Section("Set up") {
                        Button("Add bank shortcut") { openURL(BankShortcutSetup.captureTemplateURL) }
                            .accessibilityIdentifier("bank.addShortcut")
                        NavigationLink(destination: BankShortcutSetupGuide()) {
                            Label("Setup guide", systemImage: "photo.on.rectangle")
                        }.accessibilityIdentifier("bank.instructions")
                        Button("Manage bank apps in Shortcuts") { openURL(BankShortcutSetup.manageURL) }
                            .accessibilityIdentifier("bank.manageApps")
                        if !BankShortcutSetup.templateMatchesApp {
                            Text("This template currently uses Thrifty Trip Test. In Shortcuts, use Capture Bank Purchase from the Thrifty app you installed.")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            } else {
                Text("Required iOS 27")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("bank.requiredVersion")
            }
        }
        .navigationTitle("Bank purchases")
        .onAppear { refresh() }
        .onChange(of: scenePhase) { if $0 == .active { refresh() } }
        .alert("Bank capture", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    private func setCaptureEnabled(_ enabled: Bool) {
        do {
            try store.configure(for: manager.currentUser, enabled: enabled)
            captureEnabled = enabled
            if enabled && !manager.isLocalPreview {
                Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) }
            }
        } catch { errorMessage = BankCaptureStore.StoreError.unavailable.localizedDescription }
    }

    private func refresh() {
        guard #available(iOS 27.0, *) else { return }
        do {
            let state = try store.snapshot()
            captureEnabled = state.enabled && state.ownerID == manager.currentUser.id
        } catch { errorMessage = BankCaptureStore.StoreError.unavailable.localizedDescription }
    }
}

struct NotificationTestToolsView: View {
    @EnvironmentObject private var manager: FirebaseService

    var body: some View {
        Group {
            if manager.canAccessNotificationTestTools {
                BankCaptureDiagnosticsView()
            } else {
                Text("Notification Test tools are not available for this account.").padding()
            }
        }
        .navigationTitle("Notification Test tools")
    }
}

private struct BankCaptureDiagnosticsView: View {
    @EnvironmentObject private var manager: FirebaseService
    @Environment(\.scenePhase) private var scenePhase
    @State private var state = BankCaptureStore.State()
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section("Capture status") {
                let pending = state.entries.filter { $0.ownerID == manager.currentUser.id && !$0.imported }.count
                Text("\(pending) captured purchase(s) awaiting sync")
                Button("Refresh and sync") { manager.importCapturedBankPurchases(); refresh() }
                    .accessibilityIdentifier("bank.diagnostics.refresh")
                Text("Captured purchases enter spending on the next app open. Calls and failed saves are not replayed automatically.")
                Text("Supported Chase and Wells Fargo purchase formats only. Citi is not verified. Declines, refunds, and security alerts create no purchase. Duplicate matching uses merchant and amount within ten minutes.")
            }
            Section("Received bank calls") {
                let receipts = state.receipts.filter { $0.ownerID == manager.currentUser.id }.suffix(20)
                if receipts.isEmpty { Text("No calls recorded for this account.").foregroundColor(.secondary) }
                ForEach(Array(receipts.reversed())) { receipt in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(receipt.receivedAt.formatted(date: .abbreviated, time: .standard)).font(.caption)
                        Text(receipt.status)
                    }
                }
            }
            Section {
                NavigationLink("Notification parser tests", destination: ChaseNotificationSetupView())
                    .accessibilityIdentifier("notification.parserTests")
            }
            if let errorMessage = errorMessage { Section { Text(errorMessage).foregroundColor(.red) } }
        }
        .onAppear { refresh() }
        .onChange(of: scenePhase) { if $0 == .active { refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: .bankCaptureStateChanged)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .bankCaptureArrived)) { _ in refresh() }
    }

    private func refresh() {
        guard manager.canAccessNotificationTestTools else { state = .init(); return }
        do { state = try BankCaptureStore.shared.snapshot(); errorMessage = nil }
        catch { errorMessage = BankCaptureStore.StoreError.unavailable.localizedDescription }
    }
}

struct BankPurchaseDestination: View {
    let purchaseID: UUID
    @EnvironmentObject private var manager: FirebaseService

    var body: some View {
        if manager.isLoading {
            ProgressView("Loading purchase…")
        } else if let purchase = manager.currentUser.months.flatMap(\.purchases).first(where: { $0.id == purchaseID }) {
            PurchaseEditSheet(purchase: Binding(get: {
                manager.currentUser.months.flatMap(\.purchases).first { $0.id == purchaseID } ?? purchase
            }, set: { replacement in
                for month in manager.currentUser.months.indices {
                    if let index = manager.currentUser.months[month].purchases.firstIndex(where: { $0.id == purchaseID }) {
                        manager.currentUser.months[month].purchases[index] = replacement
                        return
                    }
                }
            }))
        } else {
            Text("This purchase is not available in the current account.").padding()
        }
    }
}


struct BankShortcutSetupGuide: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private let steps: [(title: String, detail: String, image: String)] = [
        ("Add the shortcut", "Open the shared template and tap Add Shortcut at the bottom. Its name is Thrifty Bank Notification.", "BankSetupAdd"),
        ("Tap Edit", "Open Thrifty Bank Notification in Shortcuts, then tap Edit in the top-right corner.", "BankSetupEdit"),
        ("Tap the blue App field", "Under When I receive a notification, tap App. Leave Capture bank purchase from Body unchanged.", "BankSetupApp"),
        ("Choose your bank apps", "Search for Chase or Wells Fargo, select the apps you use, then close the picker. You can choose more than one. Other banks are not yet verified.", "BankSetupBanks"),
        ("Turn the automation on", "Enable the notification automation in Shortcuts. If you see Automation is turned off, setup is not finished—the banner should disappear. Allow running while locked if prompted.", "BankSetupEnable")
    ]

    var body: some View {
        VStack(spacing: 12) {
            Text("Step \(page + 1) of \(steps.count)")
                .font(.caption).foregroundStyle(.secondary)
            TabView(selection: $page) {
                ForEach(steps.indices, id: \.self) { index in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(steps[index].title).font(.title2.weight(.semibold))
                            Text(steps[index].detail).font(.body)
                            if index == 0 {
                                Button("Add bank shortcut") { openURL(BankShortcutSetup.captureTemplateURL) }
                                    .buttonStyle(.borderedProminent)
                            }
                            if index == steps.count - 1 {
                                Text("Check setup with your next purchase alert. The Play button has no notification text to capture.")
                                    .font(.callout).foregroundStyle(.secondary)
                                Text("After setup, wait for your next bank purchase alert, then open Thrifty to sync the captured purchase. Unlock once after restarting your iPhone.")
                                    .font(.callout).foregroundStyle(.secondary)
                                Text("The screenshot below shows the off banner to look for. It is not the completed state.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Image(steps[index].image)
                                .resizable().scaledToFit()
                                .frame(maxWidth: 340)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("Shortcuts screenshot: " + steps[index].title)
                        }
                        .padding(.horizontal, 20).padding(.bottom, 40)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            HStack {
                if page > 0 { Button("Back") { page -= 1 } }
                Spacer()
                if page < steps.count - 1 { Button("Next") { page += 1 }.buttonStyle(.borderedProminent) }
                else { Button("Done") { dismiss() }.buttonStyle(.borderedProminent) }
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .navigationTitle("Bank purchases setup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Open Shortcuts") { openURL(BankShortcutSetup.manageURL) }
            }
        }
    }
}
