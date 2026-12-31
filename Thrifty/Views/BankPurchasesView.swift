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
    @State private var showingSetup = false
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
                        Button { showingSetup = true } label: {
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
        .fullScreenCover(isPresented: $showingSetup) {
            NavigationStack { BankShortcutSetupGuide() }
        }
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
                Text("Chase, Wells Fargo, and Citi have targeted purchase-format rules. Other banks use shared rules. Per-alert delivery and new format variants still need verification. Declines, refunds, and security alerts create no purchase. Duplicate matching uses merchant and amount within ten minutes.")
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

    private let steps: [(title: String, image: String, highlight: CGRect)] = [
        ("Add the shortcut", "BankSetupAdd", CGRect(x: 65, y: 2360, width: 1075, height: 165)),
        ("Tap Edit", "BankSetupEdit", CGRect(x: 950, y: 180, width: 200, height: 145)),
        ("Tap the blue App field", "BankSetupApp", CGRect(x: 235, y: 650, width: 170, height: 110)),
        ("Choose your bank apps", "BankSetupBanks", CGRect(x: 8, y: 1610, width: 1188, height: 140)),
        ("Done! Repeat this for each bank", "BankSetupEnable", .zero)
    ]

    var body: some View {
        TabView(selection: $page) {
            ForEach(steps.indices, id: \.self) { index in
                VStack(spacing: 8) {
                    Text(steps[index].title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .frame(height: 44)
                    BankSetupScreenshot(imageName: steps[index].image,
                                        highlight: steps[index].highlight,
                                        page: index, pageCount: steps.count)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if page == 0 {
                    Button("Add Shortcut") { openURL(BankShortcutSetup.captureTemplateURL) }
                } else {
                    Button("Open Shortcuts") { openURL(BankShortcutSetup.manageURL) }
                }
            }
        }
    }
}

// Crop and annotate the original screenshots in the view, without altering their UI.
private struct BankSetupScreenshot: View {
    let imageName: String
    let highlight: CGRect
    let page: Int
    let pageCount: Int
    private let sourceSize = CGSize(width: 1206, height: 2622)
    private let cropTop: CGFloat = 180

    var body: some View {
        GeometryReader { geometry in
            let croppedHeight = sourceSize.height - cropTop
            let scale = min(geometry.size.width / sourceSize.width, geometry.size.height / croppedHeight)
            let width = sourceSize.width * scale
            let height = croppedHeight * scale
            ZStack(alignment: .topLeading) {
                Image(imageName)
                    .resizable()
                    .frame(width: width, height: sourceSize.height * scale)
                    .offset(y: -cropTop * scale)
                    .accessibilityLabel("Shortcuts screenshot")
                    .accessibilityIdentifier("bank.setup.image.\(page)")
                if !highlight.isEmpty {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.yellow.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.yellow, lineWidth: 3))
                        .frame(width: highlight.width * scale, height: highlight.height * scale)
                        .offset(x: highlight.minX * scale, y: (highlight.minY - cropTop) * scale)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .clipped()
            .overlay(alignment: .bottom) {
                HStack(spacing: 7) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Circle().fill(index == page ? Color.white : Color.white.opacity(0.4))
                            .frame(width: 7, height: 7)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(Color.black.opacity(0.7)))
                .padding(.bottom, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(page + 1) of \(pageCount)")
                .accessibilityIdentifier("bank.setup.step")
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }
}
