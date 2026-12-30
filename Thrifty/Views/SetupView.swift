//
//  SetupView.swift
//  Thrifty
//
//  Created by Jason Li on 11/12/24.
//

import SwiftUI
import Foundation

struct SetupView: View {
    @Binding var budget: Double;
    @Binding var billingCycle: Date
    @Environment(\.dismiss) private var dismiss
    
    @EnvironmentObject var firestoreManager: FirebaseService
    @State private var amountText = ""
    
    var body: some View {
        VStack {
            Text("Account Setup")
                .font(.largeTitle)
            
            BudgetCard(amountText: $amountText)
                .frame(maxWidth: 480)
                .padding()
                .shadow(radius: 2)
            
            Button(action: {
                guard let amount = MonthlyBudgetInput.amount(amountText) else { return }
                budget = amount
                firestoreManager.currentUser.setMonthlyBudget(amount)
                firestoreManager.currentUser.payments = firestoreManager.currentUser.payments ?? []
                firestoreManager.currentUser.cycleSet = true
                firestoreManager.saveData()
                dismiss()
            }) {
                Text("Save")
            }
            .disabled(MonthlyBudgetInput.amount(amountText) == nil)
            .padding()

            
            
        }
        .onAppear { amountText = Purchase.toString(for: budget) }
        .toolbar{
            ToolbarItem(placement: .topBarTrailing){
                Text("")
            }
        }
    }
}

struct Setup_Previews: PreviewProvider {
    
    static var previews: some View {
        let firePreview = FirebaseService()
        SetupView(budget: .constant(40.0), billingCycle: .constant(Date())).environmentObject(firePreview)
    }
}
