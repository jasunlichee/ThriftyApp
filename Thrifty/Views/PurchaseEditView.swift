//
//  NewPurchaseView.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import SwiftUI


struct PurchaseEditView: View {
    @Binding var purchase: Purchase
    @Binding var amount: Double?
    
    @EnvironmentObject var firestoreManager: FirebaseService
    @State private var amountText = ""
    @State private var initialDate: Date?
    @State private var newCategory = ""
    @State private var categoryError = false
    private var categories: [String] {
        Array(Set(firestoreManager.currentUser.categories + (purchase.category.isEmpty ? [] : [purchase.category]))).sorted()
    }
    
    let gridLayout = [
        GridItem(.flexible(), spacing: 30),
        GridItem(.flexible(), spacing: 30)
    ]

    var body: some View {
        let date = initialDate ?? purchase.date
        let start = Calendar.current.dateInterval(of: .month, for: date)!.start
        let end = Calendar.current.date(byAdding: .month, value: 1, to: start)!.addingTimeInterval(-1)
        Form {
            Section(header: Text("Purchase Info")){
                TextField("Item Purchased", text: $purchase.name).accessibilityIdentifier("purchase.name")
                TextField("Amount (USD)", text: $amountText).accessibilityIdentifier("purchase.amount")
                    .keyboardType(.decimalPad)
                    .onChange(of: amountText) { amount = Purchase.validAmount($0) }
                if !amountText.isEmpty && Purchase.validAmount(amountText) == nil {
                    Text("Enter a positive amount with up to two decimal places.")
                        .foregroundColor(.red)
                }
                DatePicker(
                        "Purchase Date",
                        selection: $purchase.date,
                        in: start...end,

                        displayedComponents: [.date]
                    )

                }
            Section(header: Text("Category")) {
                NavigationLink("Manage categories") { CategorySettingsView() }
                HStack {
                    TextField("New category", text: $newCategory)
                    Button("Add") {
                        if firestoreManager.currentUser.addCategory(newCategory) {
                            let name = firestoreManager.currentUser.categories.first {
                                $0.caseInsensitiveCompare(newCategory.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                            } ?? "Uncategorized"
                            purchase.changeCategory(to: name, appearance: firestoreManager.currentUser.categoryAppearance(for: name))
                            newCategory = ""
                            categoryError = false
                            firestoreManager.saveData()
                        } else { categoryError = true }
                    }.buttonStyle(.borderless)
                }
                if categoryError { Text("Use a unique category name of 1–40 characters.").foregroundColor(.red) }
                LazyVGrid(columns: gridLayout, spacing: 20) {
                    ForEach(categories, id: \.self) { category in
                        Button(action: {
                            purchase.changeCategory(to: category, appearance: firestoreManager.currentUser.categoryAppearance(for: category))
                        }) {
                            CategoryView(category: category, appearance: firestoreManager.currentUser.categoryAppearance(for: category))
                                .background(
                                    purchase.category == category ? Color.blue.opacity(0.4) : Color.clear
                                )
                                .cornerRadius(10)
                                .foregroundColor(.black)
                        }
                        .accessibilityIdentifier("purchase.category.\(category)")
                        .buttonStyle(BorderlessButtonStyle())
                        .shadow(color: purchase.category == category ? Color.blue.opacity(0.7) : Color.clear, radius: 10, x: 0, y: 4)
                    }
                }

            }
            
        }
        .onAppear {
            if !purchase.category.isEmpty && !firestoreManager.currentUser.categories.contains(purchase.category) {
                let savedCategory = firestoreManager.currentUser.months.flatMap(\.purchases)
                    .first { $0.id == purchase.id }?.category ?? "Uncategorized"
                purchase.changeCategory(to: savedCategory, appearance: firestoreManager.currentUser.categoryAppearance(for: savedCategory))
            }
            if initialDate == nil {
                initialDate = purchase.date
                if let amount = amount { amountText = Purchase.toString(for: amount) }
            }
        }
    }
}

#Preview {
    
    PurchaseEditView(purchase: .constant(Purchase.emptyPurchase), amount: .constant(nil))
}
