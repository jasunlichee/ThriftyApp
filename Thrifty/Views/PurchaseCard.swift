import SwiftUI

enum PurchaseListStyle: String, CaseIterable, Identifiable {
    case iconTiles, dots, labels, original
    static let storageKey = "thrifty.purchaseListStyle"
    static func resolved(_ value: String?) -> Self { value.flatMap(Self.init(rawValue:)) ?? .iconTiles }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .iconTiles: return "Icon tiles"
        case .dots: return "Dots"
        case .labels: return "Labels"
        case .original: return "Original"
        }
    }
}

struct PurchaseCard: View {
    let purchase: Purchase
    var showsChevron = false
    @AppStorage(PurchaseListStyle.storageKey) private var storedStyle = PurchaseListStyle.iconTiles.rawValue
    @EnvironmentObject private var manager: FirebaseService

    var body: some View {
        let style = PurchaseListStyle.resolved(storedStyle)
        PurchaseCardContent(purchase: purchase,
                            appearance: manager.currentUser.categoryAppearance(for: purchase.category),
                            style: style, showsChevron: showsChevron)
            .accessibilityIdentifier("purchaseCard." + style.rawValue)
    }
}

/// Shared by real purchase lists and the sample previews in Settings.
struct PurchaseCardContent: View {
    let purchase: Purchase
    let appearance: CategoryAppearance
    let style: PurchaseListStyle
    var showsChevron = false

    var body: some View {
        Group {
            if style == .original {
                original
            } else {
                HStack(spacing: 12) {
                    leadingMark
                    VStack(alignment: .leading, spacing: 4) {
                        Text(purchase.name)
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(2)
                        categoryLabel
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(purchase.date, format: .dateTime.month(.abbreviated).day())
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                        Text("$" + Purchase.toString(for: purchase.cost))
                            .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    }
                    .lineLimit(1).layoutPriority(1)
                    if showsChevron {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 68)
                .foregroundStyle(Color.primary)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var leadingMark: some View {
        switch style {
        case .iconTiles:
            Image(systemName: appearance.icon)
                .resizable().scaledToFit().frame(width: 22, height: 22)
                .frame(width: 44, height: 44)
                .foregroundStyle(appearance.foregroundColor)
                .background(appearance.color, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
        case .dots:
            Circle().fill(appearance.color)
                .overlay(Circle().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
                .frame(width: 9, height: 9).accessibilityHidden(true)
        case .labels, .original:
            EmptyView()
        }
    }

    @ViewBuilder
    private var categoryLabel: some View {
        if style == .labels {
            Text(purchase.category)
                .font(.system(size: 10, weight: .medium)).lineLimit(1)
                .foregroundStyle(appearance.foregroundColor)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(appearance.color, in: RoundedRectangle(cornerRadius: 5))
        } else {
            Text(purchase.category).font(.system(size: 11))
                .foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var original: some View {
        HStack(spacing: 12) {
            Image(systemName: appearance.icon)
                .resizable().scaledToFit().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(purchase.name).font(.system(size: 14, weight: .medium))
                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            VStack {
                Text(Self.shortDate.string(from: purchase.date))
                    .frame(maxWidth: 80, alignment: .trailing)
                Text("$" + Purchase.toString(for: purchase.cost))
                    .frame(maxWidth: 80, alignment: .trailing)
            }.font(.caption)
            if showsChevron { Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(appearance.color)
        .foregroundStyle(appearance.foregroundColor)
        .cornerRadius(10)
        .accessibilityLabel("\(purchase.name), \(purchase.category), \(Self.shortDate.string(from: purchase.date)), $\(Purchase.toString(for: purchase.cost))")
    }

    private static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
}

#Preview {
    PurchaseCardContent(purchase: Purchase.sampleData4[1], appearance: .defaultAppearance(for: "Dining"), style: .iconTiles)
        .padding().background(Color(uiColor: .systemGroupedBackground))
}
