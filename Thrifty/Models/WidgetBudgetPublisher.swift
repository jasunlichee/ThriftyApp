import Foundation
import SwiftUI
import WidgetKit

@MainActor
final class WidgetPurchaseNavigation: ObservableObject {
    enum Destination: Equatable { case summary }
    static let shared = WidgetPurchaseNavigation()
    @Published var destination: Destination?

    func open(_ url: URL) -> Bool {
        guard url.scheme == "thrifty" else { return false }
        if url.host == "summary" { destination = .summary; return true }
        if url.host == "purchase", let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let value = components.queryItems?.first(where: { $0.name == "id" })?.value,
           UUID(uuidString: value) != nil {
            // Previously rendered widgets can retain this URL after an app update.
            // Keep those taps out of the purchase editor too.
            destination = .summary
            return true
        }
        return false
    }
}

enum WidgetBudgetPublisher {
    static let kinds = ["ThriftyBudget", "ThriftyBudgetRing", "ThriftyBudgetInline"]

    static func snapshot(for user: ThriftyUser, pending: [BankCaptureStore.Entry] = [],
                         at date: Date = Date(), calendar: Calendar = .current) -> WidgetBudgetSnapshot {
        let bills = Set(user.moneyboardBillIDs ?? [])
        var records: [WidgetSpendRecord] = []
        var recent: [WidgetRecentPurchase] = []
        var categories: [String: WidgetCategory] = [:]
        var seen = Set<UUID>()
        for purchase in user.months.flatMap(\.purchases)
            where calendar.isDate(purchase.date, equalTo: date, toGranularity: .month) &&
                  !bills.contains(purchase.id.uuidString) && seen.insert(purchase.id).inserted {
            guard let amount = WidgetMoney.minorUnits(purchase.cost) else { continue }
            records.append(.init(id: purchase.id, date: purchase.date, amountMinor: amount, category: purchase.category))
            recent.append(.init(id: purchase.id, name: String(purchase.name.prefix(300)), date: purchase.date,
                                amountMinor: amount, category: purchase.category))
            let appearance = user.categoryAppearance(for: purchase.category)
            categories[purchase.category] = .init(icon: appearance.icon, colorHex: appearance.hex)
        }
        for entry in pending where entry.ownerID == user.id && !entry.imported &&
            calendar.isDate(entry.receivedAt, equalTo: date, toGranularity: .month) && seen.insert(entry.id).inserted {
            records.append(.init(id: entry.id, date: entry.receivedAt, amountMinor: Int64(entry.amountMinor),
                                 category: entry.category, pendingCapture: true))
            recent.append(.init(id: entry.id, name: entry.merchant, date: entry.receivedAt,
                                amountMinor: Int64(entry.amountMinor), category: entry.category))
            let appearance = user.categoryAppearance(for: entry.category)
            categories[entry.category] = .init(icon: appearance.icon, colorHex: appearance.hex)
        }
        // Include known colors even before a background capture introduces its category.
        for category in user.categories where categories[category] == nil {
            let appearance = user.categoryAppearance(for: category)
            categories[category] = .init(icon: appearance.icon, colorHex: appearance.hex)
        }
        records.sort { $0.id.uuidString < $1.id.uuidString }
        let latest = recent.filter { $0.date <= date }.sorted {
            $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date
        }
        return WidgetBudgetSnapshot(ownerID: user.id, budgetMinor: max(0, WidgetMoney.minorUnits(user.budget) ?? 0),
                                    updatedAt: date, records: records, categories: categories,
                                    recentPurchases: Array(latest.prefix(5)))
    }

    static func publish(user: ThriftyUser, captureStore: BankCaptureStore) {
        guard Bundle.main.bundleIdentifier == "jasunlichee.Thrifty" else { return }
        let pending = (try? captureStore.snapshot().entries) ?? []
        if (try? WidgetBudgetStore.shared.replace(snapshot(for: user, pending: pending))) == true { reload() }
    }

    static func recordCapture(_ entry: BankCaptureStore.Entry) {
        guard Bundle.main.bundleIdentifier == "jasunlichee.Thrifty" else { return }
        let record = WidgetSpendRecord(id: entry.id, date: entry.receivedAt, amountMinor: Int64(entry.amountMinor),
                                       category: entry.category, pendingCapture: true)
        let recent = WidgetRecentPurchase(id: entry.id, name: entry.merchant, date: entry.receivedAt,
                                         amountMinor: Int64(entry.amountMinor), category: entry.category)
        if (try? WidgetBudgetStore.shared.appendCapture(ownerID: entry.ownerID, record: record, recent: recent)) == true { reload() }
    }

    static func signOut() {
        guard Bundle.main.bundleIdentifier == "jasunlichee.Thrifty" else { return }
        try? WidgetBudgetStore.shared.clear()
        reload()
    }
    private static func reload() {
        for kind in kinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }
}
