import Foundation

enum PaymentKind: String, Codable, CaseIterable, Identifiable {
    case card, recurring
    var id: String { rawValue }
}

enum PaymentFrequency: String, Codable, CaseIterable, Identifiable {
    case once, weekly, monthly, yearly
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// Local issuer identity only; matching never changes the stored Moneyboard bank key.
struct BankBrand: Identifiable {
    let id: String
    let name: String
    let aliases: [String]
    var assetName: String { "BankLogo-" + id }

    static let all: [BankBrand] = [
        .init(id: "chase", name: "Chase", aliases: ["JPMorgan Chase", "JP Morgan Chase"]),
        .init(id: "wells-fargo", name: "Wells Fargo", aliases: []),
        .init(id: "citi", name: "Citi", aliases: ["Citibank", "Citi Mobile", "Citi Costco"]),
        .init(id: "bank-of-america", name: "Bank of America", aliases: ["BofA"]),
        .init(id: "capital-one", name: "Capital One", aliases: []),
        .init(id: "amex", name: "American Express", aliases: ["Amex"]),
        .init(id: "discover", name: "Discover", aliases: []),
        .init(id: "us-bank", name: "U.S. Bank", aliases: ["US Bank", "USBank"]),
        .init(id: "pnc", name: "PNC", aliases: ["PNC Bank"]),
        .init(id: "truist", name: "Truist", aliases: []),
        .init(id: "td-bank", name: "TD Bank", aliases: []),
        .init(id: "usaa", name: "USAA", aliases: []),
        .init(id: "navy-federal", name: "Navy Federal", aliases: ["Navy Federal Credit Union"]),
        .init(id: "regions", name: "Regions", aliases: ["Regions Bank"]),
        .init(id: "citizens", name: "Citizens", aliases: ["Citizens Bank"]),
        .init(id: "fifth-third", name: "Fifth Third", aliases: ["Fifth Third Bank", "5/3 Bank", "53 Bank"]),
        .init(id: "huntington", name: "Huntington", aliases: ["Huntington Bank"]),
        .init(id: "santander", name: "Santander", aliases: []),
        .init(id: "ally", name: "Ally", aliases: ["Ally Bank"]),
        .init(id: "sofi", name: "SoFi", aliases: []),
        .init(id: "bmo", name: "BMO", aliases: ["Bank of Montreal", "BMO Harris"]),
        .init(id: "hsbc", name: "HSBC", aliases: []),
        .init(id: "synchrony", name: "Synchrony", aliases: ["Synchrony Bank"]),
        .init(id: "barclays", name: "Barclays", aliases: ["Barclaycard"])
    ]

    static func matching(_ bank: String?) -> BankBrand? {
        guard let bank else { return nil }
        let normalized = " " + normalize(bank) + " "
        return all.first { brand in
            ([brand.name] + brand.aliases).contains {
                normalized.contains(" " + normalize($0) + " ")
            }
        }
    }

    private static func normalize(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
}

struct ScheduledPayment: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: PaymentKind
    var name: String
    var bank: String?
    var card: String? // Last four digits only, matching Moneyboard's `card` field.
    var amountMinor: Int?
    var dueDate: String? // Date-only YYYY-MM-DD, unaffected by time-zone changes.
    var frequency: PaymentFrequency = .monthly
    var isActive = true
    var statementClose: String?
    var sourceKey: String?
    var category: String?
    var logo: String?
    var moneyboardOverrides: [String]?
    var merchant: String?

    var displayName: String {
        if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if kind == .card, let card = card, !card.isEmpty { return name + " •••• " + card }
            return name
        }
        return [bank, card.map { "•••• " + $0 }].compactMap { $0 }.joined(separator: " ")
    }

    var isValid: Bool {
        guard !displayName.isEmpty, displayName.count <= 100,
              !displayName.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              dueDate == nil || PaymentDates.isoDate(dueDate!) != nil,
              !(amountMinor.map { $0 <= 0 || $0 > 99_999_999_999 } ?? false) else { return false }
        if kind == .card, let card = card, !card.isEmpty {
            return card.range(of: #"^[0-9]{4}$"#, options: .regularExpression) != nil
        }
        return true
    }

    func anchorDate(calendar: Calendar = PaymentDates.calendar) -> Date? {
        dueDate.flatMap { PaymentDates.isoDate($0, calendar: calendar) }
    }

    func nextDueDate(onOrAfter date: Date = Date(), calendar: Calendar = PaymentDates.calendar) -> Date? {
        guard isActive, let anchor = anchorDate(calendar: calendar) else { return nil }
        return PaymentDates.occurrences(anchor: anchor, frequency: frequency, onOrAfter: date, limit: 1, calendar: calendar).first
    }
}

enum PaymentDates {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func isoString(_ date: Date, calendar: Calendar = PaymentDates.calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Store a monthly day in a 31-day anchor month so choosing the 31st during
    /// February still restores the 31st in March. Keep an unchanged dated schedule.
    static func monthlyAnchor(day: Int, preserving existing: String? = nil, now: Date = Date(),
                              calendar: Calendar = PaymentDates.calendar) -> String? {
        guard (1...31).contains(day) else { return nil }
        if let existing, let date = isoDate(existing, calendar: calendar),
           calendar.component(.day, from: date) == day { return existing }
        var components = calendar.dateComponents([.year], from: now)
        components.month = 1
        components.day = day
        return calendar.date(from: components).map { isoString($0, calendar: calendar) }
    }

    /// Preserve the original day when clamping short months (Jan 31 → Feb 28 → Mar 31).
    static func occurrences(anchor: Date, frequency: PaymentFrequency, onOrAfter date: Date,
                            limit: Int, calendar: Calendar = PaymentDates.calendar) -> [Date] {
        guard limit > 0 else { return [] }
        let start = calendar.startOfDay(for: anchor)
        let threshold = calendar.startOfDay(for: date)
        if frequency == .once { return start >= threshold ? [start] : [] }
        let parts = calendar.dateComponents([.year, .month, .day], from: start)
        guard let day = parts.day, let month = parts.month else { return [] }
        let component: Calendar.Component = frequency == .weekly ? .weekOfYear : (frequency == .monthly ? .month : .year)
        let base: Date
        switch frequency {
        case .monthly: base = calendar.dateInterval(of: .month, for: start)?.start ?? start
        case .yearly: base = calendar.dateInterval(of: .year, for: start)?.start ?? start
        default: base = start
        }
        var offset = max(0, (calendar.dateComponents([component], from: base, to: threshold).value(for: component) ?? 0) - 1)
        var output: [Date] = []
        // The small margin includes the candidate just before the threshold.
        for _ in 0..<(limit + 4) {
            guard let shifted = calendar.date(byAdding: component, value: offset, to: base) else { break }
            offset += 1
            let candidate: Date?
            if frequency == .monthly || frequency == .yearly {
                var target = calendar.dateComponents([.year, .month], from: shifted)
                if frequency == .yearly { target.month = month }
                target.day = 1
                guard let first = calendar.date(from: target), let days = calendar.range(of: .day, in: .month, for: first) else { break }
                target.day = min(day, days.count)
                candidate = calendar.date(from: target)
            } else { candidate = shifted }
            guard let candidate = candidate else { break }
            if candidate >= start && candidate >= threshold { output.append(candidate) }
            if output.count == limit { break }
        }
        return output
    }

    static func isoDate(_ text: String, calendar: Calendar = PaymentDates.calendar) -> Date? {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == 45, bytes[7] == 45,
              [0,1,2,3,5,6,8,9].allSatisfy({ (48...57).contains(bytes[$0]) }) else { return nil }
        let year = Int(bytes[0] - 48) * 1000 + Int(bytes[1] - 48) * 100 + Int(bytes[2] - 48) * 10 + Int(bytes[3] - 48)
        let month = Int(bytes[5] - 48) * 10 + Int(bytes[6] - 48)
        let day = Int(bytes[8] - 48) * 10 + Int(bytes[9] - 48)
        guard year > 0, (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard parts.year == year, parts.month == month, parts.day == day else { return nil }
        return date
    }
}

struct PaymentReminder: Equatable {
    var id: String
    var paymentID: UUID
    var fireDate: Date
}

enum PaymentReminderPlan {
    static let prefix = "thrifty.payment."

    static func events(for payments: [ScheduledPayment], enabled: Bool, now: Date = Date(),
                       calendar: Calendar = PaymentDates.calendar, limit: Int = 60) -> [PaymentReminder] {
        guard enabled, limit > 0 else { return [] }
        var events: [PaymentReminder] = []
        for payment in payments where payment.isActive && payment.isValid {
            guard let anchor = payment.anchorDate(calendar: calendar) else { continue }
            let dates = PaymentDates.occurrences(anchor: anchor, frequency: payment.frequency,
                                                onOrAfter: now, limit: limit + 1, calendar: calendar)
            for due in dates {
                guard let previous = calendar.date(byAdding: .day, value: -1, to: due),
                      let fire = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: previous), fire > now else { continue }
                var formatter = calendar.dateComponents([.year, .month, .day], from: due)
                formatter.hour = nil
                let suffix = "\(formatter.year ?? 0)-\(formatter.month ?? 0)-\(formatter.day ?? 0)"
                events.append(PaymentReminder(id: prefix + payment.id.uuidString + "." + suffix, paymentID: payment.id, fireDate: fire))
            }
        }
        return Array(events.sorted { $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate }.prefix(limit))
    }
}

extension ThriftyUser {
    func canSavePayment(_ payment: ScheduledPayment) -> Bool {
        guard payment.isValid else { return false }
        if payment.kind == .card, let bank = payment.bank, let card = payment.card {
            return !(payments ?? []).contains {
                $0.id != payment.id && $0.kind == .card &&
                $0.bank?.caseInsensitiveCompare(bank) == .orderedSame && $0.card == card
            }
        }
        return true
    }

    @discardableResult
    mutating func savePayment(_ payment: ScheduledPayment) -> Bool {
        guard canSavePayment(payment) else { return false }
        var items = payments ?? []
        if let index = items.firstIndex(where: { $0.id == payment.id }) { items[index] = payment }
        else { items.append(payment) }
        payments = items
        return true
    }

    @discardableResult
    mutating func migrateLegacyPayments(calendar: Calendar = PaymentDates.calendar) -> Bool {
        guard payments == nil else { return false }
        // Preserve the old single-card date without guessing its bank or card number.
        payments = [ScheduledPayment(kind: .card, name: "Credit card", dueDate: PaymentDates.isoString(billingCycle, calendar: calendar))]
        return true
    }
}
