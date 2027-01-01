import SwiftUI

struct HistoryPurchaseView: View {
    @Binding var month: Month
    @EnvironmentObject private var manager: FirebaseService
    var body: some View {
        DetailView(purchases: $month.purchases, month: $month,
                   billIDs: manager.currentUser.monthlyBillIDs(in: month.purchases), hidesBillPurchases: true)
    }
}
