//
//  PurchaseCard.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import SwiftUI

struct PurchaseCard: View {
    let purchase: Purchase
    var showsChevron = false
    @EnvironmentObject private var manager: FirebaseService
    private var appearance: CategoryAppearance { manager.currentUser.categoryAppearance(for: purchase.category) }
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: appearance.icon)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            Text(purchase.name)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            VStack {
                Text(formattedDate(purchase.date))
                    .frame(maxWidth: 80, alignment: .trailing)
                Text("$" + Purchase.toString(for: purchase.cost))
                    .frame(maxWidth: 80, alignment: .trailing)
            }
            .font(.caption)
            if showsChevron {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(appearance.color)
        .foregroundStyle(appearance.foregroundColor)
        .cornerRadius(10)
        .contentShape(Rectangle())
    }
    
    func formattedDate(_ date: Date) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .short
        dateFormatter.timeStyle = .none
        return dateFormatter.string(from: date)
    }
}

struct PurchaseCard_Previews: PreviewProvider {
    static var purchase = Purchase.sampleData4[1]
    static var previews: some View {
        PurchaseCard(purchase: purchase).environmentObject(FirebaseService(previewUser: .sampleUser))
    }
}
