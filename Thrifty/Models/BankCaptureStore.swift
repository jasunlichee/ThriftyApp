import Foundation
import Darwin

/// Deterministic, on-device categorization. Ambiguous merchants remain Uncategorized.
enum BankCategorizer {
    struct Profile: Codable {
        var categories: [String]
        var learned: [String: String]
        var ambiguous: Set<String>

        func category(for merchant: String) -> String {
            let key = BankCategorizer.key(merchant)
            if ambiguous.contains(key) { return "Uncategorized" }
            if let category = learned[key], categories.contains(category) { return category }
            let words = key.split(separator: " ")
            for count in stride(from: min(3, words.count), through: 1, by: -1) {
                let prefix = words.prefix(count).joined(separator: " ")
                if let category = learned[prefix], !ambiguous.contains(prefix), categories.contains(category) { return category }
            }
            if let predicted = MoneyboardClassifier.category(for: merchant) {
                let aliases = ["Groceries": "Grocery", "Entertainment": "Leisure", "Services": "Monthly"]
                if categories.contains(predicted) { return predicted }
                if let alias = aliases[predicted], categories.contains(alias) { return alias }
            }
            let rules: [(String, String)] = [
                (#"\b(UBER\s*\*?\s*EATS|DOORDASH|GRUBHUB|STARBUCKS|CHIPOTLE|MCDONALD'?S)\b"#, "Dining"),
                (#"^(?:UBR\*|UBER\s*\*?\s*TRIP\b|LYFT\b)"#, "Transport"),
                (#"\b(TRADER JOE'?S|WHOLE FOODS|SAFEWAY|KROGER|ALDI|H[ -]?MART)\b"#, "Grocery"),
                (#"^(?:NETFLIX|SPOTIFY|HULU)\b"#, "Monthly")
            ]
            for (pattern, category) in rules where categories.contains(category) {
                if merchant.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return category }
            }
            return "Uncategorized"
        }
    }

    static func key(_ merchant: String) -> String {
        merchant.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func profile(for user: ThriftyUser) -> Profile {
        var choices: [String: Set<String>] = [:]
        for pair in user.moneyboardMerchantDefaults ?? [] where pair.count == 2 && user.categories.contains(pair[1]) {
            choices[key(pair[0]), default: []].insert(pair[1])
        }
        for purchase in user.months.flatMap(\.purchases)
            where purchase.category != "Uncategorized" && user.categories.contains(purchase.category) {
            choices[key(purchase.name), default: []].insert(purchase.category)
        }
        return Profile(categories: user.categories,
                       learned: choices.compactMapValues { $0.count == 1 ? $0.first : nil },
                       ambiguous: Set(choices.filter { $0.value.count > 1 }.map(\.key)))
    }
}

/// Separate from the POC inbox. Only sanitized purchases and disposition codes are persisted.
final class BankCaptureStore: @unchecked Sendable {
    struct Entry: Codable, Identifiable, Equatable {
        var id: UUID
        var ownerID: String
        var merchant: String
        var amountMinor: Int
        var receivedAt: Date
        var category: String
        var imported = false
        var duplicateKey: String { "USD|\(amountMinor)|\(BankCategorizer.key(merchant))" }
    }
    struct Receipt: Codable, Identifiable {
        var id = UUID()
        var ownerID: String
        var receivedAt: Date
        var status: String // Static messages only; never the raw notification.
    }
    struct State: Codable {
        var enabled = false
        var ownerID: String?
        var profile: BankCategorizer.Profile?
        var entries: [Entry] = []
        var receipts: [Receipt] = []
    }
    enum Outcome {
        case captured(Entry), duplicate, disabled, rejected(ChaseNotificationParser.Reason), full
        var message: String {
            switch self {
            case .captured: return "Purchase captured in Thrifty. It will enter spending when the app opens."
            case .duplicate: return "Possible duplicate within 10 minutes. No second purchase captured."
            case .disabled: return "Bank capture is off. Sign in to Thrifty and enable it under Bank purchases."
            case .rejected(let reason): return reason.message
            case .full: return "Open Thrifty to sync captured purchases before capturing more."
            }
        }
    }
    enum StoreError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Bank capture is unavailable. Unlock your iPhone once after restarting and open Thrifty. Failed calls are not automatically retried." }
    }

    static let shared = BankCaptureStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(ProcessInfo.processInfo.arguments.contains("--thrifty-bank-ui-fixtures") ? "BankCapture-UITests" :
            (ProcessInfo.processInfo.arguments.contains("--thrifty-demo") ? "BankCaptureDemo" : "BankCapture"), isDirectory: true))
    let directory: URL
    private var dataURL: URL { directory.appendingPathComponent("purchases.json") }
    init(directory: URL) { self.directory = directory }

    func snapshot() throws -> State { try locked { try read() } }

    func configure(for user: ThriftyUser, enabled: Bool? = nil) throws {
        try locked {
            var state = try read()
            if state.ownerID != user.id { state.enabled = false }
            state.ownerID = user.id
            state.profile = BankCategorizer.profile(for: user)
            if let enabled = enabled { state.enabled = enabled }
            try write(state)
        }
    }

    func pauseCapture() throws {
        try locked { var state = try read(); state.enabled = false; try write(state) }
    }

    func removeAccountData(_ ownerID: String) throws {
        try locked {
            var state = try read()
            state.entries.removeAll { $0.ownerID == ownerID }
            state.receipts.removeAll { $0.ownerID == ownerID }
            if state.ownerID == ownerID {
                state.enabled = false
                state.ownerID = nil
                state.profile = nil
            }
            try write(state)
        }
    }

    func capture(_ text: String, title: String? = nil, subtitle: String? = nil, at date: Date = Date()) throws -> Outcome {
        try locked {
            var state = try read()
            guard state.enabled, let owner = state.ownerID, let profile = state.profile else {
                // A configured-but-disabled call still needs a diagnostic receipt.
                // Unconfigured calls have no account to attribute it to; never guess one.
                if let owner = state.ownerID {
                    state.receipts.append(Receipt(ownerID: owner, receivedAt: date, status: Outcome.disabled.message))
                    state.receipts = Array(state.receipts.suffix(100))
                    try write(state)
                }
                return .disabled
            }
            let result: Outcome
            switch ChaseNotificationParser.parse(text, title: title, subtitle: subtitle) {
            case .ignored(let reason), .needsReview(let reason): result = .rejected(reason)
            case .purchase(let candidate):
                if state.entries.contains(where: {
                    $0.ownerID == owner && $0.duplicateKey == candidate.duplicateKey && abs(date.timeIntervalSince($0.receivedAt)) <= 600
                }) {
                    result = .duplicate
                } else if state.entries.filter({ !$0.imported }).count >= 200 {
                    result = .full
                } else {
                    let entry = Entry(id: UUID(), ownerID: owner, merchant: candidate.merchant,
                                      amountMinor: candidate.amountMinor, receivedAt: date,
                                      category: profile.category(for: candidate.merchant))
                    state.entries.append(entry)
                    result = .captured(entry)
                }
            }
            state.receipts.append(Receipt(ownerID: owner, receivedAt: date, status: result.message))
            state.receipts = Array(state.receipts.suffix(100))
            prune(&state)
            try write(state)
            if case .captured(let entry) = result { WidgetBudgetPublisher.recordCapture(entry) }
            return result
        }
    }

    func acknowledge(_ ids: Set<UUID>, ownerID: String) throws {
        try locked {
            var state = try read()
            for index in state.entries.indices where state.entries[index].ownerID == ownerID && ids.contains(state.entries[index].id) {
                state.entries[index].imported = true
            }
            prune(&state)
            try write(state)
        }
    }

    private func prune(_ state: inout State) {
        let excess = state.entries.count - 500
        guard excess > 0 else { return }
        let removable = Set(state.entries.filter(\.imported).prefix(excess).map(\.id))
        state.entries.removeAll { removable.contains($0.id) }
    }

    private func read() throws -> State {
        guard FileManager.default.fileExists(atPath: dataURL.path) else { return State() }
        guard let data = try? Data(contentsOf: dataURL), data.count < 2_000_000,
              let state = try? JSONDecoder().decode(State.self, from: data),
              state.entries.count <= 500, state.receipts.count <= 100 else { throw StoreError.unavailable }
        return state
    }
    private func write(_ state: State) throws {
        try JSONEncoder().encode(state).write(to: dataURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func locked<T>(_ work: () throws -> T) throws -> T {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: directory.path)
            var url = directory
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            let lockURL = directory.appendingPathComponent("capture.lock")
            let descriptor = open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw StoreError.unavailable }
            defer { close(descriptor) }
            guard flock(descriptor, LOCK_EX) == 0 else { throw StoreError.unavailable }
            defer { flock(descriptor, LOCK_UN) }
            for file in [lockURL, dataURL] where FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: file.path)
            }
            return try work()
        } catch { throw StoreError.unavailable }
    }
}

extension ThriftyUser {
    /// The captured UUID is the ledger UUID, so a retry cannot insert it twice.
    @discardableResult
    mutating func importBankPurchases(_ entries: [BankCaptureStore.Entry], calendar: Calendar = .current) -> Int {
        var inserted = 0
        let profile = BankCategorizer.profile(for: self)
        var existing = Set(months.flatMap(\.purchases).map(\.id))
        for entry in entries.sorted(by: { $0.receivedAt < $1.receivedAt }) where entry.ownerID == id {
            guard entry.amountMinor > 0, entry.amountMinor <= 99_999_999_999,
                  existing.insert(entry.id).inserted,
                  let interval = calendar.dateInterval(of: .month, for: entry.receivedAt) else { continue }
            let category = profile.category(for: entry.merchant)
            var purchase = Purchase(id: entry.id, name: entry.merchant, date: entry.receivedAt,
                                    cost: Double(entry.amountMinor) / 100, category: category)
            purchase.changeCategory(to: category, appearance: categoryAppearance(for: category))
            if let index = months.firstIndex(where: { calendar.isDate($0.startDate, equalTo: entry.receivedAt, toGranularity: .month) }) {
                months[index].purchases.append(purchase)
            } else {
                let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
                months.append(Month(budget: budget, purchases: [purchase], startDate: interval.start, endDate: end))
            }
            inserted += 1
        }
        return inserted
    }
}

// Shared classifier snapshot from Moneyboard ui/merchants.js and merchant-model.js.
// Model trained from DoDataThings US Bank Transaction Categories v2 (MIT).
enum MoneyboardClassifier {
    static func category(for merchant: String) -> String? {
        let text = merchant.decomposedStringWithCompatibilityMapping.uppercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "[^A-Z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if text.range(of: ambiguous, options: .regularExpression) != nil && !text.hasPrefix("AMAZON PRIME") { return nil }
        for (category, pattern) in rules {
            if text.range(of: pattern, options: .regularExpression) != nil { return category }
        }
        let words = text.split(separator: " ")
        for length in stride(from: min(3, words.count), through: 1, by: -1) {
            if let category = model[words.prefix(length).joined(separator: " ")] { return category }
        }
        return nil
    }
    private static let ambiguous = "\\b(?:FEDEX|FED EX|VENMO|ZELLE|PAYPAL|PAY PAL|EBAY|E BAY|TEMU|AMAZON|AMZN|ETSY|APPLE COM BILL|CASH APP|STRIPE|MERCARI|OFFERUP|TIKTOK SHOP|MARKETPLACE|AMZ WOOT|PURCHASE BANK CHECK|STATEMENT CREDIT)\\b"
    private static let rules: [(String, String)] = [
        ("Housing", "\\b(?:BILTRENT|RENT|MORTGAGE|CARTERONTHEPARKRENT)\\b"),
        ("Utilities", "\\b(?:PUGET SOUND ENERGY|PSE COM|COMCAST|XFINITY|ELECTRICITY|ELECTRIC CO|WATER BILL|WATER DISTRICT|SEATTLE CITY LIGHT|SEATTLE PUBLIC UTILITIES|WASTE MANAGEMENT|T MOBILE|VERIZON|AT T WIRELESS|PACIFIC GAS|PG E)\\b"),
        ("Taxes", "\\b(?:IRS|FRANCHISE TAX|USATAXPYMT)\\b"),
        ("Payments", "\\bFID BKG SVC LLC MONEYLINE\\b"),
        ("Insurance", "\\b(?:HOMEOWNERS INSURANCE|METROMILE|STATE FARM|GEICO|ALLSTATE|PROGRESSIVE INSURANCE)\\b"),
        ("Health", "\\b(?:KP NCAL|KAISER PERMANENTE|PHARMACY|DENTAL|DENTIST|URGENT CARE|HOSPITAL|OPTOMETRY)\\b"),
        ("Transport", "\\b(?:COSTCO GAS|TESLA|SUPERCHARGER|PARKING|PARKMOBILE|SPOTHERO|DIAMOND PKG|BROWN BEAR AVONDALE|BELL LEXUS|CALTRAIN|CLIPPER TRANSIT|CLIPPER SYSTEMS|EVGATEWAY|UBER TRIP|LYFT|SHELL|CHEVRON|76 LANDESS|WA DOL|WAY COM|PUGET SOUNDS PLAZA PARKIN|CHARGEPOINT|ELECTRIFY AMERICA|ARCO|EXXON)\\b"),
        ("Travel", "\\b(?:EXPEDIA|HOTEL|AIRLINES|ALASKA AIR|DELTA AIR|SOUTHWES|SOUTHWEST|SWA PREMSEAT\\w*|UNITED \\d+ UNITED|UNITED UNITED|AIRBNB|MARRIOTT|HILTON|HYATT|MOTEL)\\b|^UNITED\\d"),
        ("Pokémon", "POKEMON|POKEUNLIMIT|THEPOKEHIVE|THE POKE HIVE"),
        ("Entertainment", "\\b(?:CINEMARK|FANDANGO|DISNEYLAND|DISNEY PLUS|ALAMO DRAFTHOUSE|DISCORD|DAVE BUSTERS|ACTIVATE TUKWILA|SANTA ANITA PARK|OLALLIE STATE PARK|BILL GRAHAM AMPHITH\\w*|TUTUGETHER|MOX BOARDING HOUSE|GAMESTOP|NINTENDO|RIOT|STEAM|STEAMGAMES|TEBEX|XSOLLA|TWITCH|NETFLIX|SPOTIFY|YOUTUBE|YT PRIMETIME|REALMS|PEACOCK (?:\\w+ )?PREMIUM|LIFE 4 CUTS|WIZARDS OF THE COAST|HULU|HBO MAX|AMC THEATRES|PALISADES ONLINE SALES)\\b"),
        ("Collectibles", "\\b(?:PSA ?CARD|COURTYARD IO|CATS COLLECTIBLES|DOTS CARD|EXP SHARE COLLCTBLE|VAULT X|POWER PACKS|SPOILSANDLOOT|GRADEDGUARD|GRDGUARD|PRICECHARTING|SPORTSCARDS|CARD SHOP|TRADING CARDS)\\b"),
        ("Services", "\\b(?:PATREON MEMBERSHIP|CHATGPT|OPENAI|ANTHROPIC|CLAUDE AI|GITHUB|VERCEL|RAILWAY COM|LINKEDIN\\w*|GOOGLE ONE|GOOGLE G1AI\\w*|WMT PLUS|WALMART MEMBER|SAMS CLUB RENEWAL|DASHPASS|DOORDASHDASHPASS|SAFE BOX ANNUAL FEE|KING COUNTY DC EFILING|LIFE CUTS|AMAZON PRIME|TALLYAI)\\b"),
        ("Dining", "\\b(?:BLENDERS MP GOLETA|CALI SPARTAN|HONS? WUN ?TUN HOUSE|WONTON|NUODLE|MARUGAME|CHICHA SAN CHEN|CHICHASANCHEN|7LEAVES\\w*|7 LEAVES|I ?TEA|MOLLY TEA|MOLLY MOON|SOMISOMI|DONGTINGCHUN|HONG KONG BANJUM|TOFU|KATSU|JOLLIBEE|RAISING CANE\\w*|IHOP|LANZHOU HANDPULLED|JELLY DONUT|OLIVE GARDEN|BCD WESTERN|FREEBIRDS|PLAZA HANSHIK|TAIER|SPICY POPO|TYPHOON COMMONS|BUCKSHOT HONEY|DAVIS CREAMERY|DOGSNTOTS|EGGSLUT|JOEY VALLEYFAIR|SALT STRAW|MILLET CREPE|SECRET SAUSAGE|TENDON KOHAKU|MALATOWN|DOUGH ZONE|DIN TAI FUNG|NOTHING BUNDT|PARIS BAGUETTE|TAIWAN SHIHLIN|WETZEL S PRETZELS|SUPREME DUMPLINGS|TRUE CAJUN|IKEA SEATLE REST|MS CM|NORTH PARK BITE|PLK GREAT MALL|PAPPERDELLES|REDROSE TAVERNE|CAFE|COFFEE|STARBUCKS|PHO|TERIYAKI|TACO|CHIPOTLE|RESTAURANT|PANDA EXPRESS|KITCHEN|YOGURTLAND|BURGER|PIZZA|SUSHI|UBER EATS|DOORDASH|GRUBHUB|BANGKOK BASIL|BOBA|MCDONALD\\w*|BAKERY|RAMEN|NOODLES?|UDON|HOT ?POT\\w*|BARBEQUE|BBQ|JUICE BAR|CHILI S|FOODHALL|FOOD TRUC\\w*|THAI CUISINE|PASTA|DINER|DIM SUM|ICE CREAM|TAQUERIA|BURRITO|SANDWICH|BAO|DUMPLINGS?|DONUTS?|TEA HOUSE|CHICK FIL A|WINGSTOP|SUBWAY|IN N OUT|FIVE GUYS|SHAKE SHACK|PANERA|PEETS)\\b|^TST "),
        ("Groceries", "\\b(?:COSTCO WHSE|ASIAN FAMILY MARKET|H MART|SAFEWAY|TRADER JOE|WHOLE FOODS|GROCERY|GROCERIES|365 MARKET|UWAJIMAYA|THE RIVER MART|QFC|KROGER|SPROUTS FARMERS MARKET|99 RANCH|ALBERTSONS)\\b"),
        ("Shopping", "\\b(?:TARGET|WALMART|SAMSCLUB|WWW COSTCO COM|ADIDAS|ABEBOOKS|BARNES NOBLE|BEST ?BUY\\w*|IKEA|HOME DEPOT|GAP ?OUTLET|NORTH FACE|TNF VALLEY FAIR|COLUMBIA|FOOT LOCKER|LEGO|LEVI S|LULULEMON\\w*|NEW ?BALANCE|NIKE|UNIQLO|SAMSUNG|UPLIFT DESK|STAPLES|COMFRT|HINOMI|KITH DRAWINGS|TIPSYELVES|MS RETAIL STORE|APPLE COM US|PRINTERVAL|WEVERSE|ECOMPANYSTORE|JURIA K SHOP|KS OUTLET)\\b"),
        ("Education", "\\b(?:TUITION|UDEMY|COURSERA|EDUCATIVE IO)\\b"),
        ("Personal care", "\\b(?:BARBER|HAIRCUT|NAIL SALON)\\b"),
        ("Donations", "\\bBENEVITY\\b")
    ]
    private static let model: [String: String] = [
        "24 HOUR": "Personal care",
        "99 RANCH": "Groceries",
        "ACCOUNT CLOSURE": "Services",
        "ACCOUNT MAINTENANCE": "Services",
        "ACE PARKING": "Transport",
        "ACH RETURN": "Services",
        "ACTIVISION": "Entertainment",
        "ADVANCE AUTO": "Transport",
        "AETNA": "Insurance",
        "AFLAC": "Insurance",
        "AIMCO": "Housing",
        "AIRBNB": "Travel",
        "AIRPORT PARKING": "Travel",
        "ALASKA AIRLINES": "Travel",
        "ALBERTSONS": "Groceries",
        "ALLIANT": "Housing",
        "ALLSTATE": "Insurance",
        "AMC THEATRES": "Entertainment",
        "AMERICAN AIRLINES": "Travel",
        "AMERICAN FAMILY": "Insurance",
        "AMERICAN HOME": "Insurance",
        "AMERICAN WATER": "Utilities",
        "AMERICAS BEST": "Health",
        "AMWELL": "Health",
        "ANCESTRY": "Services",
        "ANNUAL FEE": "Services",
        "ANTHEM": "Insurance",
        "ANTHROPIC": "Services",
        "ANYTIME FITNESS": "Personal care",
        "AQUA AMERICA": "Utilities",
        "AQUARIUM": "Entertainment",
        "ARBY S": "Dining",
        "ASIAN SUPERMARKET": "Groceries",
        "ASPEN DENTAL": "Health",
        "ATM FEE": "Services",
        "ATM OPERATOR": "Services",
        "ATM SERVICE": "Services",
        "ATM SURCHARGE": "Services",
        "AUTOZONE": "Transport",
        "AVALON COMMUNITIES": "Housing",
        "AVALON COMMUNITIESRENT": "Housing",
        "AXSTICKETS": "Entertainment",
        "BALANCE TRANSFER": "Services",
        "BARNES NOBLE": "Education",
        "BARSTOOL": "Entertainment",
        "BECU MORTGAGE": "Housing",
        "BECU PAYMENT": "Housing",
        "BELLAGIO": "Entertainment",
        "BEST WESTERN": "Travel",
        "BESTOW": "Insurance",
        "BETHPAGE": "Housing",
        "BETMGM": "Entertainment",
        "BETRIVERS": "Entertainment",
        "BETTER MORTGAGE": "Housing",
        "BETTERHELP": "Health",
        "BISHOPS": "Personal care",
        "BJ S WHOLESALE": "Groceries",
        "BLINK CHARGING": "Transport",
        "BLIZZARD": "Entertainment",
        "BLUE BOTTLE": "Dining",
        "BLUE CROSS": "Insurance",
        "BLUEMERCURY": "Personal care",
        "BOBA TEA": "Dining",
        "BOMBAY SPICE": "Dining",
        "BOOKING": "Travel",
        "BOOST MOBILE": "Utilities",
        "BOVADA": "Entertainment",
        "BOWLING": "Entertainment",
        "BOZZUTO": "Housing",
        "BRILLIANT": "Education",
        "BROOKFIELD": "Housing",
        "BUFFALO WILD": "Dining",
        "BUNGIE": "Entertainment",
        "BURGER": "Dining",
        "CA DMV": "Transport",
        "CAESARS": "Entertainment",
        "CALIBER HOME": "Housing",
        "CALTRAIN": "Transport",
        "CAMDEN PROPERTY": "Housing",
        "CARD REPLACEMENT": "Services",
        "CARDENAS": "Groceries",
        "CARL S": "Dining",
        "CARNIVAL": "Travel",
        "CASA OLE": "Dining",
        "CASELLA": "Utilities",
        "CASEY S": "Transport",
        "CASH ADVANCE": "Services",
        "CENTURION": "Travel",
        "CENTURYLINK": "Utilities",
        "CERAVE": "Personal care",
        "CEREBRAL": "Health",
        "CHARGEPOINT": "Transport",
        "CHASE MORTGAGE": "Housing",
        "CHECKERS": "Dining",
        "CHEESECAKE": "Dining",
        "CHEGG": "Education",
        "CHEVRON": "Transport",
        "CHICK": "Dining",
        "CHICKFILA": "Dining",
        "CHINA WOK": "Dining",
        "CHIPOTLE": "Dining",
        "CHOICE HOME": "Insurance",
        "CIGNA": "Insurance",
        "CINEMARK": "Entertainment",
        "CITGO": "Transport",
        "CITY PARKING": "Transport",
        "CITY WATER": "Utilities",
        "CLEAR ENROLLMENT": "Travel",
        "CLEVELAND CLINIC": "Health",
        "CLIMBING": "Entertainment",
        "CODECADEMY": "Education",
        "COLLEGE OF": "Education",
        "COMCAST": "Utilities",
        "COMFORT DENTAL": "Health",
        "COMMUNITY COLLEGE": "Education",
        "CONED": "Utilities",
        "COOK OUT": "Dining",
        "COST CUTTERS": "Personal care",
        "COSTCO GAS": "Transport",
        "COSTCO PHARMACY": "Health",
        "COSTCO WHSE": "Groceries",
        "COURSERA": "Education",
        "CROSSFIT": "Personal care",
        "CRUNCH FITNESS": "Personal care",
        "CULVER": "Dining",
        "CURRY": "Dining",
        "DAILY CASH": "Services",
        "DASHLANE": "Services",
        "DATACAMP": "Education",
        "DAVE BUSTER": "Entertainment",
        "DAVE S": "Dining",
        "DAVESHOTCHICKEN": "Dining",
        "DELTA AIR": "Travel",
        "DEPT OF": "Transport",
        "DERMALOGICA": "Personal care",
        "DIGNITY HEALTH": "Health",
        "DIN TAI": "Dining",
        "DISCOUNT TIRE": "Transport",
        "DISNEY CRUISE": "Travel",
        "DMV REGISTRATION": "Transport",
        "DOCTOR ON": "Health",
        "DOLLAR RENT": "Travel",
        "DOMINION": "Utilities",
        "DONE HEALTH": "Health",
        "DOUBLETREE": "Travel",
        "DR BROWN": "Health",
        "DR CHEN": "Health",
        "DR CLARK": "Health",
        "DR DAVIS": "Health",
        "DR GONZALEZ": "Health",
        "DR HARRIS": "Health",
        "DR JOHNSON": "Health",
        "DR JONES": "Health",
        "DR KIM": "Health",
        "DR LEWIS": "Health",
        "DR LOPEZ": "Health",
        "DR MARTIN": "Health",
        "DR MARTINEZ": "Health",
        "DR MOORE": "Health",
        "DR NGUYEN": "Health",
        "DR PATEL": "Health",
        "DR PEREZ": "Health",
        "DR ROBINSON": "Health",
        "DR RODRIGUEZ": "Health",
        "DR SANCHEZ": "Health",
        "DR SHAH": "Health",
        "DR TAYLOR": "Health",
        "DR WALKER": "Health",
        "DR WANG": "Health",
        "DR WHITE": "Health",
        "DR WILSON": "Health",
        "DR WONG": "Health",
        "DRAFTKINGS": "Entertainment",
        "DRIVING RANGE": "Entertainment",
        "DUKE ENERGY": "Utilities",
        "DUNKIN": "Dining",
        "DUTCH BROS": "Dining",
        "E ZPASS": "Transport",
        "EA GAMES": "Entertainment",
        "EL POLLO": "Dining",
        "ELECTRIFY": "Transport",
        "ELEMENTS MASSAGE": "Personal care",
        "ELPOLLOLOCO": "Dining",
        "ENTERGY": "Utilities",
        "ENTERPRISE": "Travel",
        "EPIC GAMES": "Entertainment",
        "EQUINOX": "Personal care",
        "EQUITY RESIDENTIAL": "Housing",
        "EQUITY RESIDENTIALRENT": "Housing",
        "ERIE INSURANCE": "Insurance",
        "ESCAPE ROOM": "Entertainment",
        "ESSEX": "Housing",
        "ETHIOPIAN": "Dining",
        "EVERSOURCE": "Utilities",
        "EXCESS TRANSACTION": "Services",
        "EXPEDIA": "Travel",
        "EXPEDITED SHIPPING": "Services",
        "EXXON": "Transport",
        "FACEBOOK MARKETPLACE": "Shopping",
        "FANDANGO": "Entertainment",
        "FANDUEL": "Entertainment",
        "FANTASTIC SAMS": "Personal care",
        "FARMERS INS": "Insurance",
        "FASTRAK": "Transport",
        "FATBURGER": "Dining",
        "FIRESTONE": "Transport",
        "FIVE GUYS": "Dining",
        "FLAGSTAR": "Housing",
        "FLORIDA POWER": "Utilities",
        "FLOYD": "Personal care",
        "FOOD 4": "Groceries",
        "FOOD LION": "Groceries",
        "FOODMAXX": "Groceries",
        "FOREIGN TRANSACTION": "Services",
        "FOXWOODS": "Entertainment",
        "FREDDY": "Dining",
        "FREEDOM MORTGAGE": "Housing",
        "FRESH MARKET": "Groceries",
        "FRONTIER AIRLINES": "Travel",
        "FUBOTV": "Entertainment",
        "GEICO": "Insurance",
        "GENTLE DENTAL": "Health",
        "GFL ENVIRONMENTAL": "Utilities",
        "GIANT EAGLE": "Groceries",
        "GITHUB": "Services",
        "GLOBAL ENTRY": "Travel",
        "GO KART": "Entertainment",
        "GOLD S": "Personal care",
        "GOLDEN 1": "Housing",
        "GOLDEN DRAGON": "Dining",
        "GOLF COURSE": "Entertainment",
        "GOOD TO": "Transport",
        "GREAT CLIPS": "Personal care",
        "GREYSTAR": "Housing",
        "GROCERY": "Groceries",
        "GROCOUTLT": "Groceries",
        "GUARANTEED RATE": "Housing",
        "GUILD MORTGAGE": "Housing",
        "GYRO KING": "Dining",
        "H E B": "Groceries",
        "H MART": "Groceries",
        "HABIT BURGER": "Dining",
        "HAIDILAO": "Dining",
        "HAMPTON": "Travel",
        "HAND STONE": "Personal care",
        "HARD ROCK": "Entertainment",
        "HARDEE": "Dining",
        "HARRAH": "Entertainment",
        "HARRIS TEETER": "Groceries",
        "HARTFORD": "Insurance",
        "HAVEN LIFE": "Insurance",
        "HCA HEALTHCARE": "Health",
        "HEARTLAND": "Health",
        "HERTZ": "Travel",
        "HILTON": "Travel",
        "HIMALAYAN": "Dining",
        "HIPPO": "Insurance",
        "HOLIDAY INN": "Travel",
        "HOME WARRANTY": "Insurance",
        "HOMESERVE": "Insurance",
        "HOMESITE": "Insurance",
        "HORSESHOE": "Entertainment",
        "HOTWIRE": "Travel",
        "HUGGING": "Services",
        "HUMANA": "Insurance",
        "HUNTINGTON LEARNING": "Education",
        "HYATT": "Travel",
        "I PASS": "Transport",
        "IN N OUT": "Dining",
        "INACTIVITY FEE": "Services",
        "INNOUT": "Dining",
        "INSUFFICIENT FUNDS": "Services",
        "INTELLIGENTSIA": "Dining",
        "INTERMOUNTAIN": "Health",
        "INTERNATIONAL WIRE FEE": "Services",
        "INVITATION HOMES": "Housing",
        "IRVINE COMPANY": "Housing",
        "JACK IN": "Dining",
        "JACKINTHEBOX": "Dining",
        "JBG SMITH": "Housing",
        "JERK CHICKEN": "Dining",
        "JETBLUE": "Travel",
        "JIFFY": "Transport",
        "JOLLIBEE": "Dining",
        "KAISER": "Health",
        "KAYAK": "Travel",
        "KBBQ HOUSE": "Dining",
        "KHAN ACADEMY": "Education",
        "KINDLE": "Shopping",
        "KROGER": "Groceries",
        "KUMON": "Education",
        "KURA SUSHI": "Dining",
        "LA FITNESS": "Personal care",
        "LASER TAG": "Entertainment",
        "LATE PAYMENT": "Services",
        "LAZ PARKING": "Transport",
        "LEMONADE": "Insurance",
        "LENSCRAFTERS": "Health",
        "LIBERTY MUTUAL": "Insurance",
        "LINCOLN FINANCIAL": "Insurance",
        "LINCOLN PROPERTY": "Housing",
        "LINODE": "Services",
        "LION SUPERMARKET": "Groceries",
        "LIQUOR": "Shopping",
        "LIVENATION": "Entertainment",
        "LOANCARE": "Housing",
        "LOANDEPOT": "Housing",
        "LUIGI": "Dining",
        "LYFT TRIP": "Transport",
        "MAA APT": "Housing",
        "MAA RENT": "Housing",
        "MAC COSMETICS": "Personal care",
        "MARATHON": "Transport",
        "MARKET BASKET": "Groceries",
        "MARRIOTT": "Travel",
        "MARUGAME": "Dining",
        "MARUKAI": "Groceries",
        "MASS MUTUAL": "Insurance",
        "MASSAGE": "Personal care",
        "MASTER SHIN": "Dining",
        "MASTERCLASS": "Education",
        "MATHNASIUM": "Education",
        "MAYO CLINIC": "Health",
        "MCGRAW": "Education",
        "MDLIVE": "Health",
        "MEDITERRANEAN": "Dining",
        "MEIJER": "Groceries",
        "METLIFE": "Insurance",
        "METRO BY": "Utilities",
        "MGM GRAND": "Entertainment",
        "MIDAS": "Transport",
        "MING S": "Dining",
        "MINI GOLF": "Entertainment",
        "MINIMUM BALANCE": "Services",
        "MINT MOBILE": "Utilities",
        "MISTER CAR": "Transport",
        "MITSUWA": "Groceries",
        "MLB TV": "Entertainment",
        "MOBIL": "Transport",
        "MOE S": "Dining",
        "MOHEGAN": "Entertainment",
        "MONTHLY SERVICE": "Services",
        "MORTGAGE": "Housing",
        "MOVEMENT MORTGAGE": "Housing",
        "MOVEMENT MORTGAGEMORTGAGE": "Housing",
        "MR COOPER": "Housing",
        "MSC CRUISES": "Travel",
        "MTG PMT": "Housing",
        "MUNICIPAL": "Utilities",
        "MUSEUM": "Entertainment",
        "MYBOOKIE": "Entertainment",
        "MYFITNESSPAL": "Services",
        "NAAN N": "Dining",
        "NANDO": "Dining",
        "NAPA AUTO": "Transport",
        "NATIONAL CAR": "Travel",
        "NATIONAL GRID": "Utilities",
        "NATIONSTAR": "Housing",
        "NATIONWIDE": "Insurance",
        "NATURAL GROCERS": "Groceries",
        "NAVY FEDERAL": "Housing",
        "NBA LEAGUE": "Entertainment",
        "NEW YORK LIFE": "Insurance",
        "NEW YORK TIMES": "Services",
        "NEWREZ": "Housing",
        "NFL SUNDAY": "Entertainment",
        "NHP FOUNDATION": "Housing",
        "NINTENDO": "Entertainment",
        "NORTHGATE": "Groceries",
        "NORTHWESTERN": "Insurance",
        "NORWEGIAN": "Travel",
        "NOTION": "Services",
        "O REILLY MEDIA": "Education",
        "OIL CHANGERS": "Transport",
        "OPTIMUM": "Utilities",
        "ORANGETHEORY": "Personal care",
        "OUTBACK": "Dining",
        "OVERDRAFT FEE": "Services",
        "PACIFIC DENTAL": "Health",
        "PACIFIC LIFE": "Insurance",
        "PACKT": "Education",
        "PANDA": "Dining",
        "PANDAEXPRESS": "Dining",
        "PAPER STATEMENT": "Services",
        "PARKME": "Transport",
        "PARKSMART": "Transport",
        "PARKWHIZ": "Transport",
        "PATELCO": "Housing",
        "PEACH PASS": "Transport",
        "PEARLE": "Health",
        "PEARSON": "Education",
        "PEKING": "Dining",
        "PENFED": "Housing",
        "PENNYMAC": "Housing",
        "PG AND": "Utilities",
        "PGANDE": "Utilities",
        "PHH MORTGAGE": "Housing",
        "PHILLIPS": "Transport",
        "PHO 99": "Dining",
        "PIGGLY": "Groceries",
        "PIKEPASS": "Transport",
        "PLANET FITNESS": "Personal care",
        "PLAYSTATION": "Entertainment",
        "PLURALSIGHT": "Education",
        "PLUSHCARE": "Health",
        "POINTSBET": "Entertainment",
        "POKE BOWL": "Dining",
        "PORTILLO": "Dining",
        "POTTERY": "Shopping",
        "PP APPLE": "Services",
        "PRICELINE": "Travel",
        "PRINCESS CRUISES": "Travel",
        "PRINCIPAL": "Housing",
        "PRIORITY PASS": "Travel",
        "PROGRESSIVE": "Insurance",
        "PROVIDENCE": "Health",
        "PRUDENTIAL": "Insurance",
        "PUBLIX": "Groceries",
        "QDOBA": "Dining",
        "QUICK QUACK": "Transport",
        "QUIKTRIP": "Transport",
        "RADISSON": "Travel",
        "RAISING": "Dining",
        "RAISINGCANES": "Dining",
        "RALLY": "Dining",
        "RALPH": "Groceries",
        "RAMEN": "Dining",
        "RANCH": "Groceries",
        "RECOLOGY": "Utilities",
        "REDDIT": "Services",
        "REGAL": "Entertainment",
        "RELATED COS": "Housing",
        "REPUBLIC SERVICES": "Utilities",
        "RETURNED ITEM": "Services",
        "RIOT GAMES": "Entertainment",
        "ROBLOX": "Entertainment",
        "ROCKET MORTGAGE": "Housing",
        "ROOSTERS": "Personal care",
        "ROYAL CARIBBEAN": "Travel",
        "SAFELITE": "Transport",
        "SAFEWAY": "Groceries",
        "SAKURA": "Dining",
        "SALLY": "Personal care",
        "SAM S": "Groceries",
        "SAN PEDRO": "Dining",
        "SAVEMART": "Groceries",
        "SCHOOL": "Education",
        "SCHOOLSFIRST": "Housing",
        "SEAFOOD": "Groceries",
        "SEMACONNECT": "Transport",
        "SEOUL": "Dining",
        "SEPHORA": "Personal care",
        "SESAME": "Health",
        "SHAW S": "Groceries",
        "SHAWARMA": "Dining",
        "SHEETZ": "Transport",
        "SHELL": "Transport",
        "SKATING": "Entertainment",
        "SKILLSHARE": "Education",
        "SMART AND": "Groceries",
        "SMARTFINAL": "Groceries",
        "SMOG CHECK": "Transport",
        "SMOG STATION": "Transport",
        "SNAPCHAT": "Services",
        "SOFI MORTGAGE": "Housing",
        "SOMISOMI": "Dining",
        "SONIC": "Dining",
        "SOUTHERN CALIFORNIA": "Utilities",
        "SOUTHWEST": "Travel",
        "SP PLUS": "Transport",
        "SPECTRUM": "Utilities",
        "SPEEDWAY": "Transport",
        "SPIRIT AIRLINES": "Travel",
        "SPORT CLIPS": "Personal care",
        "SPORTS CLIPS": "Personal care",
        "SPOTHERO": "Transport",
        "SPROUTS": "Groceries",
        "SQUARE ENIX": "Entertainment",
        "STARLINK": "Utilities",
        "STATE DMV": "Transport",
        "STATE FARM": "Insurance",
        "STEAK": "Dining",
        "STEAM": "Entertainment",
        "STOP PAYMENT": "Services",
        "STOP SHOP": "Groceries",
        "STUBHUB": "Entertainment",
        "SUBSTACK": "Services",
        "SUNOCO": "Transport",
        "SUNPASS": "Transport",
        "SUNPOWER": "Utilities",
        "SUNRUN": "Utilities",
        "SUPERCUTS": "Personal care",
        "SUSHI": "Dining",
        "SUTTER": "Health",
        "SWIMMING": "Entertainment",
        "SYLVAN": "Education",
        "T MOBILE": "Utilities",
        "TACO BELL": "Dining",
        "TACOS": "Dining",
        "TAKE 5": "Transport",
        "TALKSPACE": "Health",
        "TAQUERIA": "Dining",
        "TELADOC": "Health",
        "TESLA ENERGY": "Utilities",
        "TESLA SUPERCHARGER": "Transport",
        "TEXAS ROADHOUSE": "Dining",
        "THE ORDINARY": "Personal care",
        "THEME PARK": "Entertainment",
        "TICKETMASTER": "Entertainment",
        "TIGER SUGAR": "Dining",
        "TIKKA": "Dining",
        "TIKTOK SHOP": "Shopping",
        "TINDER": "Services",
        "TOFU HOUSE": "Dining",
        "TOPGOLF": "Entertainment",
        "TRADER JOE": "Groceries",
        "TRADERJOES": "Groceries",
        "TRAMPOLINE": "Entertainment",
        "TRANSAMERICA": "Insurance",
        "TRAVELERS": "Insurance",
        "TRAVELOCITY": "Travel",
        "TRIPADVISOR": "Travel",
        "TSA PRECHECK": "Travel",
        "TXTAG": "Transport",
        "UBER EATS": "Dining",
        "UBER TRIP": "Transport",
        "UBISOFT": "Entertainment",
        "UDEMY": "Education",
        "UDR INC": "Housing",
        "ULTA BEAUTY": "Personal care",
        "ULTA SALON": "Personal care",
        "UNITED AIRLINES": "Travel",
        "UNITED HEALTHCARE": "Insurance",
        "UNITED WHOLESALE": "Housing",
        "UNIVERSITY": "Education",
        "US BANK MORTGAGE": "Housing",
        "US MOBILE": "Utilities",
        "VALERO": "Transport",
        "VALVE": "Entertainment",
        "VARSITY": "Education",
        "VEHICLE REGISTRATION": "Transport",
        "VERIZON": "Utilities",
        "VISIONWORKS": "Health",
        "VIVINT": "Utilities",
        "VOLTA": "Transport",
        "WAL MART": "Shopping",
        "WARBY": "Health",
        "WASTE CONNECTIONS": "Utilities",
        "WASTE MANAGEMENT": "Utilities",
        "WATER UTILITY": "Utilities",
        "WEGMANS": "Groceries",
        "WELLS FARGO MORTGAGE": "Housing",
        "WELLS FARGO MORTGAGEMORTGAGE": "Housing",
        "WENDY": "Dining",
        "WESTERN DENTAL": "Health",
        "WHOLE FOODS": "Groceries",
        "WHOLEFDS": "Groceries",
        "WINCO": "Groceries",
        "WINGSTOP": "Dining",
        "WINN DIXIE": "Groceries",
        "WIRE TRANSFER FEE": "Services",
        "WMATA": "Transport",
        "WYNDHAM": "Travel",
        "WYZANT": "Education",
        "X CORP": "Services",
        "X PREMIUM": "Services",
        "XCEL ENERGY": "Utilities",
        "XFINITY": "Utilities",
        "YOUTUBE": "Services",
        "ZENNI": "Health",
        "ZIPS CAR": "Transport"
    ]
}

extension MoneyboardClassifier {
    static let license = """
The merchant prefix model was derived from US Bank Transaction Categories v2
by DoDataThings, https://huggingface.co/datasets/DoDataThings/us-bank-transaction-categories-v2

MIT License
Copyright (c) DoDataThings

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

"""
}
