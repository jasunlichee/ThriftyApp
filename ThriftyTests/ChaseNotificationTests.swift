import XCTest
import AppIntents
import FirebaseCore
@testable import Thrifty

final class ChaseNotificationTests: XCTestCase {
    func testIsolatedHostDoesNotInitializeFirebase() {
        XCTAssertTrue(ChasePOCLaunch.isEnabled)
        XCTAssertNil(FirebaseApp.app())
    }

    private func makeStore() throws -> ChasePOCStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return ChasePOCStore(directory: folder)
    }

    func testExplicitPurchaseExtractsOnlyMerchantAndMinorUnits() {
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.purchase),
                       .purchase(.init(merchant: "SYNTHETIC CAFE", amountMinor: 1234)))
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: A purchase of $1,234.56 at SYNTHETIC STORE was made on your card ending in 4321."),
                       .purchase(.init(merchant: "SYNTHETIC STORE", amountMinor: 123456)))
        XCTAssertEqual(ChaseNotificationParser.parse("$5 purchase at SYNTHETIC CAFE."),
                       .purchase(.init(merchant: "SYNTHETIC CAFE", amountMinor: 500)))
    }

    func testRejectsNonPurchaseAlertsBeforePositiveMatching() {
        let examples: [(String, ChaseNotificationParser.Reason)] = [
            ("Chase: Your $12.34 purchase at SYNTHETIC CAFE was declined.", .declined),
            ("Chase: Your $12.34 purchase at SYNTHETIC CAFE was reversed.", .declined),
            ("Chase: A refund of $12.34 from SYNTHETIC CAFE was credited to your card.", .refund),
            ("Chase: Did you make a $12.34 purchase at SYNTHETIC CAFE?", .security),
            ("Chase: You made a $12.34 purchase at SYNTHETIC CAFE. Verification code 000000.", .security),
            ("Chase: Your payment of $12.34 was received.", .nonPurchase)
        ]
        for (text, reason) in examples {
            XCTAssertEqual(ChaseNotificationParser.parse(text), .ignored(reason))
        }
    }

    func testRejectsMalformedOrAmbiguousAmounts() {
        for amount in ["$12.345", "$1,23.45", "$1.2", "$01.00", "$-12.34", "$0.00", "$1000000000.00", "$999999999999999999999999.99", "$1..00"] {
            let parsed = ChaseNotificationParser.parse("Chase: You made a \(amount) purchase at SYNTHETIC CAFE.")
            XCTAssertEqual(parsed, .needsReview(.ambiguousAmount), amount)
        }
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: You made a $12.34 purchase at SYNTHETIC CAFE. Available $90.00."), .needsReview(.ambiguousAmount))
    }

    func testRejectsForeignCurrencyAndUnsupportedInput() {
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: You made a CAD $12.34 purchase at SYNTHETIC CAFE."), .needsReview(.unsupportedCurrency))
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: You made a €12.34 purchase at SYNTHETIC CAFE."), .needsReview(.unsupportedCurrency))
        XCTAssertEqual(ChaseNotificationParser.parse(""), .needsReview(.invalidInput))
        XCTAssertEqual(ChaseNotificationParser.parse(String(repeating: "x", count: 4097)), .needsReview(.invalidInput))
        XCTAssertEqual(ChaseNotificationParser.parse("\u{0}Chase: You made a $12.34 purchase at SYNTHETIC CAFE."), .needsReview(.invalidInput))
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: New activity available."), .needsReview(.ambiguousAmount))
        XCTAssertEqual(ChaseNotificationParser.parse("Chase: You made a $12.34 purchase at SYNTHETIC…"), .needsReview(.unsupportedFormat))
    }

    func testDoesNotStoreCardAccountURLOrCodeAsMerchant() {
        for merchant in ["card ending in 1234", "account 12345678", "SYNTHETIC https://example.invalid", "SYNTHETIC 123456", "SYNTHETIC www.example.com"] {
            let parsed = ChaseNotificationParser.parse("Chase: You made a $12.34 purchase at \(merchant).")
            guard case .needsReview = parsed else { return XCTFail("Unsafe merchant accepted") }
        }
    }

    func testObservedChasePushExtractsMerchantWithoutProductOrDate() {
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedChase),
                       .purchase(.init(merchant: "SYNTHETIC MARKET.COM", amountMinor: 1234)))
        let noProduct = ChaseSyntheticFixtures.observedChase.replacingOccurrences(of: "Chase Example Rewards Visa: ", with: "")
        XCTAssertEqual(ChaseNotificationParser.parse(noProduct),
                       .purchase(.init(merchant: "SYNTHETIC MARKET.COM", amountMinor: 1234)))
    }

    func testObservedWellsPushUsesPurchaseAmountNotAlertThreshold() {
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedWells),
                       .purchase(.init(merchant: "SYNTH* PENDING.RIDE.COM", amountMinor: 2345)))
        let threeDots = ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "…0000", with: "...4321")
        XCTAssertEqual(ChaseNotificationParser.parse(threeDots),
                       .purchase(.init(merchant: "SYNTH* PENDING.RIDE.COM", amountMinor: 2345)))
        let wrapped = ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: " at ", with: "\n at ")
        XCTAssertEqual(ChaseNotificationParser.parse(wrapped),
                       .purchase(.init(merchant: "SYNTH* PENDING.RIDE.COM", amountMinor: 2345)))
    }

    func testObservedTemplatesRejectInvalidThresholdDatesAndExtraAmounts() {
        let bad = [
            ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "$1.00", with: "$50.00"),
            ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "$1.00", with: "$1.001"),
            ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "$23.45", with: "$0.00"),
            ChaseSyntheticFixtures.observedWells + " Also $2.00.",
            ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "SYNTH* PENDING.RIDE.COM", with: "SYNTH…"),
            ChaseSyntheticFixtures.observedChase.replacingOccurrences(of: "Jan 15", with: "Feb 30"),
            ChaseSyntheticFixtures.observedChase.replacingOccurrences(of: "ET.", with: "ET. Also $2.00."),
            ChaseSyntheticFixtures.observedChase.replacingOccurrences(of: "SYNTHETIC MARKET.COM", with: "https://example.invalid")
        ]
        for text in bad {
            guard case .needsReview = ChaseNotificationParser.parse(text) else { return XCTFail("Malformed observed-format input accepted") }
        }
    }

    func testTitleAndSubtitleOverridePurchaseBody() {
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedChase, title: "Purchase declined"), .ignored(.declined))
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedWells, subtitle: "Security alert"), .ignored(.security))
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedWells, title: "Refund posted"), .ignored(.refund))
        XCTAssertEqual(ChaseNotificationParser.parse("", title: "Verification code"), .ignored(.security))
    }

    func testStatementsAndInformationalAlertsAreIgnored() {
        XCTAssertEqual(ChaseNotificationParser.parse("Your statement for card …0000 is available."), .ignored(.nonPurchase))
        XCTAssertEqual(ChaseNotificationParser.parse("Your latest insights are available."), .ignored(.nonPurchase))
    }

    func testMajorUSBankLabelsAcceptClearSharedPurchaseGrammar() {
        // Synthetic compatibility fixtures; these are not claimed real bank templates.
        let labels = ["Chase", "Wells Fargo", "Citi", "Citibank", "Bank of America", "BofA",
                      "Capital One", "American Express", "Amex", "Discover", "U.S. Bank", "US Bank",
                      "PNC", "Truist", "TD Bank", "USAA", "Navy Federal", "Regions", "Citizens",
                      "Fifth Third", "Huntington", "Santander", "Ally", "SoFi", "BMO", "HSBC", "Synchrony", "Barclays"]
        for bank in labels {
            XCTAssertEqual(ChaseNotificationParser.parse("\(bank): You made a $23.45 purchase at SYNTHETIC MARKET."),
                           .purchase(.init(merchant: "SYNTHETIC MARKET", amountMinor: 2345)), bank)
            XCTAssertEqual(ChaseNotificationParser.parse("You spent $23.45 at SYNTHETIC MARKET.", title: bank),
                           .purchase(.init(merchant: "SYNTHETIC MARKET", amountMinor: 2345)), bank)
        }
    }

    func testSharedPurchaseGrammarsDiscardCardSuffixes() {
        let bodies = [
            "Capital One: You spent $23.45 at SYNTHETIC MARKET.",
            "American Express: You were charged $23.45 at SYNTHETIC MARKET.",
            "Bank of America: A charge of $23.45 at SYNTHETIC MARKET was approved.",
            "Citi: Your $23.45 purchase at SYNTHETIC MARKET on your credit card ending in 4321.",
            "Discover: A purchase for $23.45 was made at SYNTHETIC MARKET.",
            "U.S. Bank: Your debit card ending in 4321 was used for a $23.45 purchase at SYNTHETIC MARKET.",
            "PNC: You made a purchase of $23.45 at SYNTHETIC MARKET with card ****4321.",
            "Truist: A purchase of $23.45 at SYNTHETIC MARKET was approved using your card …4321.",
            "TD Bank: A $23.45 purchase from SYNTHETIC MARKET.",
            "USAA: Purchase of $23.45 at SYNTHETIC MARKET."
        ]
        for body in bodies {
            XCTAssertEqual(ChaseNotificationParser.parse(body),
                           .purchase(.init(merchant: "SYNTHETIC MARKET", amountMinor: 2345)), body)
        }
    }

    func testSharedBankRulesDoNotTurnOtherActivityIntoSpending() {
        let examples = [
            "Capital One: You spent $23.45 at SYNTHETIC MARKET. Available balance $100.00.",
            "Citi: Your $23.45 purchase at SYNTHETIC MARKET was not authorized.",
            "American Express: A charge of $23.45 at SYNTHETIC MARKET was approved. Verify this activity.",
            "Discover: You were charged $23.45 at SYNTHETIC MARKET. Refund pending.",
            "PNC: Your payment of $23.45 was approved.",
            "Bank of America: A purchase of $23.45 at SYNTHETIC MARKET was disputed.",
            "TD Bank: Attempted purchase of $23.45 at SYNTHETIC MARKET.",
            "USAA: You spent CAD $23.45 at SYNTHETIC MARKET.",
            "Truist: You spent $23.45 at SYNTHETIC MARKET on account 12345678.",
            "Capital One: You spent $23.45 at SYNTHETIC…",
            "Citi: You spent $23.45 at SYNTHETIC MARKET. Also $10.00.",
            "Ally: Special offer: spend $23.45 at SYNTHETIC MARKET.",
            "BMO: You spent $23.45 at SYNTHETIC MARKET to earn cash back.",
            "SoFi: You spent $0.00 at SYNTHETIC MARKET."
        ]
        for body in examples {
            if case .purchase = ChaseNotificationParser.parse(body) { XCTFail("Non-purchase accepted: \(body)") }
        }
        XCTAssertEqual(ChaseNotificationParser.parse("You spent $23.45 at SYNTHETIC MARKET.", title: "Declined"), .ignored(.declined))
        XCTAssertEqual(ChaseNotificationParser.parse("You spent $23.45 at SYNTHETIC MARKET.", subtitle: "Security alert"), .ignored(.security))
    }

    func testObservedCitiTransactionExceedsAlertDropsCardAndFooter() {
        let expected = ChaseNotificationParser.Result.purchase(.init(merchant: "SYNTHETIC PUB VANCOUVER CA", amountMinor: 2345))
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedCiti, title: "Citi Alert: Transaction Exceeds"), expected)
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedCiti), expected)
        XCTAssertEqual(ChaseNotificationParser.parse("Citi Alert: Transaction Exceeds\n" + ChaseSyntheticFixtures.observedCiti), expected)
        XCTAssertEqual(ChaseNotificationParser.parse(ChaseSyntheticFixtures.observedCiti.replacingOccurrences(of: " View details now.", with: "")), expected)
    }

    func testCitiMerchantStoreNumberDoesNotExposeCardSuffix() throws {
        let merchant = "SYNTHETIC'S #12345 VANCOUVER CA"
        let text = ChaseSyntheticFixtures.observedCiti.replacingOccurrences(
            of: "SYNTHETIC PUB VANCOUVER CA", with: merchant)
        let expected = ChaseNotificationParser.Result.purchase(.init(merchant: merchant, amountMinor: 2345))
        XCTAssertEqual(ChaseNotificationParser.parse(text), expected)
        XCTAssertEqual(ChaseNotificationParser.parse(text, title: "Citi Alert: Transaction Exceeds"), expected)
        let store = try makeStore()
        XCTAssertEqual(try store.process(text, source: .synthetic), .queued)
        XCTAssertEqual(try store.snapshot().entries.first?.merchant, merchant)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("0000"))
        XCTAssertFalse(saved.contains("View details"))
        XCTAssertFalse(saved.contains("on card"))
    }

    func testStoreNumberExceptionStillRejectsSensitiveNumbers() {
        for merchant in ["SYNTHETIC 12345", "SYNTHETIC #1234567890123456",
                         "SYNTHETIC #12345 4321", "SYNTHETIC #12345 ACCOUNT",
                         "SYNTHETIC #12345ENDING", "SYNTHETIC #12345/4321"] {
            let text = ChaseSyntheticFixtures.observedCiti.replacingOccurrences(
                of: "SYNTHETIC PUB VANCOUVER CA", with: merchant)
            XCTAssertEqual(ChaseNotificationParser.parse(text), .needsReview(.unsupportedFormat))
        }
    }

    func testCitiFormatRejectsNegativeContextAmbiguityAndUnsafeMerchants() {
        let text = ChaseSyntheticFixtures.observedCiti
        XCTAssertEqual(ChaseNotificationParser.parse(text, title: "Security alert"), .ignored(.security))
        XCTAssertEqual(ChaseNotificationParser.parse(text, subtitle: "Transaction declined"), .ignored(.declined))
        XCTAssertEqual(ChaseNotificationParser.parse(text, title: "Refund"), .ignored(.refund))
        let bad = [
            text.replacingOccurrences(of: "$23.45", with: "$23.456"),
            text.replacingOccurrences(of: "$23.45", with: "$0.00"),
            text.replacingOccurrences(of: "$23.45", with: "CAD $23.45"),
            text.replacingOccurrences(of: "SYNTHETIC PUB VANCOUVER CA", with: "SYNTHETIC…"),
            text.replacingOccurrences(of: "SYNTHETIC PUB VANCOUVER CA", with: "https://example.invalid"),
            text.replacingOccurrences(of: "0000", with: "00000000"),
            text + " Another $10.00.",
            text.replacingOccurrences(of: "View details now.", with: "Was this you?")
        ]
        for body in bad {
            if case .purchase = ChaseNotificationParser.parse(body) { XCTFail("Unsafe Citi-format input accepted") }
        }
    }

    func testCitiCaptureStoresNoCardDigitsOrNotificationFooter() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let text = ChaseSyntheticFixtures.observedCiti.replacingOccurrences(of: "0000", with: "4321")
        XCTAssertEqual(try store.process(text, source: .shortcut), .queued)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        for fragment in ["4321", "View details", "on card", text] { XCTAssertFalse(saved.contains(fragment)) }
        XCTAssertEqual(try store.snapshot().entries.first?.merchant, "SYNTHETIC PUB VANCOUVER CA")
        XCTAssertEqual(try store.snapshot().entries.first?.amountMinor, 2345)
    }

    func testExistingIntentBodyBindingAndOptionalContext() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        var intent = ProcessChaseNotificationIntent()
        intent.notificationText = ChaseSyntheticFixtures.observedWells
        XCTAssertEqual(try intent.resultMessage(using: store), ChasePOCStore.Outcome.queued.message)
        XCTAssertEqual(try store.snapshot().entries.first?.amountMinor, 2345)
        intent.notificationTitle = "Declined purchase"
        XCTAssertEqual(try intent.resultMessage(using: store), ChasePOCStore.Outcome.ignored(.declined).message)
        XCTAssertEqual(try store.snapshot().entries.count, 1)
        XCTAssertEqual(try store.snapshot().recentShortcutRuns?.count, 2)
    }

    func testMissingBodyRecordsReviewInsteadOfRequestingInput() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let intent = ProcessChaseNotificationIntent()
        XCTAssertNil(intent.notificationText)
        XCTAssertEqual(try intent.resultMessage(using: store), ChasePOCStore.Outcome.needsReview(.invalidInput).message)
        XCTAssertEqual(try store.snapshot().lastShortcutRun?.outcome, .needsReview(.invalidInput))
        XCTAssertTrue(try store.snapshot().entries.isEmpty)
    }

    func testObservedProfileDiscardsCardSuffixAndRawNotification() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let fake = ChaseSyntheticFixtures.observedWells.replacingOccurrences(of: "…0000", with: "...4321")
        _ = try store.process(fake, source: .shortcut, receivedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("4321"))
        XCTAssertFalse(saved.contains("with card"))
        XCTAssertFalse(saved.contains("limit you set"))
        XCTAssertFalse(saved.contains(fake))
        XCTAssertEqual(try store.snapshot().entries.first?.merchant, "SYNTH* PENDING.RIDE.COM")
    }

    func testRecentRunHistoryPreservesEarlierOutcomeAndIsBounded() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        _ = try store.process(ChaseSyntheticFixtures.observedChase, source: .shortcut, receivedAt: now)
        _ = try store.process("Your latest insights are available.", source: .shortcut, receivedAt: now.addingTimeInterval(1))
        var history = try XCTUnwrap(store.snapshot().recentShortcutRuns)
        XCTAssertEqual(history.map(\.outcome), [.queued, .ignored(.nonPurchase)])
        for index in 2..<25 {
            _ = try store.process("A synthetic unsupported message", source: .shortcut, receivedAt: now.addingTimeInterval(Double(index)))
        }
        history = try XCTUnwrap(ChasePOCStore(directory: store.directory).snapshot().recentShortcutRuns)
        XCTAssertEqual(history.count, 20)
        XCTAssertEqual(history.first?.receivedAt, now.addingTimeInterval(5))
        XCTAssertEqual(history.last?.receivedAt, now.addingTimeInterval(24))
        XCTAssertEqual(try store.snapshot().entries.count, 1)
    }

    func testLegacyLastRunSeedsHistoryWithoutLosingData() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        _ = try store.process(ChaseSyntheticFixtures.purchase, source: .shortcut)
        let before = try store.snapshot()
        let url = store.directory.appendingPathComponent("pending-tests.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json.removeValue(forKey: "recentShortcutRuns")
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        _ = try store.process("Your latest insights are available.", source: .shortcut)
        let state = try store.snapshot()
        XCTAssertTrue(state.captureEnabled)
        XCTAssertEqual(state.entries, before.entries)
        XCTAssertEqual(state.recentShortcutRuns?.first, before.lastShortcutRun)
        XCTAssertEqual(state.recentShortcutRuns?.count, 2)
        try store.reset()
        XCTAssertNil(try store.snapshot().recentShortcutRuns)
    }

    func testCaptureOffByDefaultAndIntentUsesLocalGate() throws {
        let store = try makeStore()
        XCTAssertFalse(try store.snapshot().captureEnabled)
        var intent = ProcessChaseNotificationIntent()
        intent.notificationText = ChaseSyntheticFixtures.purchase
        XCTAssertEqual(try intent.resultMessage(using: store), ChasePOCStore.Outcome.captureDisabled.message)
        XCTAssertTrue(try store.snapshot().entries.isEmpty)
        XCTAssertEqual(ProcessChaseNotificationIntent.authenticationPolicy, .alwaysAllowed)
        try store.setCaptureEnabled(true)
        XCTAssertEqual(try intent.resultMessage(using: store), ChasePOCStore.Outcome.queued.message)
        XCTAssertEqual(try store.snapshot().entries.first?.source, .shortcut)
    }

    func testBackgroundModeDoesNotRequireUnlockOrForeground() {
        XCTAssertEqual(ProcessChaseNotificationIntent.authenticationPolicy, .alwaysAllowed)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(ProcessChaseNotificationIntent.supportedModes, .background)
        }
        XCTAssertFalse(ProcessChaseNotificationIntent.openAppWhenRun)
    }

    func testEncryptedStorageProtectionOnDevice() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Simulator omits file-protection attributes; verify on a physical iPhone.")
        #else
        let store = try makeStore()
        _ = try store.process(ChaseSyntheticFixtures.purchase, source: .synthetic)
        for name in ["", "inbox.lock", "pending-tests.json"] {
            let path = name.isEmpty ? store.directory.path : store.directory.appendingPathComponent(name).path
            let protection = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey]
            let rawProtection = (protection as? FileProtectionType)?.rawValue ?? (protection as? String)
            XCTAssertEqual(rawProtection, FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
        }
        #endif
    }

    func testExistingInboxMigratesProtectionWithoutLosingEntriesOrOptIn() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        _ = try store.process(ChaseSyntheticFixtures.purchase, source: .shortcut)
        let previous = try store.snapshot()
        // Simulate the previous build, including a JSON document without lastShortcutRun.
        let file = store.directory.appendingPathComponent("pending-tests.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json.removeValue(forKey: "lastShortcutRun")
        try JSONSerialization.data(withJSONObject: json).write(to: file, options: .completeFileProtection)
        for path in [store.directory.path, store.directory.appendingPathComponent("inbox.lock").path] {
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: path)
        }
        let migrated = try ChasePOCStore(directory: store.directory).snapshot()
        XCTAssertTrue(migrated.captureEnabled)
        XCTAssertEqual(migrated.entries, previous.entries)
        XCTAssertNil(migrated.lastShortcutRun)
        // Simulator can verify preservation/decoding, but only hardware reports protection classes.
        #if !targetEnvironment(simulator)
        for path in [store.directory.path, file.path, store.directory.appendingPathComponent("inbox.lock").path] {
            let protection = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey]
            let rawProtection = (protection as? FileProtectionType)?.rawValue ?? (protection as? String)
            XCTAssertEqual(rawProtection, FileProtectionType.completeUntilFirstUserAuthentication.rawValue,
                           "Unexpected migrated file protection value: \(String(describing: protection))")
        }
        #endif
    }

    func testLastShortcutRunPersistsOnlySanitizedOutcomeAndTime() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        _ = try store.process("Chase: Your security code is 000000.", source: .shortcut, receivedAt: now)
        let state = try ChasePOCStore(directory: store.directory).snapshot()
        XCTAssertEqual(state.lastShortcutRun, .init(receivedAt: now, outcome: .ignored(.security)))
        XCTAssertTrue(state.entries.isEmpty)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("000000"))
        XCTAssertFalse(saved.contains("Your security code"))
        _ = try store.process(ChaseSyntheticFixtures.purchase, source: .synthetic)
        XCTAssertEqual(try store.snapshot().lastShortcutRun, state.lastShortcutRun)
        try store.reset()
        XCTAssertNil(try store.snapshot().lastShortcutRun)
    }

    func testDedupPersistsAcrossInstancesAndKeepsSourcesSeparate() throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(try store.process(ChaseSyntheticFixtures.purchase, source: .synthetic, receivedAt: now), .queued)
        let second = ChasePOCStore(directory: store.directory)
        XCTAssertEqual(try second.process("  Chase: You made a $12.34 purchase at synthetic cafe with your card ending in 4321.  ", source: .synthetic, receivedAt: now.addingTimeInterval(100)), .possibleDuplicate)
        XCTAssertEqual(try second.process(ChaseSyntheticFixtures.purchase, source: .synthetic, receivedAt: now.addingTimeInterval(601)), .queued)
        try second.setCaptureEnabled(true)
        XCTAssertEqual(try second.process(ChaseSyntheticFixtures.purchase, source: .shortcut, receivedAt: now), .queued)
        XCTAssertEqual(try second.snapshot().entries.count, 3)
    }

    func testRejectedInputLeavesNoStoredTextOrEntry() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let sensitiveSynthetic = "Chase: Your security code is 000000, account 9999888877776666."
        XCTAssertEqual(try store.process(sensitiveSynthetic, source: .shortcut), .ignored(.security))
        XCTAssertTrue(try store.snapshot().entries.isEmpty)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("000000"))
        XCTAssertFalse(saved.contains("9999888877776666"))
        XCTAssertFalse(saved.contains(sensitiveSynthetic))
    }

    func testAcceptedEntryNeverPersistsRawBodyOrCardSuffix() throws {
        let store = try makeStore()
        _ = try store.process(ChaseSyntheticFixtures.purchase, source: .synthetic)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("pending-tests.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("You made"))
        XCTAssertFalse(saved.contains("ending in"))
        XCTAssertFalse(saved.contains("notificationText"))
        XCTAssertEqual(try store.snapshot().entries.first?.merchant, "SYNTHETIC CAFE")
        XCTAssertTrue(try store.directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    func testCorruptStoreFailsClosedAndExplicitResetDisablesCapture() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        try Data("not JSON".utf8).write(to: store.directory.appendingPathComponent("pending-tests.json"))
        XCTAssertThrowsError(try store.process(ChaseSyntheticFixtures.purchase, source: .shortcut))
        XCTAssertThrowsError(try store.snapshot())
        try store.reset()
        XCTAssertFalse(try store.snapshot().captureEnabled)
        XCTAssertTrue(try store.snapshot().entries.isEmpty)
    }

    func testConcurrentRunsDoNotCreateDuplicateEntries() throws {
        let store = try makeStore()
        try store.setCaptureEnabled(true)
        let results = ConcurrentResults()
        DispatchQueue.concurrentPerform(iterations: 24) { _ in
            do {
                let second = ChasePOCStore(directory: store.directory)
                results.record(try second.process(ChaseSyntheticFixtures.purchase, source: .shortcut))
            } catch { results.recordFailure() }
        }
        XCTAssertEqual(results.failures, 0)
        XCTAssertEqual(results.outcomes.filter { $0 == .queued }.count, 1)
        XCTAssertEqual(results.outcomes.filter { $0 == .possibleDuplicate }.count, 23)
        XCTAssertEqual(try store.snapshot().entries.count, 1)
    }

    func testRetentionBoundAndReset() throws {
        let store = try makeStore()
        let now = Date()
        for index in 0..<205 {
            _ = try store.process(ChaseSyntheticFixtures.purchase, source: .synthetic, receivedAt: now.addingTimeInterval(Double(index) * 601))
        }
        XCTAssertEqual(try store.snapshot().entries.count, 200)
        try store.clear(source: .synthetic)
        XCTAssertTrue(try store.snapshot().entries.isEmpty)
    }
}

private final class ConcurrentResults: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var outcomes: [ChasePOCStore.Outcome] = []
    private(set) var failures = 0
    func record(_ outcome: ChasePOCStore.Outcome) { lock.lock(); defer { lock.unlock() }; outcomes.append(outcome) }
    func recordFailure() { lock.lock(); defer { lock.unlock() }; failures += 1 }
}
