import SwiftUI

struct ChaseNotificationSetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var state = ChasePOCStore.Snapshot()
    @State private var selectedSample = 0
    @State private var result = "No test run yet."
    @State private var storeError = false
    @State private var confirmReset = false

    private let store = ChasePOCStore.shared

    var body: some View {
        List {
            Section("Local proof of concept") {
                Text("Chase notification test").font(.headline)
                Text("All entries here are test-only and stay on this device. They never affect spending totals or Firebase. No real notification text is saved or logged by Thrifty.")
                Text("No Chase account connection is created. This action cannot verify which app supplied its text.")
                Toggle("Enable local test capture", isOn: Binding(
                    get: { state.captureEnabled },
                    set: { enabled in update { try store.setCaptureEnabled(enabled) } }
                ))
                .disabled(storeError)
                .accessibilityIdentifier("chase.captureEnabled")
                Text("Off by default. Needed only for the Shortcuts action; synthetic samples work while capture is off. This setting is device-wide, not tied to a Thrifty account.")
            }
            Section("Background capture") {
                Text("The action can save parsed test entries while locked after the first unlock following a restart. Open this updated screen once while unlocked to prepare existing inbox files.")
                Text("Entries remain encrypted on disk, but this test inbox stays accessible to the app during subsequent locks. Capture must still be enabled above. Shortcuts controls whether the trigger runs and supplies readable notification text.")
                if let run = state.lastShortcutRun {
                    Text("Last shortcut run: \(run.receivedAt.formatted(date: .abbreviated, time: .standard))")
                    Text(run.outcome.message).accessibilityIdentifier("chase.lastShortcutStatus")
                } else {
                    Text("No shortcut run recorded yet.")
                }
                Text("There is no automatic retry for events iOS never delivers or for failed saves. Accepted test entries are saved immediately and can be viewed after unlocking.")
            }
            Section("Received shortcut calls") {
                let runs = state.recentShortcutRuns ?? state.lastShortcutRun.map { [$0] } ?? []
                Text("These are calls received from Shortcuts while capture is enabled, including alerts that could not be parsed. Raw notification text is not retained. This is separate from successfully parsed purchase entries.")
                if runs.isEmpty {
                    Text("No shortcut call recorded yet.").foregroundColor(.secondary)
                }
                ForEach(Array(runs.enumerated().reversed()), id: \.offset) { _, run in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(run.receivedAt.formatted(date: .abbreviated, time: .standard)).font(.caption)
                        Text(run.outcome.message)
                    }
                }
                Text("Shows the latest 20 received calls. A bank notification can appear on your phone without Shortcuts delivering it to this action.").font(.caption)
            }
            Section("Try synthetic alerts") {
                Picker("Sample", selection: $selectedSample) {
                    ForEach(ChaseSyntheticFixtures.examples.indices, id: \.self) { index in
                        Text(ChaseSyntheticFixtures.examples[index].name).tag(index)
                    }
                }
                Text(ChaseSyntheticFixtures.examples[selectedSample].text).font(.caption)
                Button("Run selected sample") {
                    update {
                        result = try store.process(ChaseSyntheticFixtures.examples[selectedSample].text, source: .synthetic).message
                    }
                }
                Button("Run all synthetic cases") {
                    update {
                        try store.clear(source: .synthetic)
                        var outcomes: [ChasePOCStore.Outcome] = []
                        for example in ChaseSyntheticFixtures.examples {
                            outcomes.append(try store.process(example.text, source: .synthetic))
                        }
                        let queued = outcomes.filter { $0 == .queued }.count
                        let duplicates = outcomes.filter { $0 == .possibleDuplicate }.count
                        result = "\(outcomes.count) synthetic cases: \(queued) queued, \(duplicates) possible duplicate, \(outcomes.count - queued - duplicates) not saved."
                    }
                }
                .accessibilityIdentifier("chase.runSamples")
                Text(result).accessibilityIdentifier("chase.result")
            }
            Section("Observed bank-format samples") {
                Button("Run Chase format sample") {
                    update { result = try store.process(ChaseSyntheticFixtures.observedChase, source: .synthetic).message }
                }
                Button("Run Wells Fargo format sample") {
                    update { result = try store.process(ChaseSyntheticFixtures.observedWells, source: .synthetic).message }
                }
                Text("These samples use fake merchants, amounts, dates, and card suffixes. They test parsing only; they do not replay old notifications or prove that an automation ran.")
            }
            Section("Set up Shortcuts on your iPhone") {
                Link("Install notification test shortcut", destination: BankShortcutSetup.testTemplateURL)
                Text("This shared template requires Thrifty Chase Test. Its Body input is already connected. After adding it, edit Automation → Notification and select your bank app, then enable the trigger and allow running while locked. The template creates test entries only.")
                Text("To track real spending, use Capture Bank Purchase from regular Thrifty instead. This test template does not add real purchases.")
                DisclosureGroup("Set up manually") {
                Text("1. On iOS 27 or later, create a shortcut and add Automation → Notification. Select the Chase app. Add a purchase-message filter if available.")
                Text("2. Add Thrifty’s Test Chase Notification action. Map Notification text to the trigger’s Message/Body text variable. Under the action’s optional fields, map Notification title to Title and Notification subtitle to Subtitle if available. If the text is not offered or is blank, stop: a trigger alone is not proof that Chase content is available.")
                Text("3. Enable local test capture above. First test the action manually using the synthetic purchase shown here as a Text action. The result should queue one Shortcut test entry. Run it again to check duplicate handling.")
                Text("4. Replace the synthetic Text action with the live notification message variable. Select Run Immediately if offered and approve system permissions once while unlocked. Remove Show Content, Show Result, Quick Look, or other steps that display UI for the unattended test.")
                Text("5. Lock your iPhone after its first unlock, wait for a normal Chase purchase alert, then unlock and refresh here. Check Last shortcut run even if no entry was added. Verify the merchant and amount against Chase. A notification is not a settled bank transaction.")
                Button("Open Shortcuts") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
                }
                Text("Thrifty cannot select notification sources or enable personal automations for you. Older iOS versions can test the action manually, but may lack the Notification trigger.")
            }
            Section("Parsing limits") {
                Text("The parser supports the observed Chase card-product/date and Wells Fargo purchase/threshold shapes, plus the original synthetic formats. Citi remains unverified. Dollar amounts are interpreted as USD for this US-Chase test; this is not a currency detector. Supported purchase wording only. Declines, reversals, refunds, payments, security alerts, ambiguous amounts, and unknown formats create no entry. The supported Wells Fargo alert threshold is parsed separately from the purchase amount. Partial or localized alerts may be rejected.")
                Text("Matching merchant and amount within 10 minutes is a possible duplicate. Two legitimate identical purchases can match too. There is no bank transaction ID, card/account storage, automatic categorization, or approval into real purchases.")
            }
            entriesSection("Synthetic samples", source: .synthetic)
            entriesSection("Shortcut test inbox", source: .shortcut)
            Section("Local data controls") {
                Button("Refresh local inbox") { refresh() }
                Button("Clear all local tests and disable capture", role: .destructive) { confirmReset = true }
                Text("Clearing entries also clears duplicate history. At most 200 test entries are retained. Thrifty excludes this protected test directory from device backups; Shortcuts and iOS have their own privacy and sync behavior.")
                if storeError { Text(ChasePOCStore.StoreError.unavailable.localizedDescription).foregroundColor(.red) }
            }
        }
        .navigationTitle("Chase test")
        .onAppear { refresh() }
        .onChange(of: scenePhase) { if $0 == .active { refresh() } }
        .confirmationDialog("Delete all local Chase tests? Capture will be disabled.", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Clear local tests", role: .destructive) { update { try store.reset(); result = "Local tests cleared. Capture is off." } }
        }
    }

    private func entriesSection(_ title: String, source: ChasePOCStore.Source) -> some View {
        Section(title) {
            let entries = state.entries.filter { $0.source == source }
            if entries.isEmpty { Text("No test entries.").foregroundColor(.secondary) }
            ForEach(entries.reversed()) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.merchant).font(.headline)
                    Text("\(entry.currency) \(entry.amountMinor / 100).\(String(format: "%02d", entry.amountMinor % 100)) · Uncategorized · Test only")
                    Text("Received \(entry.receivedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption)
                }
            }
        }
    }

    private func refresh() {
        do { state = try store.snapshot(); storeError = false }
        catch { storeError = true; state = .init() }
    }

    private func update(_ work: () throws -> Void) {
        do { try work(); refresh() }
        catch { storeError = true; result = ChasePOCStore.StoreError.unavailable.localizedDescription }
    }
}
