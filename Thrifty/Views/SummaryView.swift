import SwiftUI

struct SummaryView: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var purchases: [Purchase]
    @Binding var month: Month
    @Binding var budget: Double
    var billIDs: Set<String> = []

    private var uncategorizedCount: Int { purchases.filter(\.isUncategorized).count }
    private var badgeText: String { "\(uncategorizedCount) uncategorized" }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: PurchaseStatusFilter.categorized) {
                MonthCard(purchases: $purchases, month: $month,
                          spendingOverride: Month.spendingOutsideBills(purchases, billIDs: billIDs),
                          showsBudgetDifference: false, budgetOverride: budget,
                          headerAccessory: uncategorizedCount > 0 ? badgeText : nil,
                          minimumHeight: 120, usesNeutralBackground: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.purchaseDetails")
            if uncategorizedCount > 0 {
                NavigationLink(value: PurchaseStatusFilter.uncategorized) {
                    Text(badgeText).font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(scheme == .dark ? 0.12 : 0.55), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.uncategorized")
                .padding(.top, 18).padding(.trailing, 18)
            }
        }
        .foregroundStyle(scheme == .dark ? Color.white : Color.black)
    }
}
