import XCTest
@testable import Thrifty

final class ThriftyTests: XCTestCase {
    func testAmountValidationRejectsMalformedInput() {
        for text in ["", "abc", "12abc", "1e3", "NaN", "inf", "-1", "0", "1.234", "1..2", "1,234", "1000000000"] {
            XCTAssertNil(Purchase.validAmount(text), text)
        }
        XCTAssertEqual(Purchase.validAmount(" 12.34 "), 12.34)
        XCTAssertEqual(Purchase.validAmount("1"), 1)
        XCTAssertEqual(Purchase.validAmount("0", allowZero: true), 0)
        XCTAssertNil(Purchase.validAmount("-1", allowZero: true))
    }

    func testPurchaseStatusFiltersPartitionPurchases() {
        let categories = ["Dining", "Pets", "Uncategorized", "", " "]
        let purchases = categories.map { Purchase(name: "SYNTHETIC PURCHASE", date: Date(), cost: 1, category: $0) }
        XCTAssertEqual(purchases.filter(PurchaseStatusFilter.categorized.includes).map(\.category), ["Dining", "Pets"])
        XCTAssertEqual(purchases.filter(PurchaseStatusFilter.uncategorized.includes).count, 3)
        XCTAssertEqual(purchases.filter(\.isUncategorized).count, 3)
    }

    func testLegacyDataDecodesWithoutNewFields() throws {
        var user = ThriftyUser(id: "test", email: "test@example.com", billingCycle: Date(), budget: 100)
        user.months = [Month(budget: 100, purchases: [Purchase(name: "Lunch", date: Date(), cost: 10, category: "Dining")], startDate: Date(), endDate: Date())]
        let data = try JSONEncoder().encode(user)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "customCategories")
        object.removeValue(forKey: "removedCategories")
        let decoded = try JSONDecoder().decode(ThriftyUser.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(decoded.categories.contains("Dining"))
        XCTAssertNil(decoded.months[0].purchases[0].tags)
    }

    func testCategoryDeletionPreservesPurchasesAndTags() throws {
        var user = ThriftyUser(id: "test", email: "", billingCycle: Date(), budget: 100)
        XCTAssertTrue(user.addCategory(" Pets "))
        XCTAssertFalse(user.addCategory("pets"))
        XCTAssertFalse(user.addCategory("All"))
        var purchase = Purchase(name: "Food", date: Date(), cost: 20, category: "Pets")
        purchase.tags = ["Dog"]
        user.months = [Month(budget: 100, purchases: [purchase], startDate: Date(), endDate: Date())]
        user.removeCategory("Pets")
        XCTAssertFalse(user.categories.contains("Pets"))
        XCTAssertEqual(user.months[0].purchases[0].category, "Uncategorized")
        XCTAssertEqual(user.months[0].purchases[0].tags, ["Dog"])
        user.removeCategory("Dining")
        let decoded = try JSONDecoder().decode(ThriftyUser.self, from: JSONEncoder().encode(user))
        XCTAssertFalse(decoded.categories.contains("Dining"))
    }

    func testChartsIncludeCustomCategoriesAndHandleZeroTotals() {
        let month = Month(budget: 100, purchases: [Purchase(name: "Food", date: Date(), cost: 20, category: "Pets")], startDate: Date(), endDate: Date())
        XCTAssertEqual(Month.degrees(for: month)["Pets"], 360)
        var zero = month
        zero.purchases[0].cost = 0
        XCTAssertEqual(Month.degrees(for: zero)["Pets"], 0)
        zero.purchases = []
        XCTAssertTrue(Month.degrees(for: zero).isEmpty)
    }

    func testCategoryRenameAndAppearancePreservePurchaseIdentityAndTags() throws {
        var user = ThriftyUser(id: "owner", email: "", billingCycle: Date(), budget: 100)
        user.ensureCurrentMonth()
        var purchase = Purchase(name: "SYNTHETIC SHOP", date: Date(), cost: 5, category: "Dining")
        purchase.tags = ["Trip"]
        user.months[0].purchases = [purchase]
        let style = CategoryAppearance(icon: "pawprint", theme: .pblue)
        XCTAssertTrue(user.updateCategory("Dining", name: "Pet care", appearance: style))
        let decoded = try JSONDecoder().decode(ThriftyUser.self, from: JSONEncoder().encode(user))
        XCTAssertFalse(decoded.categories.contains("Dining"))
        XCTAssertEqual(decoded.categoryAppearance(for: "Pet care"), style)
        XCTAssertEqual(decoded.months[0].purchases[0].id, purchase.id)
        XCTAssertEqual(decoded.months[0].purchases[0].tags, ["Trip"])
        XCTAssertEqual(decoded.months[0].purchases[0].icon, "pawprint")
        XCTAssertEqual(decoded.months[0].purchases[0].theme, .pblue)
        XCTAssertFalse(user.updateCategory("Pet care", name: "All", appearance: style))
        XCTAssertFalse(user.updateCategory("Pet care", name: "Travel", appearance: style))
        XCTAssertFalse(user.updateCategory("Uncategorized", name: "Other", appearance: style))
    }

    func testHiddenDefaultsRestoreWithCanonicalNamesAndCopiesStayIndependent() {
        var user = ThriftyUser.sampleUser
        user.removeCategory("Dining")
        XCTAssertTrue(user.addCategory("dining"))
        XCTAssertTrue(user.categories.contains("Dining"))
        XCTAssertFalse(user.addCategory("DINING"))
        XCTAssertFalse(user.addCategory("Pets\nHouse"))
        var copy = user
        XCTAssertTrue(copy.addCategory("Pets"))
        XCTAssertFalse(user.categories.contains("Pets"))
        XCTAssertFalse(ThriftyUser.sampleUser.categories.contains("Pets"))
    }

    func testMonthRolloverPreservesExistingMonthAndBudget() {
        var user = ThriftyUser(id: "owner", email: "", billingCycle: Date(), budget: 432.10)
        let date = Month.convertDate(for: "02/15/2026")
        XCTAssertTrue(user.ensureCurrentMonth(at: date))
        XCTAssertEqual(user.months[0].budget, 432.10)
        let id = user.months[0].id
        user.months.insert(Month(budget: 20, purchases: [], startDate: Month.convertDate(for: "01/01/2026"), endDate: date), at: 0)
        XCTAssertTrue(user.ensureCurrentMonth(at: date))
        XCTAssertEqual(user.months[0].id, id)
        XCTAssertEqual(user.months.count, 2)
        XCTAssertFalse(user.ensureCurrentMonth(at: date))
    }

    func testCategorizerUsesMerchantHistoryAndLeavesAmbiguityUncategorized() {
        var user = ThriftyUser.sampleUser
        user.ensureCurrentMonth()
        user.addCategory("Pet care")
        user.months[0].purchases = [Purchase(name: "SYNTHETIC SHOP", date: Date(), cost: 10, category: "Pet care")]
        var profile = BankCategorizer.profile(for: user)
        XCTAssertEqual(profile.category(for: "  synthetic   shop  "), "Pet care")
        XCTAssertEqual(profile.category(for: "UBR* PENDING.UBER.COM"), "Transport")
        XCTAssertEqual(profile.category(for: "AMAZON MKTPLACE PMTS"), "Uncategorized")
        XCTAssertEqual(profile.category(for: "TRADER JOES"), "Grocery")
        user.months[0].purchases.append(Purchase(name: "SYNTHETIC SHOP", date: Date(), cost: 15, category: "Leisure"))
        user.removeCategory("Transport")
        profile = BankCategorizer.profile(for: user)
        XCTAssertEqual(profile.category(for: "SYNTHETIC SHOP"), "Uncategorized")
        XCTAssertEqual(profile.category(for: "UBR* PENDING.UBER.COM"), "Uncategorized")
    }

    func testBankCaptureIsOptInAndStoresOnlySanitizedEntriesAndReceipts() throws {
        let store = temporaryBankStore()
        if case .disabled = try store.capture(ChaseSyntheticFixtures.observedWells) {} else { XCTFail("Must start disabled") }
        var user = ThriftyUser(id: "owner", email: "", billingCycle: Date(), budget: 100)
        user.ensureCurrentMonth()
        try store.configure(for: user, enabled: true)
        guard case .captured(let entry) = try store.capture(ChaseSyntheticFixtures.observedWells) else { return XCTFail("Expected capture") }
        XCTAssertEqual(entry.amountMinor, 2345)
        XCTAssertEqual(entry.category, "Uncategorized")
        if case .rejected(.declined) = try store.capture(ChaseSyntheticFixtures.purchase, title: "Purchase declined") {} else { XCTFail("Declined title must override body") }
        XCTAssertEqual(try store.snapshot().receipts.count, 2)
        let text = try String(contentsOf: store.directory.appendingPathComponent("purchases.json"), encoding: .utf8)
        for fragment in ["with card", "0000", "limit you set", "Purchase declined", "notificationTitle"] { XCTAssertFalse(text.contains(fragment)) }
        XCTAssertEqual(try store.directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        #if !targetEnvironment(simulator)
        for url in [store.directory, store.directory.appendingPathComponent("purchases.json"), store.directory.appendingPathComponent("capture.lock")] {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            XCTAssertEqual(attributes[.protectionKey] as? FileProtectionType, .completeUntilFirstUserAuthentication)
        }
        #endif
    }

    func testDisabledBankCaptureRecordsConfiguredCallsWithoutPurchaseText() throws {
        let store = temporaryBankStore()
        let user = ThriftyUser(id: "synthetic-owner", email: "", billingCycle: Date(), budget: 100)
        try store.configure(for: user, enabled: false)
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        if case .disabled = try store.capture(ChaseSyntheticFixtures.observedWells, at: at) {} else { XCTFail("Capture must remain disabled") }
        let state = try store.snapshot()
        XCTAssertFalse(state.enabled)
        XCTAssertTrue(state.entries.isEmpty)
        XCTAssertEqual(state.receipts.count, 1)
        XCTAssertEqual(state.receipts[0].ownerID, user.id)
        XCTAssertEqual(state.receipts[0].receivedAt, at)
        XCTAssertEqual(state.receipts[0].status, BankCaptureStore.Outcome.disabled.message)
        let saved = try String(contentsOf: store.directory.appendingPathComponent("purchases.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains(ChaseSyntheticFixtures.observedWells))
        XCTAssertFalse(saved.contains("23.45"))
        XCTAssertFalse(saved.contains("with card"))
        try store.removeAccountData(user.id)
        XCTAssertTrue(try store.snapshot().receipts.isEmpty)
    }

    func testProductionCaptureIntentAllowsBackgroundExecution() {
        XCTAssertFalse(CaptureBankPurchaseIntent.openAppWhenRun)
        XCTAssertEqual(CaptureBankPurchaseIntent.authenticationPolicy, .alwaysAllowed)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(CaptureBankPurchaseIntent.supportedModes, .background)
        }
    }

    func testBankCaptureDuplicatesRemainSuppressedAfterImportAndAccountsStaySeparate() throws {
        let store = temporaryBankStore()
        let first = ThriftyUser(id: "first", email: "", billingCycle: Date(), budget: 100)
        try store.configure(for: first, enabled: true)
        guard case .captured(let entry) = try store.capture(ChaseSyntheticFixtures.purchase) else { return XCTFail("Expected capture") }
        try store.acknowledge([entry.id], ownerID: "second")
        XCTAssertFalse(try store.snapshot().entries[0].imported)
        try store.acknowledge([entry.id], ownerID: "first")
        if case .duplicate = try store.capture(ChaseSyntheticFixtures.purchase) {} else { XCTFail("Must suppress repeat after ack") }
        let second = ThriftyUser(id: "second", email: "", billingCycle: Date(), budget: 100)
        try store.configure(for: second)
        XCTAssertFalse(try store.snapshot().enabled)
        try store.configure(for: second, enabled: true)
        guard case .captured(let other) = try store.capture(ChaseSyntheticFixtures.purchase) else { return XCTFail("Other account can capture") }
        XCTAssertEqual(other.ownerID, "second")
        try store.pauseCapture()
        XCTAssertFalse(try store.snapshot().enabled)
        XCTAssertEqual(try store.snapshot().entries.count, 2)
        try store.removeAccountData("second")
        XCTAssertEqual(try store.snapshot().entries.map(\.ownerID), ["first"])
        XCTAssertFalse(try store.snapshot().receipts.contains { $0.ownerID == "second" })
        XCTAssertNil(try store.snapshot().profile)
    }

    func testBankImportIsIdempotentAndUsesLiveCategoriesAndCorrectMonth() {
        let date = Month.convertDate(for: "02/15/2026")
        var user = ThriftyUser(id: "owner", email: "", billingCycle: date, budget: 100)
        let entry = BankCaptureStore.Entry(id: UUID(), ownerID: "owner", merchant: "UBR* PENDING.UBER.COM", amountMinor: 2345, receivedAt: date, category: "Transport")
        var other = entry; other.id = UUID(); other.ownerID = "other"
        user.removeCategory("Transport")
        XCTAssertEqual(user.importBankPurchases([entry, other]), 1)
        XCTAssertEqual(user.importBankPurchases([entry]), 0)
        XCTAssertEqual(user.months.flatMap(\.purchases).count, 1)
        let purchase = user.months[0].purchases[0]
        XCTAssertEqual(purchase.id, entry.id)
        XCTAssertEqual(purchase.cost, 23.45)
        XCTAssertEqual(purchase.category, "Uncategorized")
        XCTAssertTrue(Calendar.current.isDate(user.months[0].startDate, equalTo: date, toGranularity: .month))
    }

    func testConcurrentBankCapturesProduceOnePurchaseAndRecordEveryCall() throws {
        let store = temporaryBankStore()
        try store.configure(for: .sampleUser, enabled: true)
        DispatchQueue.concurrentPerform(iterations: 10) { _ in _ = try? store.capture(ChaseSyntheticFixtures.purchase) }
        let state = try store.snapshot()
        XCTAssertEqual(state.entries.count, 1)
        XCTAssertEqual(state.receipts.count, 10)
    }

    func testCorruptBankStoreIsNotOverwritten() throws {
        let store = temporaryBankStore()
        try store.configure(for: .sampleUser, enabled: true)
        let url = store.directory.appendingPathComponent("purchases.json")
        let bad = Data("synthetic corrupt fixture".utf8)
        try bad.write(to: url)
        XCTAssertThrowsError(try store.capture(ChaseSyntheticFixtures.purchase))
        XCTAssertEqual(try Data(contentsOf: url), bad)
    }

    @MainActor
    func testNestedEditsPublishWithoutCloudAccess() {
        let manager = FirebaseService(previewUser: .sampleUser)
        var updates = 0
        let observation = manager.$currentUser.sink { _ in updates += 1 }
        manager.currentUser.addCategory("Pets")
        manager.currentUser.months[0].purchases.append(Purchase(name: "SYNTHETIC CAFE", date: Date(), cost: 1, category: "Dining"))
        XCTAssertGreaterThanOrEqual(updates, 3)
        manager.saveData()
        XCTAssertTrue(manager.isLocalPreview)
        withExtendedLifetime(observation) {}
    }

    @MainActor
    func testNotificationToolsAreOnlyAvailableForSignedInTestAccount() {
        XCTAssertFalse(NotificationTestAccess.allows(authenticatedEmail: nil))
        XCTAssertFalse(NotificationTestAccess.allows(authenticatedEmail: "someone@example.com"))
        XCTAssertFalse(NotificationTestAccess.allows(authenticatedEmail: "policepickle727@gmail.com.example.org"))
        XCTAssertTrue(NotificationTestAccess.allows(authenticatedEmail: " POLICEPICKLE727@gmail.com "))
        var user = ThriftyUser.sampleUser
        user.email = "someone@example.com"
        let manager = FirebaseService(previewUser: user)
        XCTAssertFalse(manager.canAccessNotificationTestTools)
        manager.currentUser.email = NotificationTestAccess.email
        XCTAssertTrue(manager.canAccessNotificationTestTools)
        manager.loggedIn = false
        XCTAssertFalse(manager.canAccessNotificationTestTools)
    }

    private func temporaryBankStore() -> BankCaptureStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BankCaptureTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return BankCaptureStore(directory: url)
    }
}
