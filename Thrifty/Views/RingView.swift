import SwiftUI

struct RingView: View {
    @EnvironmentObject private var manager: FirebaseService
    @Binding var purchases: [Purchase]
    @Binding var month: Month
    @State private var selectedCategory: String?
    @GestureState private var touching = false
    private var segments: [SpendingRingSegment] { SpendingRingSegment.make(month: month) }

    var body: some View {
        GeometryReader { geometry in
            let values = segments
            let side = min(geometry.size.width, geometry.size.height) - 48
            ZStack {
                Circle().stroke(Theme.seafoam.mainColor, lineWidth: 40).frame(width: side, height: side)
                ForEach(values) { segment in
                    Circle().trim(from: segment.start / 360, to: segment.end / 360)
                        .stroke(manager.currentUser.categoryAppearance(for: segment.category).color.opacity(selectedCategory == segment.category ? 0.75 : 1), lineWidth: 40)
                        .rotationEffect(.degrees(-90))
                        .frame(width: side, height: side)
                }
                if let category = selectedCategory, values.contains(where: { $0.category == category }) {
                    VStack(spacing: 8) {
                        Image(systemName: manager.currentUser.categoryAppearance(for: category).icon).font(.title2)
                        Text(category).font(.subheadline.weight(.medium))
                        Text("$" + Purchase.toString(for: Month.categorySpent(for: category, in: month)))
                            .font(.title3.weight(.semibold))
                    }
                    .frame(maxWidth: max(0, side - 70))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("ring.selection")
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(RingTouchShape(), eoFill: true)
            .gesture(DragGesture(minimumDistance: 0)
                .updating($touching) { _, state, _ in state = true }
                .onChanged { value in select(value.location, size: geometry.size, values: values) }
                .onEnded { _ in selectedCategory = nil })
            .onChange(of: touching) { if !$0 { selectedCategory = nil } }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Spending by category")
            .accessibilityIdentifier("home.spendingRing")
            .accessibilityAdjustableAction { direction in
                guard !values.isEmpty else { return }
                let current = values.firstIndex { $0.category == selectedCategory } ?? 0
                let offset = direction == .increment ? 1 : -1
                selectedCategory = values[(current + offset + values.count) % values.count].category
            }
        }
    }

    private func select(_ point: CGPoint, size: CGSize, values: [SpendingRingSegment]) {
        if let value = SpendingRingSegment.category(at: point, size: size, segments: values), value != selectedCategory { selectedCategory = value }
    }
}

private struct RingTouchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = max(0, min(rect.width, rect.height) / 2 - 24)
        var path = Path()
        for distance in [radius + 24, max(0, radius - 24)] {
            path.addEllipse(in: CGRect(x: rect.midX - distance, y: rect.midY - distance, width: distance * 2, height: distance * 2))
        }
        return path
    }
}

struct SpendingRingSegment: Identifiable {
    var category: String
    var start: Double
    var end: Double
    var id: String { category }
    static func make(month: Month) -> [Self] {
        let totals = Dictionary(grouping: month.purchases, by: \.category).mapValues { max(0, $0.reduce(0) { $0 + $1.cost }) }
        let total = totals.values.reduce(0, +)
        guard total > 0, total.isFinite else { return [] }
        var angle = 0.0
        return totals.keys.sorted().compactMap { category in
            guard let amount = totals[category], amount > 0 else { return nil }
            let start = angle
            angle += amount / total * 360
            return Self(category: category, start: start, end: angle)
        }
    }
    static func category(at point: CGPoint, size: CGSize, segments: [Self]) -> String? {
        let dx = point.x - size.width / 2, dy = point.y - size.height / 2
        let radius = min(size.width, size.height) / 2 - 24
        guard abs(hypot(dx, dy) - radius) <= 26 else { return nil }
        let angle = (atan2(dy, dx) * 180 / .pi + 450).truncatingRemainder(dividingBy: 360)
        return segments.first { angle >= $0.start && angle < $0.end }?.category ?? segments.last?.category
    }
}
