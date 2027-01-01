import Foundation

enum MoneyboardMonthliesSync {
    static let prefix = "moneyboard.monthly|"
    enum Origin: String, Codable { case planned, detected }
    struct Snapshot: Codable { var version: Int; var entries: [Entry] }
    struct Entry: Codable {
        var id: String
        var origin: Origin
        var name: String
        var amountMinor: Int
        var day: Int?
        var category: String?
        var logo: String?
        var merchant: String?
    }
    enum SyncError: Error { case invalid }

    @discardableResult
    static func apply(to user: inout ThriftyUser, now: Date = Date(), calendar: Calendar = PaymentDates.calendar) throws -> Bool {
        guard let raw = user.moneyboardMonthliesJSON else { return false }
        guard raw.utf8.count <= 150_000,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(raw.utf8)),
              snapshot.version == 1, snapshot.entries.count <= 300 else { throw SyncError.invalid }
        var seen = Set<String>()
        for item in snapshot.entries {
            guard item.id.hasPrefix(item.origin.rawValue + ":"),
                  item.id.range(of: #"^(planned|detected):[A-Za-z0-9-]{1,80}$"#, options: .regularExpression) != nil,
                  seen.insert(item.id).inserted,
                  !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, item.name.count <= 100,
                  !item.name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
                  item.amountMinor > 0, item.amountMinor <= 99_999_999_999,
                  item.day == nil || (1...31).contains(item.day!),
                  item.category == nil || (item.category!.count <= 40 && !item.category!.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)),
                  item.logo == nil || item.logo!.range(of: #"^[a-z0-9-]{1,40}$"#, options: .regularExpression) != nil,
                  item.merchant == nil || (item.merchant!.count <= 100 && !item.merchant!.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)) else { throw SyncError.invalid }
        }
        let existing = user.payments ?? []
        let dismissed = Set(user.moneyboardDismissedPayments ?? [])
        var consumed = Set<UUID>()
        var managed: [ScheduledPayment] = []
        for item in snapshot.entries {
            let key = prefix + item.id
            guard !dismissed.contains(key) else { continue }
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let prior = existing.first { $0.sourceKey == key } ?? existing.first { payment in
                guard !consumed.contains(payment.id), payment.kind == .recurring, payment.frequency == .monthly,
                      payment.name.caseInsensitiveCompare(name) == .orderedSame else { return false }
                if payment.sourceKey?.hasPrefix("moneyboard.bill|") == true { return true }
                return payment.sourceKey == nil && payment.amountMinor == item.amountMinor &&
                    (item.day == nil || payment.anchorDate(calendar: calendar).map { calendar.component(.day, from: $0) } == item.day)
            }
            var payment = prior ?? ScheduledPayment(kind: .recurring, name: name)
            consumed.insert(payment.id)
            let overrides = Set(payment.moneyboardOverrides ?? [])
            if !overrides.contains("name") { payment.name = name }
            if !overrides.contains("amount") { payment.amountMinor = item.amountMinor }
            if !overrides.contains("schedule") {
                payment.frequency = .monthly
                if let day = item.day {
                    payment.dueDate = PaymentDates.monthlyAnchor(day: day, preserving: payment.dueDate, now: now, calendar: calendar)
                }
            }
            payment.category = item.category
            payment.logo = item.logo
            payment.merchant = item.merchant
            payment.sourceKey = key
            guard payment.isValid else { throw SyncError.invalid }
            managed.append(payment)
        }
        // Removed/canceled desktop schedules disappear; unrelated phone schedules remain.
        let result = existing.filter { !$0.isMoneyboardMonthly && !consumed.contains($0.id) } + managed
        guard result != existing else { return false }
        user.payments = result
        return true
    }
}

extension ScheduledPayment {
    var isMoneyboardMonthly: Bool { sourceKey?.hasPrefix(MoneyboardMonthliesSync.prefix) == true }
    var isMoneyboardDetected: Bool { sourceKey?.hasPrefix(MoneyboardMonthliesSync.prefix + "detected:") == true }

    mutating func preserveLocalEdits(comparedTo prior: ScheduledPayment?) {
        guard let prior, prior.isMoneyboardMonthly else { return }
        var fields = Set(prior.moneyboardOverrides ?? [])
        if name != prior.name { fields.insert("name") }
        if amountMinor != prior.amountMinor { fields.insert("amount") }
        if dueDate != prior.dueDate || frequency != prior.frequency { fields.insert("schedule") }
        moneyboardOverrides = fields.isEmpty ? nil : fields.sorted()
    }
}

extension ThriftyUser {
    mutating func removePayments(_ ids: Set<UUID>) {
        let keys = (payments ?? []).filter { ids.contains($0.id) && $0.isMoneyboardMonthly }.compactMap(\.sourceKey)
        if !keys.isEmpty { moneyboardDismissedPayments = Array(Set((moneyboardDismissedPayments ?? []) + keys)).sorted() }
        payments?.removeAll { ids.contains($0.id) }
    }
}

/// Same service recognition and bundled artwork as Moneyboard Monthlies.
enum RecurringServiceBrand {
    struct Brand { let name: String; let id: String; let pattern: String }
    static let all: [Brand] = [
        .init(name: "Netflix", id: "netflix", pattern: #"NETFLIX"#),
        .init(name: "GitHub", id: "github", pattern: #"GITHUB"#),
        .init(name: "DashPass", id: "doordash", pattern: #"DASH ?PASS"#),
        .init(name: "Spotify", id: "spotify", pattern: #"SPOTIFY"#),
        .init(name: "Disney+", id: "disneyplus", pattern: #"DISNEY PLUS|^DISNEY$"#),
        .init(name: "YouTube Membership", id: "youtube", pattern: #"YOUTUBE MEMB"#),
        .init(name: "YouTube Premium", id: "youtube", pattern: #"YOUTUBE PREMIUM"#),
        .init(name: "YouTube Primetime", id: "youtube", pattern: #"YT PRIMETIME|YOUTUBE PRIMETIME"#),
        .init(name: "LinkedIn", id: "linkedin", pattern: #"LINKEDIN"#),
        .init(name: "Apple Services", id: "apple", pattern: #"^APPLE (SERVICES|COM BILL)"#),
        .init(name: "Apple Music", id: "apple", pattern: #"APPLE MUSIC"#),
        .init(name: "iCloud", id: "apple", pattern: #"ICLOUD"#),
        .init(name: "Twitch", id: "twitch", pattern: #"TWITCH"#),
        .init(name: "Patreon", id: "patreon", pattern: #"PATREON"#),
        .init(name: "ChatGPT", id: "chatgpt", pattern: #"CHATGPT|OPENAI"#),
        .init(name: "Claude", id: "claude", pattern: #"ANTHROPIC|CLAUDE"#),
        .init(name: "Minecraft Realms", id: "minecraft", pattern: #"REALMS"#),
        .init(name: "Discord", id: "discord", pattern: #"DISCORD"#),
        .init(name: "Amazon Prime", id: "amazon", pattern: #"AMAZON PRIME"#),
        .init(name: "Walmart+", id: "walmart", pattern: #"WMT PLUS|WALMART MEMBER|WALMART PLUS|^WALMART$"#),
        .init(name: "Peacock", id: "peacocktv", pattern: #"PEACOCK"#),
        .init(name: "Vercel", id: "vercel", pattern: #"VERCEL"#),
        .init(name: "Railway", id: "railway", pattern: #"RAILWAY"#),
        .init(name: "Google One", id: "google", pattern: #"GOOGLE ONE|GOOGLE G1AI"#),
        .init(name: "Hulu", id: "hulu", pattern: #"HULU"#),
        .init(name: "Educative", id: "educative", pattern: #"EDUCATIVE"#),
        .init(name: "Costco Membership", id: "costco", pattern: #"COSTCO MEMBER"#),
        .init(name: "Uber One", id: "uber", pattern: #"UBER ONE"#),
        .init(name: "Xfinity", id: "xfinity", pattern: #"XFINITY|COMCAST"#),
        .init(name: "Puget Sound Energy", id: "pse", pattern: #"PUGET SOUND ENERGY|^PSE$"#),
        .init(name: "Tesla Car Payment", id: "tesla", pattern: #"^TESLA CAR PAYMENT$"#),
        .init(name: "Tesla Subscription", id: "tesla", pattern: #"TESLA SUBSCRIPTION"#),
        .init(name: "Adobe", id: "adobe", pattern: #"ADOBE"#),
        .init(name: "Dropbox", id: "dropbox", pattern: #"DROPBOX"#),
        .init(name: "Notion", id: "notion", pattern: #"\bNOTION\b"#),
        .init(name: "Canva", id: "canva", pattern: #"\bCANVA\b"#),
        .init(name: "Crunchyroll", id: "crunchyroll", pattern: #"CRUNCHYROLL"#),
        .init(name: "Max", id: "max", pattern: #"^HBO MAX|^MAX$"#),
        .init(name: "Microsoft 365", id: "microsoft", pattern: #"MICROSOFT 365"#),
    ]
    static let logoIDs = Set(all.map(\.id))
    private static let matchers = all.compactMap { brand in
        (try? NSRegularExpression(pattern: brand.pattern)).map { (brand, $0) }
    }

    static func matching(_ name: String) -> Brand? {
        let normalized = name.decomposedStringWithCompatibilityMapping.uppercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "[^A-Z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let range = NSRange(normalized.startIndex..., in: normalized)
        return matchers.first { $0.1.firstMatch(in: normalized, range: range) != nil }?.0
    }

    static func assetName(_ id: String?) -> String? {
        guard let id, logoIDs.contains(id) else { return nil }
        return "ServiceLogo-" + id
    }
}

extension ThriftyUser {
    /// Used by both history totals and visible rows. New statement flags take
    /// precedence; legacy/tracked data uses one-to-one matching per calendar month.
    func monthlyBillIDs(in purchases: [Purchase], classifications: [UUID: Bool] = [:]) -> Set<String> {
        let known = Set(moneyboardBillIDs ?? [])
        var excluded = Set(purchases.filter { known.contains($0.id.uuidString) || classifications[$0.id] == true }.map { $0.id.uuidString })
        let rules = (payments ?? []).filter { $0.kind == .recurring && $0.frequency == .monthly }
        guard !rules.isEmpty else { return excluded }
        struct Candidate {
            let purchase: Purchase
            let cents: Int
            let key: String
            let service: String?
        }
        func normalized(_ value: String) -> String {
            value.decomposedStringWithCompatibilityMapping.uppercased()
                .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
                .replacingOccurrences(of: "[^A-Z0-9]+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        let candidates = purchases.compactMap { purchase -> Candidate? in
            let cents = purchase.cost * 100
            guard cents.isFinite, abs(cents) <= 99_999_999_999 else { return nil }
            return Candidate(purchase: purchase, cents: Int(cents.rounded()), key: normalized(purchase.name),
                             service: RecurringServiceBrand.matching(purchase.name)?.name)
        }
        let months = Dictionary(grouping: candidates) { String(PaymentDates.isoString($0.purchase.date).prefix(7)) }
        for rows in months.values {
            var used = Set<UUID>()
            for rule in rules {
                let merchant = rule.merchant ?? rule.name
                let fullKey = normalized(merchant)
                let key = fullKey.replacingOccurrences(of: #" (PAYMENT|SUBSCRIPTION|BILL)$"#, with: "", options: .regularExpression)
                let service = RecurringServiceBrand.matching(merchant)?.name
                let day = rule.anchorDate().map { PaymentDates.calendar.component(.day, from: $0) }
                let amount = rule.amountMinor ?? 0
                let matching = rows.filter { row in
                    guard row.cents > 0, !used.contains(row.purchase.id), classifications[row.purchase.id] != false else { return false }
                    if let service { return service == row.service }
                    if row.key == fullKey { return true }
                    let closeAmount = amount > 0 && abs(row.cents - amount) <= max(100, amount / 5)
                    if key.contains("RENT"), !row.key.contains("RENTAL CAR"), !row.key.contains("CAR RENT") {
                        if row.key.contains("RENT") { return true }
                        return row.purchase.category == "Housing" && closeAmount && day == PaymentDates.calendar.component(.day, from: row.purchase.date)
                    }
                    guard key.count >= 3, !["CAR", "AUTO", "CARD", "LOAN", "UTILITY", "AMAZON", "APPLE", "GOOGLE", "PAYPAL", "VENMO", "ZELLE"].contains(key) else { return false }
                    return closeAmount && (" " + row.key + " ").contains(" " + key + " ")
                }
                let found = matching.min { a, b in
                    let aFlagged = classifications[a.purchase.id] == true
                    let bFlagged = classifications[b.purchase.id] == true
                    if aFlagged != bFlagged { return aFlagged }
                    let aScore = abs(a.cents - amount) + (day.map { abs(PaymentDates.calendar.component(.day, from: a.purchase.date) - $0) * 100 } ?? 0)
                    let bScore = abs(b.cents - amount) + (day.map { abs(PaymentDates.calendar.component(.day, from: b.purchase.date) - $0) * 100 } ?? 0)
                    return aScore == bScore ? a.purchase.id.uuidString < b.purchase.id.uuidString : aScore < bScore
                }
                if let found { used.insert(found.purchase.id); excluded.insert(found.purchase.id.uuidString) }
            }
            var refundable = rows.filter { $0.cents > 0 && excluded.contains($0.purchase.id.uuidString) }
            for refund in rows where refund.cents < 0 && classifications[refund.purchase.id] == nil {
                if let i = refundable.firstIndex(where: { $0.cents == -refund.cents && $0.key == refund.key && $0.purchase.date <= refund.purchase.date }) {
                    excluded.insert(refund.purchase.id.uuidString); refundable.remove(at: i)
                }
            }
        }
        return excluded
    }
}
