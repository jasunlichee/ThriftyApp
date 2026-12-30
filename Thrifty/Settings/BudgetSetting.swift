import SwiftUI

struct BudgetSetting: View {
    @Binding var budget: Double
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var firestoreManager: FirebaseService
    @State private var amountText = ""

    var body: some View {
        Form {
            Section {
                BudgetCard(amountText: $amountText)
            } footer: {
                Text("Applies to this month and future months. Past monthly budgets stay unchanged. Your budget is shared with Moneyboard.")
            }
        }
        .navigationTitle("Monthly Budget")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let amount = MonthlyBudgetInput.amount(amountText) else { return }
                    budget = amount
                    firestoreManager.currentUser.setMonthlyBudget(amount)
                    firestoreManager.saveData()
                    dismiss()
                }
                .disabled(MonthlyBudgetInput.amount(amountText) == nil)
                .accessibilityIdentifier("budget.save")
            }
        }
        .onAppear { amountText = Purchase.toString(for: budget) }
    }
}
