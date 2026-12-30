import SwiftUI

struct HistoryPurchaseView: View {
    @Binding var month: Month
    var body: some View {
        DetailView(purchases: $month.purchases, month: $month)
    }
}
