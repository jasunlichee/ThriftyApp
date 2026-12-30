//
//  NewPurchaseSheet.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import SwiftUI
import FirebaseAuth

struct NewPurchaseSheet: View {
    @State private var newPurchase = Purchase.emptyPurchase
    @Binding var purchases: [Purchase]
    @Binding var isPresenting: Bool
    @State var amount: Double?
    
    @EnvironmentObject var firestoreManager: FirebaseService
    
    var body: some View {
        NavigationStack{
            PurchaseEditView(purchase: $newPurchase, amount: $amount)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction){
                        Button("Cancel"){
                            isPresenting = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction){
                        Button("Add"){
                            guard let validAmount = amount, newPurchase.isValid(amount: validAmount) else { return }
                            newPurchase.cost = validAmount
                            let category = firestoreManager.currentUser.categories.contains(newPurchase.category) ? newPurchase.category : "Uncategorized"
                            newPurchase.changeCategory(to: category, appearance: firestoreManager.currentUser.categoryAppearance(for: category))
                            newPurchase.name = newPurchase.name.trimmingCharacters(in: .whitespacesAndNewlines)
                            purchases.append(newPurchase)
                            firestoreManager.saveData()
                            isPresenting = false
                            
                        }
                        .disabled(!newPurchase.isValid(amount: amount))
                    }
                }
        }
    }
}

struct NewPurchaseSheetPreview: PreviewProvider {
    
    static var previews: some View {
        let firePreview = FirebaseService()
        NewPurchaseSheet(purchases: .constant(Purchase.sampleData1), isPresenting: .constant(true)).environmentObject(firePreview)
    }
}
