import SwiftUI

struct NotificationSetting: View {
    var body: some View {
        List {
            Section {
                NavigationLink(destination: PaymentsView()) {
                    Label("Payment reminders", systemImage: "calendar.badge.clock")
                }
                Text("Choose day-before reminders for your cards and recurring payments in Payments.")
            }
            Section {
                Button("Open iPhone notification settings") { NotificationsManager.shared.openNotificationSettings() }
            }
        }
        .navigationTitle("Notifications")
    }
}
