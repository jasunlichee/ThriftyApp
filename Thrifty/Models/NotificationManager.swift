import Foundation
import UserNotifications
import UIKit
import Combine

@MainActor
final class NotificationsManager: ObservableObject {
    static let shared = NotificationsManager()
    private var schedulingTask: Task<Void, Never>?
    private var generation = 0
    private init() {}

    func requestPermission() {
        guard !UserDefaults.standard.bool(forKey: "hasRequestedNotificationPermission") else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in
            UserDefaults.standard.set(true, forKey: "hasRequestedNotificationPermission")
        }
    }

    func removePaymentReminders() { replacePaymentReminders(with: []) }

    func schedulePaymentReminders(for user: ThriftyUser) {
        let events = PaymentReminderPlan.events(for: user.payments ?? [], enabled: user.paymentRemindersEnabled == true)
        replacePaymentReminders(with: events)
    }

    private func replacePaymentReminders(with events: [PaymentReminder]) {
        generation += 1
        let token = generation
        let previous = schedulingTask
        schedulingTask = Task {
            await previous?.value
            guard token == generation else { return }
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            guard token == generation else { return }
            let legacy = (1...5).map { "monthlyCreditCardBillReminder-\($0)DaysBefore" }
            let owned = pending.filter { $0.identifier.hasPrefix(PaymentReminderPlan.prefix) }.map(\.identifier)
            center.removePendingNotificationRequests(withIdentifiers: owned + legacy)
            for event in events {
                guard token == generation else { return }
                let content = UNMutableNotificationContent()
                content.title = "Payment due tomorrow"
                content.body = "Open Thrifty to review your upcoming payment."
                content.sound = .default
                content.threadIdentifier = "payment-reminders"
                content.userInfo = ["paymentID": event.paymentID.uuidString]
                let components = PaymentDates.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: event.fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(identifier: event.id, content: content, trigger: trigger)
                try? await center.add(request)
            }
        }
    }

    func triggerTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Thrifty reminder"
        content.body = "Your test reminder is working."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "testNotification", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
        UNUserNotificationCenter.current().add(request)
    }

    func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

@MainActor
final class PaymentNavigation: ObservableObject {
    static let shared = PaymentNavigation()
    @Published var showPayments = false
}
