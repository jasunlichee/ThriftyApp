import Foundation

/// Conservative US purchase-alert parsing shared by capture and the isolated test inbox.
/// Input text is transient. Never log, persist, or return it in an error.
enum ChaseNotificationParser {
    struct Candidate: Equatable {
        let merchant: String
        let amountMinor: Int
        let currency = "USD"

        var duplicateKey: String {
            let name = merchant.lowercased().components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }.joined(separator: " ")
            return "\(currency)|\(amountMinor)|\(name)"
        }
    }

    enum Reason: String, Codable {
        case invalidInput, security, declined, refund, nonPurchase
        case unsupportedCurrency, ambiguousAmount, unsupportedFormat

        var message: String {
            switch self {
            case .invalidInput: return "No usable notification text. Nothing saved."
            case .security: return "Security or verification alert ignored. Nothing saved."
            case .declined: return "Declined or reversed purchase ignored. Nothing saved."
            case .refund: return "Refund or credit ignored. No spending entry created."
            case .nonPurchase: return "Payment, transfer, balance, statement, or informational alert ignored. Nothing saved."
            case .unsupportedCurrency: return "Only US-dollar purchase alerts are supported. Nothing saved."
            case .ambiguousAmount: return "Missing, malformed, or multiple amounts. Nothing saved."
            case .unsupportedFormat: return "Unrecognized purchase format. Nothing saved; review in your bank app."
            }
        }
    }

    enum Result: Equatable {
        case purchase(Candidate)
        case ignored(Reason)
        case needsReview(Reason)
    }

    static func parse(_ rawText: String, title: String? = nil, subtitle: String? = nil) -> Result {
        let fields = [title ?? "", subtitle ?? "", rawText]
        guard fields.reduce(0, { $0 + $1.utf8.count }) <= 4096,
              !fields.contains(where: { field in
                  field.unicodeScalars.contains {
                      CharacterSet.controlCharacters.contains($0) && !CharacterSet.whitespacesAndNewlines.contains($0)
                  }
              }) else { return .needsReview(.invalidInput) }
        let text = normalized(rawText)
        let context = fields.map(normalized).filter { !$0.isEmpty }.joined(separator: " ")

        // A negative/security title or subtitle takes precedence over a purchase-like body.
        if contains(#"\b(security|verify|verification|passcode|otp|fraud|suspicious|password|login|unrecognized)\b|one[- ]time|sign[- ]in|did you|was this you|\bcode\b"#, in: context) {
            return .ignored(.security)
        }
        if contains(#"\b(declined|denied|reversed|cancelled|canceled|voided|unsuccessful)\b|not approved|not authorized|not authorised|not completed|could not|wasn't approved|\b(attempt|attempted|dispute|disputed)\b"#, in: context) {
            return .ignored(.declined)
        }
        if contains(#"\b(refund|refunded|credited|cashback)\b|credit (of|for|posted)|cash back"#, in: context) {
            return .ignored(.refund)
        }
        if contains(#"\b(payment|transfer|balance|withdrawal|deposit|statement|due)\b"#, in: context) ||
            contains(#"^(?:Your )?latest insights\b"#, in: text) {
            return .ignored(.nonPurchase)
        }
        guard !text.isEmpty else { return .needsReview(.invalidInput) }
        if contains(#"\b(EUR|GBP|CAD|AUD|NZD|HKD|SGD|JPY|CNY|MXN|CHF|INR|KRW|BRL|ZAR|SEK|NOK|DKK|PLN|TRY|THB|TWD|AED|ILS)\b|[€£¥]|CA\$|AU\$"#, in: context) {
            return .needsReview(.unsupportedCurrency)
        }

        let money = #"\$((?:[1-9][0-9]{0,2}(?:,[0-9]{3})+|0|[1-9][0-9]*)(?:\.[0-9]{2})?)(?![0-9.,])"#
        let markers = text.filter { $0 == "$" }.count

        // Observed Wells Fargo push shape, reproduced in tests only with synthetic data.
        // Its SECOND amount is the user's alert threshold, not another purchase or a balance.
        // Accept the card mask only at this exact boundary; discard its digits entirely.
        let wells = #"^(?:Wells Fargo: )?You made a purchase of "# + money +
            #" at (.+?) with card (?:\.{3}|…)[0-9]{4}\. This is over the "# + money + #" limit you set\.?$"#
        if let parts = captures(wells, in: text), parts.count == 3 {
            guard markers == 2, let amount = validPurchaseAmount(parts[0]),
                  let threshold = minorUnits(parts[2]), threshold >= 0, threshold <= 99_999_999_999 else {
                return .needsReview(.ambiguousAmount)
            }
            guard amount > threshold, let merchant = safeMerchant(parts[1]) else {
                return .needsReview(.unsupportedFormat)
            }
            return .purchase(Candidate(merchant: merchant, amountMinor: amount))
        }

        // User-observed Citi "Transaction Exceeds" alert. The trailing digits and
        // navigation text identify field boundaries only; neither is retained.
        let citi = #"^(?:Citi Alert: Transaction Exceeds )?A "# + money +
            #" transaction was made at (.+?) on card ending in [0-9]{4}\.(?: View details now\.)?$"#
        if let parts = captures(citi, in: text), parts.count == 2 {
            guard markers == 1, let amount = validPurchaseAmount(parts[0]) else {
                return .needsReview(.ambiguousAmount)
            }
            guard let merchant = safeMerchant(parts[1]) else { return .needsReview(.unsupportedFormat) }
            return .purchase(Candidate(merchant: merchant, amountMinor: amount))
        }

        // Observed Chase push shape includes a card-product prefix and an ET timestamp.
        // Neither the product text nor the timestamp is stored as part of the merchant.
        let datePattern = #"(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (?:[1-9]|[12][0-9]|3[01]), [0-9]{4} at (?:[1-9]|1[0-2]):[0-5][0-9] (?:AM|PM) ET"#
        let chase = #"^(?:Chase [A-Za-z][A-Za-z0-9 &'’.-]{0,79}: )?You made a "# + money +
            #" transaction with (.+?) on ("# + datePattern + #")\.?$"#
        if let parts = captures(chase, in: text), parts.count == 3 {
            guard markers == 1, let amount = validPurchaseAmount(parts[0]) else { return .needsReview(.ambiguousAmount) }
            guard let merchant = safeMerchant(parts[1]), validEasternTimestamp(parts[2]) else {
                return .needsReview(.unsupportedFormat)
            }
            return .purchase(Candidate(merchant: merchant, amountMinor: amount))
        }

        // Preserve the original narrow synthetic/manual formats. Unknown multi-amount text
        // still fails closed; the Wells threshold rule above is the only explicit exception.
        guard markers == 1, let amountText = captures(money, in: text)?.first,
              let minor = validPurchaseAmount(amountText) else { return .needsReview(.ambiguousAmount) }
        // Bank labels are optional because Shortcuts usually passes Body alone. Labels
        // select no trusted identity: the user chooses the notification-source apps.
        // These shared grammars are synthetic-tested, not verified bank-specific formats.
        let banks = #"Chase|Wells Fargo|Citi(?:bank| Mobile)?|Bank of America|BofA|Capital One|American Express|Amex|Discover|U\.S\. Bank|US Bank|PNC(?: Bank)?|Truist|TD Bank|USAA|Navy Federal|Regions(?: Bank)?|Citizens(?: Bank)?|Fifth Third(?: Bank)?|Huntington(?: Bank)?|Santander|Ally(?: Bank)?|SoFi|BMO|HSBC|Synchrony|Barclays"#
        let prefix = #"^(?:(?:"# + banks + #")(?: alert)?:? )?"#
        // Strip only an exact card boundary, never save card suffixes as a merchant.
        let card = #"(?:your )?(?:credit |debit )?card(?: (?:ending in|ending|ending with) [0-9]{4}| (?:\*{4}|x{4}|\.{3}|…)[0-9]{4})?"#
        let suffix = #"(?: (?:with|using|on) "# + card + #")?\.?$"#
        let patterns = [
            prefix + #"(?:You made a |A |Your )?"# + money + #" purchase (?:at|from) (.+?)"# + suffix,
            prefix + #"(?:You made a purchase of |A purchase (?:of|for) |Purchase (?:of|for) )"# + money + #" (?:at|from) (.+?)(?: was made| was approved)?"# + suffix,
            prefix + #"(?:You spent |You were charged )"# + money + #" at (.+?)"# + suffix,
            prefix + #"(?:A charge of |A purchase of )"# + money + #" at (.+?) was approved"# + suffix,
            prefix + #"(?:A purchase of |A purchase for )"# + money + #" was made at (.+?)"# + suffix
        ]
        for pattern in patterns {
            guard let values = captures(pattern, in: text), values.count == 2 else { continue }
            guard let merchant = safeMerchant(values[1]) else { return .needsReview(.unsupportedFormat) }
            return .purchase(Candidate(merchant: merchant, amountMinor: minor))
        }
        let cardFirst = prefix + #"(?:Your |Your credit |Your debit )card (?:ending in |ending |ending with |\*{4}|x{4}|\.{3}|…)[0-9]{4} was used for (?:a purchase of |a |)"# + money + #"(?: purchase)? at (.+?)\.?$"#
        if let values = captures(cardFirst, in: text), values.count == 2,
           let merchant = safeMerchant(values[1]) {
            return .purchase(Candidate(merchant: merchant, amountMinor: minor))
        }
        return .needsReview(.unsupportedFormat)
    }

    private static func normalized(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func safeMerchant(_ text: String) -> String? {
        let merchant = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Domain-style merchant names and processor asterisks are legitimate descriptors.
        // A bounded #store-number token is a legitimate merchant identifier. Exempt
        // only that token from the digit safeguard; retain it in the merchant name.
        // Unmarked long numbers, card/account data, links, and truncation stay blocked.
        let privacyCheck = merchant.replacingOccurrences(
            of: #"(?:^| )#[0-9]{4,6}(?= |$)"#, with: " ", options: .regularExpression)
        guard merchant.count <= 80, !merchant.contains("…"), !merchant.contains("..."),
              contains(#"^[A-Za-z0-9][A-Za-z0-9 &'’.,#()/+*\-]*$"#, in: merchant),
              !contains(#"[0-9]{4,}|\b(card|account|ending|https?|www|chase)\b"#, in: privacyCheck) else { return nil }
        return merchant
    }

    private static func validPurchaseAmount(_ text: String) -> Int? {
        guard let value = minorUnits(text), value > 0, value <= 99_999_999_999 else { return nil }
        return value
    }

    private static func validEasternTimestamp(_ text: String) -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a 'ET'"
        formatter.isLenient = false
        return formatter.date(from: text) != nil
    }

    private static func minorUnits(_ amount: String) -> Int? {
        let parts = amount.replacingOccurrences(of: ",", with: "").split(separator: ".")
        guard let wholeText = parts.first, let whole = Int(wholeText), whole <= 999_999_999 else { return nil }
        let cents = parts.count == 2 ? Int(parts[1]) : 0
        guard let cents = cents else { return nil }
        return whole * 100 + cents
    }

    private static func contains(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).compactMap {
            guard let range = Range(match.range(at: $0), in: text) else { return nil }
            return String(text[range])
        }
    }
}

enum ChaseSyntheticFixtures {
    static let purchase = "Chase: You made a $12.34 purchase at SYNTHETIC CAFE with your card ending in 1234."
    // Same structures as the user-observed pushes; every value is synthetic.
    static let observedChase = "Chase Example Rewards Visa: You made a $12.34 transaction with SYNTHETIC MARKET.COM on Jan 15, 2026 at 9:10 AM ET."
    static let observedCiti = "A $23.45 transaction was made at SYNTHETIC PUB VANCOUVER CA on card ending in 0000. View details now."
    static let observedWells = "You made a purchase of $23.45 at SYNTH* PENDING.RIDE.COM with card …0000. This is over the $1.00 limit you set."
    static let examples: [(name: String, text: String)] = [
        ("Purchase", purchase),
        ("Citi purchase", observedCiti),
        ("Wells Fargo purchase", observedWells),
        ("Same purchase again", purchase),
        ("Declined purchase", "Chase: Your $12.34 purchase at SYNTHETIC CAFE was declined."),
        ("Refund", "Chase: A refund of $12.34 from SYNTHETIC CAFE was credited to your card."),
        ("Security alert", "Chase: Did you make a $12.34 purchase at SYNTHETIC CAFE? Verify this activity."),
        ("Verification code", "Chase: Your one-time verification code is 000000."),
        ("Multiple amounts", "Chase: A $12.34 purchase at SYNTHETIC CAFE. Balance: $100.00."),
        ("Unsupported format", "Chase: New activity available. Open Chase to review.")
    ]
}
