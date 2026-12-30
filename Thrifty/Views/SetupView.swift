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
            
            BudgetCard(budget: $budget, amountText: $amountText)
                .frame(maxWidth: 300)
                .padding()
                .shadow(radius: 2)
            
            Button(action: {
                guard let amount = Purchase.validAmount(amountText, allowZero: true) else { return }
                budget = amount
                if let index = firestoreManager.currentUser.months.firstIndex(where: {
                    Calendar.current.isDate($0.startDate, equalTo: Date(), toGranularity: .month)
                }) { firestoreManager.currentUser.months[index].budget = amount }
                firestoreManager.currentUser.payments = firestoreManager.currentUser.payments ?? []
                firestoreManager.currentUser.cycleSet = true
                firestoreManager.saveData()
                dismiss()
            }) {
                Text("Save")
            }
            .disabled(Purchase.validAmount(amountText, allowZero: true) == nil)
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
