import SwiftUI

enum WidgetBudgetLayout: CaseIterable {
    case small, medium, large, circular, inline
}

enum WidgetBudgetAmount: String, CaseIterable {
    case left, spent

    var label: String { rawValue }
    func minorUnits(in budget: WidgetBudget) -> Int64 {
        self == .left ? budget.remainingMinor : budget.spentMinor
    }
    func accessibilityLabel(in budget: WidgetBudget) -> String {
        let amount = minorUnits(in: budget)
        if self == .left && amount < 0 {
            return WidgetMoney.text(-amount) + " over this month's budget"
        }
        return WidgetMoney.text(amount) + (self == .left ? " left in this month's budget" : " spent this month")
    }
}

enum WidgetBudgetAppearance: String, CaseIterable {
    case automatic, light, dark
    func scheme(_ system: ColorScheme) -> ColorScheme {
        switch self { case .automatic: return system; case .light: return .light; case .dark: return .dark }
    }
}

struct WidgetBudgetView: View {
    var budget: WidgetBudget?
    var layout: WidgetBudgetLayout
    var appearance: WidgetBudgetAppearance = .automatic
    var amount: WidgetBudgetAmount = .left
    @Environment(\.colorScheme) private var systemScheme
    private var scheme: ColorScheme { appearance.scheme(systemScheme) }
    var background: Color { scheme == .dark ? Color(white: 0.14) : .white }

    var body: some View {
        Group {
            if let budget {
                switch layout {
                case .small:
                    WidgetBudgetRing(budget: budget, amount: amount)
                        .padding(4)
                case .medium:
                    overview(budget)
                case .large:
                    large(budget)
                case .circular:
                    WidgetBudgetRing(budget: budget, monochrome: true, amount: amount)
                case .inline:
                    Text(WidgetMoney.text(amount.minorUnits(in: budget)) + " " + amount.label)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            } else {
                signIn
            }
        }
        .foregroundStyle(layout == .circular || layout == .inline ? Color.primary : (scheme == .dark ? .white : .black))
        .environment(\.colorScheme, layout == .circular || layout == .inline ? systemScheme : scheme)
        .privacySensitive()
    }

    private var signIn: some View {
        Group {
            if layout == .inline {
                Text("Sign in to Thrifty")
            } else if layout == .circular {
                VStack(spacing: 3) {
                    Image(systemName: "person.crop.circle")
                    Text("Sign in").font(.system(size: 11, weight: .medium))
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "person.crop.circle").font(.title2)
                    Text("Sign in to Thrifty").font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityLabel("Sign in to Thrifty to see your spending")
    }

    private func overview(_ value: WidgetBudget) -> some View {
        GeometryReader { geometry in
        let ringSide = min(124, geometry.size.height, geometry.size.width * 0.38)
        HStack(spacing: 12) {
            WidgetBudgetRing(budget: value, amount: amount)
                .frame(width: ringSide, height: ringSide)
            VStack(alignment: .leading, spacing: 5) {
                Text(value.monthTitle).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                VStack(spacing: 5) {
                    amountRow("Spent", amount: value.spentMinor)
                    amountRow("Budget", amount: value.budgetMinor)
                }
                Spacer(minLength: 0)
                Text(WidgetMoney.text(abs(value.availableTodayMinor)) + (value.availableTodayMinor < 0 ? " over today" : " left today"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(value.availableTodayMinor < 0 ? Color.red : (scheme == .dark ? Color.green : Color(red: 0.05, green: 0.40, blue: 0.22)))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background((value.availableTodayMinor < 0 ? Color.red : Color.green).opacity(scheme == .dark ? 0.20 : 0.13),
                                in: RoundedRectangle(cornerRadius: 9))
            }
            .frame(maxWidth: .infinity, maxHeight: 124, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
    }

    private func amountRow(_ title: String, amount: Int64) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 13)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(WidgetMoney.text(amount)).font(.system(size: 15, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.65)
        }
    }

    private func large(_ value: WidgetBudget) -> some View {
        VStack(spacing: 10) {
            overview(value).frame(height: 124)
            Divider()
            HStack {
                Text("Latest purchases").font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            if value.recentPurchases.isEmpty {
                Text("No purchases yet").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 6) {
                    ForEach(value.recentPurchases.prefix(4)) { item in
                        Link(destination: URL(string: "thrifty://summary")!) {
                            purchase(item, category: value.categories[item.category])
                        }.buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func purchase(_ item: WidgetRecentPurchase, category: WidgetCategory?) -> some View {
        let color = WidgetPalette.color(category?.colorHex ?? "#BDC9D5")
        let foreground = WidgetPalette.foreground(category?.colorHex ?? "#BDC9D5")
        return HStack(spacing: 8) {
            Image(systemName: category?.icon ?? "tag")
                .font(.system(size: 14)).frame(width: 24, height: 24)
            Text(item.name).font(.system(size: 12, weight: .medium))
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(item.date, format: .dateTime.month(.abbreviated).day()).font(.system(size: 9))
                Text(WidgetMoney.text(item.amountMinor)).font(.system(size: 11, weight: .semibold))
            }.lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(color, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

struct WidgetBudgetRing: View {
    var budget: WidgetBudget
    var monochrome = false
    var amount: WidgetBudgetAmount = .left

    var body: some View {
        GeometryReader { geometry in
            let side = max(0, min(geometry.size.width, geometry.size.height))
            let line = side * (monochrome ? 0.10 : 0.13)
            ZStack {
                Circle().stroke(monochrome ? Color.primary.opacity(0.18) : WidgetPalette.color("#CBEAE5").opacity(0.35), lineWidth: line)
                if monochrome {
                    let progress = budget.budgetMinor > 0 ? min(1, max(0, Double(budget.spentMinor) / Double(budget.budgetMinor))) : 0
                    Circle().trim(from: 0, to: progress)
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else {
                    ForEach(budget.segments) { segment in
                        Circle().trim(from: segment.start, to: segment.end)
                            .stroke(WidgetPalette.color(segment.colorHex), lineWidth: line)
                            .rotationEffect(.degrees(-90))
                    }
                }
                VStack(spacing: monochrome ? 0 : 2) {
                    Text(WidgetMoney.wholeDollarText(amount.minorUnits(in: budget)))
                        .font(.system(size: side * (monochrome ? 0.23 : 0.205), weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.35)
                    Text(amount.label)
                        .font(.system(size: max(monochrome ? 7 : 9, side * 0.075), weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: side * 0.70)
            }
            .frame(width: max(0, side - line), height: max(0, side - line))
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(amount.accessibilityLabel(in: budget))
    }
}

enum WidgetPalette {
    static func color(_ hex: String) -> Color {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0xBDC9D5
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
    static func foreground(_ hex: String) -> Color {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0xBDC9D5
        func linear(_ value: UInt32) -> Double {
            let c = Double(value) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear((value >> 16) & 255) + 0.7152 * linear((value >> 8) & 255) + 0.0722 * linear(value & 255)
        return luminance < 0.179 ? .white : .black
    }
}
