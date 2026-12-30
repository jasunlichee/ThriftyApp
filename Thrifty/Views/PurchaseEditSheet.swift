//
//  PurchaseEditSheet.swift
//  Thrifty
//
//  Created by Jason Li on 9/10/24.
//

import SwiftUI

struct PurchaseEditSheet: View {
    @Binding var purchase: Purchase
    @State var editingPurchase: Purchase
    @State var editingAmount: Double?
    @EnvironmentObject var firestoreManager: FirebaseService
    @Environment(\.dismiss) var dismiss
    
    init(purchase: Binding<Purchase>) {
        self._purchase = purchase
        let initial = purchase.wrappedValue
        _editingPurchase = State(initialValue: initial)
        _editingAmount = State(initialValue: initial.cost)
    }
    
    var body: some View {
        PurchaseEditView(purchase: $editingPurchase, amount: $editingAmount)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction){
                    Button("Done"){
                        guard let validAmount = editingAmount, editingPurchase.isValid(amount: validAmount) else { return }
                        editingPurchase.cost = validAmount
                        let category = firestoreManager.currentUser.categories.contains(editingPurchase.category) ? editingPurchase.category : "Uncategorized"
                        editingPurchase.changeCategory(to: category, appearance: firestoreManager.currentUser.categoryAppearance(for: category))
                        editingPurchase.name = editingPurchase.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        purchase = editingPurchase
                        firestoreManager.saveData()
                        dismiss()
                    }
                    .disabled(!editingPurchase.isValid(amount: editingAmount))
                }
            }
            .navigationTitle("Edit purchase")
    }
}

#Preview {
    NavigationStack { PurchaseEditSheet(purchase: .constant(Purchase.sampleData1[0])) }
}
