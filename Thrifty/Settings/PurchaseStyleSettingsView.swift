import SwiftUI

struct PurchaseStyleSettingsView: View {
    @AppStorage(PurchaseListStyle.storageKey) private var storedStyle = PurchaseListStyle.iconTiles.rawValue

    static let samples = [
        Purchase(name: "Corner Café", date: Date(), cost: 12.34, category: "Dining"),
        Purchase(name: "City Market", date: Date(), cost: 48.90, category: "Grocery")
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(PurchaseListStyle.allCases) { style in
                    PurchaseStyleOption(style: style, storedStyle: $storedStyle)
                }
            }.padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Purchase style")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PurchaseStyleOption: View {
    let style: PurchaseListStyle
    @Binding var storedStyle: String
    private var selected: Bool { PurchaseListStyle.resolved(storedStyle) == style }

    var body: some View {
        Button { storedStyle = style.rawValue } label: {
            PurchaseStylePreview(style: style, selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(style.title)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityIdentifier("purchaseStyle." + style.rawValue)
    }
}

private struct PurchaseStylePreview: View {
    let style: PurchaseListStyle
    let selected: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(style.title).font(.headline)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            }
            VStack(spacing: 8) {
                ForEach(PurchaseStyleSettingsView.samples) { purchase in
                    PurchaseCardContent(purchase: purchase,
                        appearance: .defaultAppearance(for: purchase.category),
                        style: style, showsChevron: true)
                }
            }
            .padding(10)
            .background(Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}
