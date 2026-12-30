import AppIntents
import UserNotifications
import SwiftUI

struct CaptureBankPurchaseIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Bank Purchase"
    static var description = IntentDescription("Capture supported Chase or Wells Fargo purchase text in Thrifty. Purchases enter spending when Thrifty next opens. Enable Bank purchases while signed in first. No raw notification text is retained.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    @available(iOS 26.0, *) static var supportedModes: IntentModes { .background }
    #if THRIFTY_LOCAL_CHASE_POC
    static var isDiscoverable = false
    #endif

    @Parameter(title: "Notification body") var body: String?
    @Parameter(title: "Notification title") var notificationTitle: String?
    @Parameter(title: "Notification subtitle") var subtitle: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Capture bank purchase from \(\.$body)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard !ChasePOCLaunch.isEnabled else {
            return .result(value: "Use Capture Bank Purchase in regular Thrifty. The Chase test app remains test-only.")
        }
        let result = try BankCaptureStore.shared.capture(body ?? "", title: notificationTitle, subtitle: subtitle)
        if case .captured(let entry) = result {
            await BankPurchaseNotifications.notifyIfNeeded(entry)
            await MainActor.run { NotificationCenter.default.post(name: .bankCaptureArrived, object: nil) }
        }
        return .result(value: result.message)
    }
}

enum BankPurchaseNotifications {
    static func notifyIfNeeded(_ entry: BankCaptureStore.Entry) async {
        guard entry.category == "Uncategorized" else { return }
        let content = UNMutableNotificationContent()
        content.title = "Choose a purchase category"
        content.body = "A purchase was captured in Thrifty. Tap to categorize it."
        content.sound = .default
        content.threadIdentifier = "bank-purchases"
        content.userInfo = ["bankPurchaseID": entry.id.uuidString]
        let request = UNNotificationRequest(identifier: "bank-purchase-\(entry.id.uuidString)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

extension Notification.Name {
    static let bankCaptureArrived = Notification.Name("Thrifty.bankCaptureArrived")
    static let bankCaptureStateChanged = Notification.Name("Thrifty.bankCaptureStateChanged")
}

@MainActor
final class BankPurchaseNavigation: ObservableObject {
    struct Destination: Identifiable { let id: UUID }
    static let shared = BankPurchaseNavigation()
    @Published var destination: Destination?
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let text = response.notification.request.content.userInfo["bankPurchaseID"] as? String,
           let id = UUID(uuidString: text) {
            Task { @MainActor in
                PaymentNavigation.shared.showPayments = false
                BankPurchaseNavigation.shared.destination = .init(id: id)
            }
        } else if let text = response.notification.request.content.userInfo["paymentID"] as? String,
                  UUID(uuidString: text) != nil {
            Task { @MainActor in
                BankPurchaseNavigation.shared.destination = nil
                PaymentNavigation.shared.showPayments = true
            }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
