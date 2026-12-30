import AppIntents

struct ProcessChaseNotificationIntent: AppIntent {
    static var title: LocalizedStringResource = "Test Chase Notification"
    static var description = IntentDescription("Parse supported Chase and Wells Fargo purchase text on this iPhone and queue a local test entry. Does not add real purchases or sync to Firebase. Requires local test capture to be enabled. Can save in the background after the first device unlock following a restart.")
    static var openAppWhenRun = false
    #if !THRIFTY_LOCAL_CHASE_POC
    static var isDiscoverable = false
    #endif
    // No UI, account access, or bank credentials are used by this local-only action.
    // Shortcuts still decides whether to deliver an automation event.
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Notification text", description: "Map the Chase notification’s message text from your personal automation. Do not save a real notification as a literal in the shortcut.")
    var notificationText: String?

    @Parameter(title: "Notification title", description: "Optional: map the notification’s Title for security/decline classification. Never save real text as a literal.")
    var notificationTitle: String?

    @Parameter(title: "Notification subtitle", description: "Optional: map the notification’s Subtitle for classification.")
    var notificationSubtitle: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Test Chase notification \(\.$notificationText)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // No app authentication, network requests, logging, donations, or Firebase calls.
        return .result(value: try resultMessage(using: .shared))
    }

    func resultMessage(using store: ChasePOCStore) throws -> String {
        try store.process(notificationText ?? "", source: .shortcut,
                          title: notificationTitle, subtitle: notificationSubtitle).message
    }
}

struct ThriftyChaseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        #if !THRIFTY_LOCAL_CHASE_POC
        AppShortcut(intent: CaptureBankPurchaseIntent(),
                    phrases: ["Capture a bank purchase with \(.applicationName)"],
                    shortTitle: "Capture Bank Purchase", systemImageName: "creditcard")
        #endif
        #if THRIFTY_LOCAL_CHASE_POC
        AppShortcut(intent: ProcessChaseNotificationIntent(),
                    phrases: ["Test a Chase notification with \(.applicationName)"],
                    shortTitle: "Test Chase Notification", systemImageName: "creditcard")
        #endif
    }
}
