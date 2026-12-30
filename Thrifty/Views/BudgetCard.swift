//
//  BudgetCard.swift
//  Thrifty
//
//  Created by Jason Li on 11/7/24.
//

import SwiftUI

struct BudgetCard: View {
    @Binding var budget: Double
    @Binding var amountText: String
    var body: some View {
        VStack {
            HStack{
                Text("Current:")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Text("$\(budget, specifier: "%.2f")")
                    .padding()
                
                
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: 60)
            
            
            HStack {
                Button(action: {
                    adjust(by: -50)
                }) {
                    Image(systemName: "minus.circle.fill")
                        .foregroundColor(.gray)
                        .font(.headline)
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        .frame(width: 130, height: 40)
                        .padding()
                        
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .padding()
                        .frame(maxWidth: 200)
                        .multilineTextAlignment(.center)
                }
                Button(action: {
                    adjust(by: 50)
                }) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(.gray)
                        .font(.headline)
                    
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: 60)
            .cornerRadius(10)
            
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(10)
    }

    private func adjust(by delta: Double) {
        guard let amount = Purchase.validAmount(amountText, allowZero: true) else { return }
        let value = min(999_999_999.99, max(0, amount + delta))
        amountText = Purchase.toString(for: value)
    }
}

#Preview {
    BudgetCard(budget: .constant(200.0), amountText: .constant("100.00"))
}
