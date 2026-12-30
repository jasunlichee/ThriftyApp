import SwiftUI

struct MonthCard: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var purchases: [Purchase]
    @Binding var month: Month
    var showsChevron = true
    var spendingOverride: Double? = nil
    var showsBudgetDifference = true
    var budgetOverride: Double? = nil
    var headerAccessory: String? = nil
    var minimumHeight: CGFloat = 0
    var usesNeutralBackground = false

    private var spent: Double { spendingOverride ?? Month.moneySpent(for: month) }
    private var limit: Double { budgetOverride ?? month.budget }
    private var remaining: Double { limit - spent }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(month.month + " " + Month.getyear(for: month.startDate))
                    .font(.headline)
                Spacer()
                if let headerAccessory {
                    Text(headerAccessory).font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .hidden().accessibilityHidden(true)
                } else if showsChevron { Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spent").font(.caption)
                    Text("$" + Purchase.toString(for: spent)).font(.title2.weight(.semibold))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Budget").font(.caption)
                    Text("$" + Purchase.toString(for: limit)).font(.headline)
                }
            }
            if showsBudgetDifference {
                HStack {
                    Text("$" + Purchase.toString(for: abs(remaining)) + (remaining < 0 ? " over budget" : " under budget"))
                        .font(.caption.weight(.semibold))
                    Spacer()
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
        .foregroundStyle(usesNeutralBackground && scheme == .dark ? Color.white : Color.black)
        .background(usesNeutralBackground ? Theme.settingsSurface(dark: scheme == .dark) : (spent > limit ? Theme.pred : Theme.pgreen).mainColor, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
    }
}
