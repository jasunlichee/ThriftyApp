import Foundation
import Darwin

// A small local projection shared with the widget extension. No authentication tokens,
// bank account details, raw alerts, or Firestore configuration belong in this file.
struct WidgetSpendRecord: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var date: Date
    var amountMinor: Int64
    var category: String
    var pendingCapture = false
}

struct WidgetCategory: Codable, Equatable, Sendable {
    var icon: String
    var colorHex: String
}

struct WidgetRecentPurchase: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var date: Date
    var amountMinor: Int64
    var category: String
}

struct WidgetBudgetSnapshot: Codable, Equatable, Sendable {
    var version = 1
    var ownerID: String
    var budgetMinor: Int64
    var updatedAt: Date
    var records: [WidgetSpendRecord]
    var categories: [String: WidgetCategory]
    var recentPurchases: [WidgetRecentPurchase]

    var isValid: Bool {
        version == 1 && !ownerID.isEmpty && ownerID.count <= 200 &&
        (0...99_999_999_999).contains(budgetMinor) && updatedAt.timeIntervalSince1970.isFinite &&
        records.count <= 20_000 && recentPurchases.count <= 5 && categories.count <= 500 &&
        records.allSatisfy { (-99_999_999_999...99_999_999_999).contains($0.amountMinor) && $0.category.count <= 80 && $0.date.timeIntervalSince1970.isFinite } &&
        recentPurchases.allSatisfy { $0.name.count <= 300 && (-99_999_999_999...99_999_999_999).contains($0.amountMinor) && $0.date.timeIntervalSince1970.isFinite } &&
        categories.values.allSatisfy { $0.icon.count <= 80 && $0.colorHex.range(of: #"^#[0-9A-Fa-f]{6}$"#, options: .regularExpression) != nil }
    }

    func budget(at date: Date, calendar: Calendar = .current) -> WidgetBudget {
        WidgetBudget(snapshot: self, date: date, calendar: calendar)
    }
}

struct WidgetBudget: Equatable, Sendable {
    struct Segment: Identifiable, Equatable, Sendable {
        var category: String
        var colorHex: String
        var start: Double
        var end: Double
        var id: String { category }
    }
    var date: Date
    var monthTitle: String
    var budgetMinor: Int64
    var spentMinor: Int64
    var spentTodayMinor: Int64
    var dailyAllowanceMinor: Int64
    var daysRemaining: Int
    var remainingMinor: Int64 { budgetMinor - spentMinor }
    var availableTodayMinor: Int64 { dailyAllowanceMinor - spentTodayMinor }
    var recentPurchases: [WidgetRecentPurchase]
    var segments: [Segment]
    var categories: [String: WidgetCategory]

    init(snapshot: WidgetBudgetSnapshot, date: Date, calendar: Calendar = .current) {
        self.date = date
        budgetMinor = max(0, snapshot.budgetMinor)
        categories = snapshot.categories
        let month = calendar.dateInterval(of: .month, for: date)!
        let today = calendar.startOfDay(for: date)
        daysRemaining = max(1, calendar.dateComponents([.day], from: today, to: month.end).day ?? 1)
        var seen = Set<UUID>()
        let records = snapshot.records.filter {
            $0.date >= month.start && $0.date < month.end && $0.date <= date && seen.insert($0.id).inserted
        }
        spentMinor = records.reduce(0) { $0 + $1.amountMinor }
        spentTodayMinor = records.filter { $0.date >= today }.reduce(0) { $0 + $1.amountMinor }
        let spentBeforeToday = spentMinor - spentTodayMinor
        // Fix today's allowance before today's purchases. Re-dividing after each purchase
        // would incorrectly shrink the allowance and count today's spending twice.
        dailyAllowanceMinor = max(0, budgetMinor - spentBeforeToday) / Int64(daysRemaining)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMM")
        monthTitle = formatter.string(from: date)
        let ids = Set(records.map(\.id))
        var recentSeen = Set<UUID>()
        recentPurchases = snapshot.recentPurchases.filter {
            ids.contains($0.id) && recentSeen.insert($0.id).inserted
        }.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
        let totals = Dictionary(grouping: records, by: \.category).mapValues { max(0, $0.reduce(Int64(0)) { $0 + $1.amountMinor }) }
        let total = totals.values.reduce(0, +)
        var start = 0.0
        segments = totals.keys.sorted().compactMap { category in
            guard total > 0, let amount = totals[category], amount > 0 else { return nil }
            let end = start + Double(amount) / Double(total)
            defer { start = end }
            return Segment(category: category, colorHex: snapshot.categories[category]?.colorHex ?? "#BDC9D5", start: start, end: end)
        }
    }
}

enum WidgetMoney {
    static func wholeDollarText(_ amount: Int64) -> String {
        let remainder = amount % 100
        let dollars = amount / 100 + (remainder >= 50 ? 1 : (remainder <= -50 ? -1 : 0))
        return text(dollars * 100)
    }

    static func minorUnits(_ amount: Double) -> Int64? {
        guard amount.isFinite, abs(amount) <= 999_999_999.99 else { return nil }
        return Int64((amount * 100).rounded())
    }
    static func text(_ amount: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = amount % 100 == 0 ? 0 : 2
        return formatter.string(from: NSNumber(value: Double(amount) / 100)) ?? "$—"
    }
}

/// Cross-process locking prevents a foreground save from losing a simultaneous
/// captured purchase. Snapshots are local, excluded from backups, and protected on disk.
final class WidgetBudgetStore: @unchecked Sendable {
    static let groupIdentifier = "group.jasunlichee.Thrifty"
    static let shared = WidgetBudgetStore(directory: FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)?
        .appendingPathComponent("WidgetBudget", isDirectory: true))
    enum StoreError: Error { case unavailable, invalidSnapshot }
    private let directory: URL?

    init(directory: URL?) { self.directory = directory }

    func read() throws -> WidgetBudgetSnapshot? {
        try locked { directory in try readUnlocked(directory) }
    }

    @discardableResult
    func replace(_ snapshot: WidgetBudgetSnapshot, calendar: Calendar = .current) throws -> Bool {
        try locked { directory in
            guard snapshot.isValid else { throw StoreError.invalidSnapshot }
            let previous = try? readUnlocked(directory)
            var next = snapshot
            if let previous, previous.ownerID == next.ownerID {
                // Capture may have arrived after the app read its queue. Preserve only
                // unimported IDs; deleted/edited ledger rows must never be resurrected.
                let ids = Set(next.records.map(\.id))
                let retained = previous.records.filter {
                    $0.pendingCapture && !ids.contains($0.id) &&
                    calendar.isDate($0.date, equalTo: next.updatedAt, toGranularity: .month)
                }
                next.records += retained
                let retainedIDs = Set(retained.map(\.id))
                next.recentPurchases = Self.latest(next.recentPurchases + previous.recentPurchases.filter { retainedIDs.contains($0.id) })
            }
            if let previous, Self.sameContent(previous, next) { return false }
            try writeUnlocked(next, directory)
            return true
        }
    }

    @discardableResult
    func appendCapture(ownerID: String, record: WidgetSpendRecord, recent: WidgetRecentPurchase) throws -> Bool {
        try locked { directory in
            guard var snapshot = try readUnlocked(directory), snapshot.ownerID == ownerID,
                  !snapshot.records.contains(where: { $0.id == record.id }) else { return false }
            snapshot.records.append(record)
            snapshot.recentPurchases = Self.latest(snapshot.recentPurchases + [recent])
            snapshot.updatedAt = max(snapshot.updatedAt, record.date)
            guard snapshot.isValid else { throw StoreError.invalidSnapshot }
            try writeUnlocked(snapshot, directory)
            return true
        }
    }

    func clear() throws {
        try locked { directory in
            let file = directory.appendingPathComponent("snapshot.json")
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
    }

    private static func latest(_ rows: [WidgetRecentPurchase]) -> [WidgetRecentPurchase] {
        var ids = Set<UUID>()
        return Array(rows.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
            .filter { ids.insert($0.id).inserted }.prefix(5))
    }
    private static func sameContent(_ lhs: WidgetBudgetSnapshot, _ rhs: WidgetBudgetSnapshot) -> Bool {
        var left = lhs, right = rhs
        left.updatedAt = .distantPast; right.updatedAt = .distantPast
        return left == right
    }
    private func readUnlocked(_ directory: URL) throws -> WidgetBudgetSnapshot? {
        let file = directory.appendingPathComponent("snapshot.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let data = try Data(contentsOf: file)
        guard data.count <= 4_000_000, let snapshot = try? JSONDecoder().decode(WidgetBudgetSnapshot.self, from: data), snapshot.isValid else {
            throw StoreError.invalidSnapshot
        }
        return snapshot
    }
    private func writeUnlocked(_ snapshot: WidgetBudgetSnapshot, _ directory: URL) throws {
        guard snapshot.isValid else { throw StoreError.invalidSnapshot }
        let data = try JSONEncoder().encode(snapshot)
        guard data.count <= 4_000_000 else { throw StoreError.invalidSnapshot }
        try data.write(to: directory.appendingPathComponent("snapshot.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func locked<T>(_ body: (URL) throws -> T) throws -> T {
        guard let directory else { throw StoreError.unavailable }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var url = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        let fd = open(directory.appendingPathComponent("widget.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw StoreError.unavailable }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw StoreError.unavailable }
        defer { flock(fd, LOCK_UN) }
        return try body(directory)
    }
}

extension WidgetBudgetSnapshot {
    static func example(at date: Date = Date()) -> Self {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: date)!.start
        let yesterday = max(start, calendar.date(byAdding: .day, value: -1, to: date)!)
        let rows: [(String, Int64, String, Date)] = [
            ("Corner Cafe", 1234, "Dining", date.addingTimeInterval(-10)),
            ("Local Bakery", 3290, "Dining", date.addingTimeInterval(-60)),
            ("City Market", 18000, "Grocery", yesterday),
            ("Weekend Stay", 15000, "Travel", yesterday.addingTimeInterval(-60)),
            ("Bright Books", 12000, "Shopping", yesterday.addingTimeInterval(-120))
        ]
        let ids = rows.indices.map { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", $0 + 1))! }
        return Self(ownerID: "widget-gallery-sample", budgetMinor: 100000, updatedAt: date,
                    records: rows.enumerated().map { .init(id: ids[$0.offset], date: $0.element.3, amountMinor: $0.element.1, category: $0.element.2) },
                    categories: ["Dining": .init(icon: "fork.knife", colorHex: "#FEF6E4"),
                                 "Grocery": .init(icon: "cart", colorHex: "#CAFCB3"),
                                 "Travel": .init(icon: "airplane", colorHex: "#CCE7FD"),
                                 "Shopping": .init(icon: "bag", colorHex: "#9EDFE8")],
                    recentPurchases: rows.enumerated().map { .init(id: ids[$0.offset], name: $0.element.0, date: $0.element.3, amountMinor: $0.element.1, category: $0.element.2) })
    }
}

enum WidgetBudgetTimeline {
    /// Scheduled midnight entries update the daily allowance and reset the month even
    /// if the app has not been opened. New purchases request an earlier reload.
    static func dates(from date: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: date)
        return [date] + (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }
}
