import SwiftUI

struct BudgetCard: View {
    @Binding var amountText: String
    @FocusState private var editingAmount: Bool
    private let presets = [500, 1000, 1500, 2000, 2500, 3000]
    private var amount: Double? { MonthlyBudgetInput.amount(amountText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("How much would you like to spend each month?").font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("$").foregroundStyle(.secondary)
                TextField("1,500", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($editingAmount)
                    .accessibilityLabel("Monthly budget in dollars")
                    .accessibilityIdentifier("budget.amount")
            }
            .font(.largeTitle.weight(.semibold))
            .padding(14)
            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            if let amount {
                let days = Calendar.current.range(of: .day, in: .month, for: Date())?.count ?? 30
                Text("About " + (amount / Double(days)).formatted(.currency(code: "USD")) + " per day this month")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else if !amountText.isEmpty {
                Text("Enter a valid amount, such as 1500, 1,500, or 1.5k.")
                    .font(.caption).foregroundStyle(.red)
            }
            Text("Or choose an amount").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                ForEach(presets, id: \.self) { preset in
                    Button {
                        amountText = String(preset)
                        editingAmount = false
                    } label: {
                        Text(Double(preset).formatted(.currency(code: "USD").precision(.fractionLength(0))))
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.bordered)
                    .tint(amount == Double(preset) ? Color.accentColor : .secondary)
                    .accessibilityIdentifier("budget.preset.\(preset)")
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editingAmount = false }
            }
        }
    }
}

#Preview {
    BudgetCard(amountText: .constant("1500"))
}
