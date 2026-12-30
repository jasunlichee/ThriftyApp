//
//  BudgetSetting.swift
//  Thrifty
//
//  Created by Jason Li on 11/7/24.
//

import SwiftUI
import Firebase
import FirebaseAuth
import FirebaseFirestore

struct BudgetSetting: View {
    @Binding var budget: Double
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var firestoreManager: FirebaseService
    
    @State private var amountText = ""
    
    var body: some View {
        VStack {
            Text("Monthly Budget")
                .font(.title)
                .padding()
            
            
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
                firestoreManager.saveData()
                dismiss()
            }) {
                Text("Save")
            }
            .disabled(Purchase.validAmount(amountText, allowZero: true) == nil)
            .padding()
            if !amountText.isEmpty && Purchase.validAmount(amountText, allowZero: true) == nil {
                Text("Enter zero or a positive amount with up to two decimal places.").foregroundColor(.red)
            }
            
        }
        .onAppear{
            amountText = Purchase.toString(for: budget)
        }
        
        
        

        
    }
}

struct BudgetSetting_Previews: PreviewProvider {
    
    static var previews: some View {
        let firePreview = FirebaseService()
        BudgetSetting(budget: .constant(20.0)).environmentObject(firePreview)
    }
}
