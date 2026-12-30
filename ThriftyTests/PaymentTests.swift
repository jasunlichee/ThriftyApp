import XCTest
import SwiftUI
import UIKit
@testable import Thrifty

final class PaymentTests: XCTestCase {
    func testBudgetInputAcceptsCommonFormatsAndRejectsMalformedValues() {
        for text in ["1500", "1,500", "$1,500.00", "1.5k", "1.5K", "  $ 1500  "] {
            XCTAssertEqual(MonthlyBudgetInput.amount(text), 1500, text)
        }
        XCTAssertEqual(MonthlyBudgetInput.amount("0"), 0)
        XCTAssertEqual(MonthlyBudgetInput.amount("2,500.75"), 2500.75)
        for text in ["", "1,5", "1,50.00", "-100", "NaN", "1e3", "12.345", "1.5kk", "1000000k", "$", "1,000,00"] {
            XCTAssertNil(MonthlyBudgetInput.amount(text), text)
        }
        XCTAssertNil(Purchase.validAmount("1.5k")) // Purchase validation remains strict.
    }

    func testSyncedBudgetRepairsCurrentMonthAndPreservesHistory() {
        let now = date("2026-12-30")
        let current = Month(budget: 1500, purchases: [], startDate: date("2026-12-01"), endDate: date("2026-12-31"))
        let history = Month(budget: 800, purchases: [], startDate: date("2026-11-01"), endDate: date("2026-11-30"))
        var user = ThriftyUser(id: "synthetic-budget", email: "", billingCycle: now, months: [current, history], budget: 1000)
        XCTAssertEqual(user.monthlyBudget(for: current, at: now, calendar: calendar), 1000)
        XCTAssertEqual(user.monthlyBudget(for: history, at: now, calendar: calendar), 800)
        XCTAssertTrue(user.ensureCurrentMonth(at: now, calendar: calendar))
        XCTAssertEqual(user.months[0].budget, 1000)
        XCTAssertEqual(user.months[0].id, current.id)
        XCTAssertEqual(user.months[1].budget, 800)
        XCTAssertFalse(user.ensureCurrentMonth(at: now, calendar: calendar))
        XCTAssertTrue(user.setMonthlyBudget(1500, at: now, calendar: calendar))
        XCTAssertEqual(user.months[0].budget, 1500)
        XCTAssertTrue(user.setMonthlyBudget(1000, at: now, calendar: calendar))
        XCTAssertEqual(user.budget, 1000)
        XCTAssertEqual(user.months[0].budget, 1000)
        XCTAssertEqual(user.months[1].budget, 800)
        XCTAssertFalse(user.setMonthlyBudget(.infinity, at: now, calendar: calendar))
        XCTAssertEqual(user.budget, 1000)
    }

    func testExactCategoryColorRoundTripsAndUsesReadableText() throws {
        let custom = CategoryAppearance(icon: "tag", theme: .porange, isCustom: true, colorHex: "#102aef")
        let restored = try JSONDecoder().decode(CategoryAppearance.self, from: JSONEncoder().encode(custom))
        XCTAssertEqual(restored.hex, "#102AEF")
        XCTAssertEqual(restored.resolved(for: "Groceries").hex, "#102AEF")
        XCTAssertTrue(restored.prefersLightText)
        XCTAssertFalse(CategoryAppearance(icon: "tag", theme: .porange, colorHex: "#FFFFFF").prefersLightText)
        XCTAssertNil(CategoryAppearance.validHex("#fff"))
        XCTAssertNil(CategoryAppearance.validHex("red; background:url(x)"))
        XCTAssertEqual(CategoryAppearance(icon: "tag", theme: .pblue, colorHex: "bad").hex, Theme.pblue.hex)
        let legacy = try JSONDecoder().decode(CategoryAppearance.self, from: Data(#"{"icon":"cart","theme":"pgreen"}"#.utf8))
        XCTAssertNil(legacy.colorHex)
        XCTAssertEqual(legacy.hex, Theme.pgreen.hex)
    }

    func testPurchaseGroupingKeepsFilteredEntriesAndSortOrder() {
        let first = Purchase(name: "A", date: date("2026-11-30"), cost: 5, category: "Travel")
        let second = Purchase(name: "B", date: date("2026-11-29"), cost: 3, category: "Dining")
        let third = Purchase(name: "C", date: date("2026-11-30"), cost: 9, category: "Dining")
        let values = [first, second, third]
        let days = PurchaseSortOption.dateDescending.groups(values, calendar: calendar)
        XCTAssertEqual(days.map(\.id), ["2026-11-30", "2026-11-29"])
        XCTAssertEqual(days[0].purchases.count, 2)
        let categories = PurchaseSortOption.categoryAscending.groups(values)
        XCTAssertEqual(categories.map(\.title), ["Dining", "Travel"])
        XCTAssertEqual(categories[0].purchases.map(\.id), [third.id, second.id])
        XCTAssertNil(PurchaseSortOption.costDescending.groups(values).first?.title)
        XCTAssertEqual(PurchaseSortOption.costDescending.groups(values)[0].purchases.map(\.id), [third.id, first.id, second.id])
    }

    func testRingHitTestingFollowsAngleAndRejectsTheCenter() {
        let rows = [Purchase(name: "A", date: Date(), cost: 10, category: "Dining"),
                    Purchase(name: "B", date: Date(), cost: 10, category: "Travel")]
        let month = Month(budget: 100, purchases: rows, startDate: Date(), endDate: Date())
        let segments = SpendingRingSegment.make(month: month)
        let size = CGSize(width: 350, height: 350)
        XCTAssertEqual(SpendingRingSegment.category(at: CGPoint(x: 326, y: 175), size: size, segments: segments), "Dining")
        XCTAssertEqual(SpendingRingSegment.category(at: CGPoint(x: 24, y: 175), size: size, segments: segments), "Travel")
        XCTAssertNil(SpendingRingSegment.category(at: CGPoint(x: 175, y: 175), size: size, segments: segments))
        XCTAssertNil(SpendingRingSegment.category(at: CGPoint(x: 0, y: 0), size: size, segments: segments))
    }

    func testBudgetCardColorsAndExpandedSharedStyles() throws {
        var month = Month(budget: 10, purchases: [], startDate: date("2026-01-01"), endDate: date("2026-01-31"))
        XCTAssertEqual(UIColor(Month.backgroundColor(for: month)), UIColor(Theme.pgreen.mainColor))
        month.purchases = [Purchase(name: "Synthetic", date: date("2026-01-02"), cost: 11, category: "Dining")]
        XCTAssertEqual(UIColor(Month.backgroundColor(for: month)), UIColor(Theme.pred.mainColor))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(Theme.pred.mainColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        XCTAssertGreaterThan(red, green)
        XCTAssertEqual(alpha, 1)
        XCTAssertEqual(Theme.allCases.count, 24)
        XCTAssertEqual(CategoryAppearance.icons.count, 50)
        XCTAssertEqual(CategoryAppearance.defaultAppearance(for: "Health").icon, "cross.case")
        let placeholder = CategoryAppearance(icon: "tag", theme: .porange)
        XCTAssertEqual(placeholder.resolved(for: "Groceries").icon, "cart")
        let custom = CategoryAppearance(icon: "tag", theme: .porange, isCustom: true)
        XCTAssertEqual(custom.resolved(for: "Groceries"), custom)
        let value = CategoryAppearance(icon: "shield", theme: .magenta, isCustom: true)
        XCTAssertEqual(try JSONDecoder().decode(CategoryAppearance.self, from: JSONEncoder().encode(value)), value)
        XCTAssertEqual(try JSONDecoder().decode(Theme.self, from: Data(#""futureColor""#.utf8)), .porange)
    }

    func testPurchaseSortingByPriceDateAndCategory() {
        let first = Purchase(name: "A", date: date("2026-01-01"), cost: 5, category: "Health")
        let second = Purchase(name: "B", date: date("2026-01-03"), cost: 3, category: "Dining")
        let third = Purchase(name: "C", date: date("2026-01-02"), cost: 9, category: "Travel")
        let values = [first, second, third]
        XCTAssertEqual(values.sorted(by: PurchaseSortOption.costDescending.precedes).map(\.id), [third.id, first.id, second.id])
        XCTAssertEqual(values.sorted(by: PurchaseSortOption.dateAscending.precedes).map(\.id), [first.id, third.id, second.id])
        XCTAssertEqual(values.sorted(by: PurchaseSortOption.categoryAscending.precedes).map(\.category), ["Dining", "Health", "Travel"])
    }

    func testMoneyboardBudgetSync() throws {
        var user = ThriftyUser.sampleUser
        let rent = Purchase(name: "Rent", date: Date(), cost: 2000, category: "Monthly")
        let meal = Purchase(name: "Cafe", date: Date(), cost: 12.34, category: "Dining")
        user.moneyboardRulesJSON = #"[["CAFE","Dining"]]"#
        user.moneyboardBillIDs = [rent.id.uuidString]
        user.budget = 1000
        let decoded = try JSONDecoder().decode(ThriftyUser.self, from: JSONEncoder().encode(user))
        XCTAssertEqual(decoded.moneyboardMerchantDefaults, [["CAFE","Dining"]])
        XCTAssertEqual(decoded.budget, 1000)
        XCTAssertEqual(Month.spendingOutsideBills([rent, meal], billIDs: Set(decoded.moneyboardBillIDs ?? [])), 12.34, accuracy: 0.001)
        XCTAssertEqual(Month.spendingOutsideBills([rent, meal], billIDs: []), 2012.34, accuracy: 0.001)
    }

    func testStatementHistoryUsesTransactionMonthAndNetCreditsWithoutChangingTrackedData() {
        var user = ThriftyUser.sampleUser
        let purchase = Purchase(name: "Tracked", date: date("2026-01-05"), cost: 99, category: "Dining")
        user.months = [Month(budget: 100, purchases: [purchase], startDate: date("2026-01-01"), endDate: date("2026-01-31"))]
        user.moneyboardStatements = [MoneyboardStatement(bank: "Chase", card: "0000", close: "2026-02-10", rows: [
            .init(date: "2026-01-15", name: "SYNTHETIC CAFE", amount: 1500, cat: "Dining"),
            .init(date: "2026-01-16", name: "Synthetic refund", amount: -300, cat: nil),
            .init(date: "2026-02-01", name: "Synthetic next month", amount: 500, cat: "Dining")])]
        let history = user.statementMonths(now: date("2026-02-15"))
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(Month.moneySpent(for: history[0]), 12)
        let repeated = user.statementMonths(now: date("2026-02-15"))
        XCTAssertEqual(history[0].id, repeated[0].id)
        XCTAssertEqual(history[0].purchases.map(\.id), repeated[0].purchases.map(\.id))
        XCTAssertEqual(user.months[0].purchases[0].id, purchase.id)
        XCTAssertEqual(Month.moneySpent(for: user.months[0]), 99)
    }

    func testMoneyboardClassifierLeavesMarketplacesUnknownAndUsesTrainedMerchants() {
        XCTAssertNil(MoneyboardClassifier.category(for: "AMAZON MKTPLACE PMTS"))
        XCTAssertEqual(MoneyboardClassifier.category(for: "ALASKA AIRLINES 0000"), "Travel")
        XCTAssertEqual(MoneyboardClassifier.category(for: "99 RANCH 0000"), "Groceries")
        XCTAssertNil(MoneyboardClassifier.category(for: "SYNTHETIC UNKNOWN 123"))
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return value
    }
    private func date(_ value: String) -> Date { PaymentDates.isoDate(value, calendar: calendar)! }
    private func days(_ values: [Date]) -> [String] { values.map { PaymentDates.isoString($0, calendar: calendar) } }

    func testMonthlyDatesClampAndRestoreTheirAnchorDay() {
        let values = PaymentDates.occurrences(anchor: date("2027-01-31"), frequency: .monthly,
                                              onOrAfter: date("2027-01-31"), limit: 4, calendar: calendar)
        XCTAssertEqual(days(values), ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
        let leap = PaymentDates.occurrences(anchor: date("2028-01-31"), frequency: .monthly,
                                            onOrAfter: date("2028-02-01"), limit: 2, calendar: calendar)
        XCTAssertEqual(days(leap), ["2028-02-29", "2028-03-31"])
    }

    func testYearlyLeapDayAndWeeklyDatesDoNotDrift() {
        let annual = PaymentDates.occurrences(anchor: date("2028-02-29"), frequency: .yearly,
                                              onOrAfter: date("2029-01-01"), limit: 4, calendar: calendar)
        XCTAssertEqual(days(annual), ["2029-02-28", "2030-02-28", "2031-02-28", "2032-02-29"])
        let weekly = PaymentDates.occurrences(anchor: date("2027-03-07"), frequency: .weekly,
                                              onOrAfter: date("2027-03-08"), limit: 2, calendar: calendar)
        XCTAssertEqual(days(weekly), ["2027-03-14", "2027-03-21"])
        XCTAssertTrue(PaymentDates.occurrences(anchor: date("2026-01-01"), frequency: .once,
            onOrAfter: date("2027-01-01"), limit: 3, calendar: calendar).isEmpty)
    }

    func testRemindersAreOneCalendarDayBeforeAtTenIncludingDST() {
        let payment = ScheduledPayment(kind: .recurring, name: "Synthetic bill", dueDate: "2027-03-15", frequency: .once)
        let events = PaymentReminderPlan.events(for: [payment], enabled: true, now: date("2027-03-01"), calendar: calendar)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(days(events.map(\.fireDate)), ["2027-03-14"])
        XCTAssertEqual(calendar.component(.hour, from: events[0].fireDate), 10)
        XCTAssertTrue(PaymentReminderPlan.events(for: [payment], enabled: false, now: date("2027-03-01"), calendar: calendar).isEmpty)
        var paused = payment; paused.isActive = false
        XCTAssertTrue(PaymentReminderPlan.events(for: [paused], enabled: true, now: date("2027-03-01"), calendar: calendar).isEmpty)
    }

    func testReminderCapAndMissingDatesFailClosed() {
        let bills = (0..<4).map { ScheduledPayment(kind: .recurring, name: "Synthetic \($0)", dueDate: "2027-01-15") }
        let events = PaymentReminderPlan.events(for: bills, enabled: true, now: date("2027-01-01"), calendar: calendar, limit: 7)
        XCTAssertEqual(events.count, 7)
        XCTAssertEqual(Set(events.map(\.id)).count, 7)
        XCTAssertEqual(events.map(\.fireDate), events.map(\.fireDate).sorted())
        let unknown = ScheduledPayment(kind: .card, name: "Unknown date")
        XCTAssertTrue(PaymentReminderPlan.events(for: [unknown], enabled: true, now: date("2027-01-01"), calendar: calendar).isEmpty)
        XCTAssertNil(PaymentDates.isoDate("2027-02-30", calendar: calendar))
    }

    func testLegacyBillingDateMigratesOnlyOnceAndNewAccountsStayEmpty() throws {
        var user = ThriftyUser(id: "test", email: "", billingCycle: date("2027-01-31"), budget: 100)
        XCTAssertEqual(user.payments?.count, 0)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(user)) as? [String: Any])
        object.removeValue(forKey: "payments")
        object.removeValue(forKey: "paymentRemindersEnabled")
        user = try JSONDecoder().decode(ThriftyUser.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(user.migrateLegacyPayments(calendar: calendar))
        XCTAssertEqual(user.payments?.first?.dueDate, "2027-01-31")
        XCTAssertNil(user.payments?.first?.bank)
        XCTAssertNil(user.payments?.first?.card)
        let id = user.payments?.first?.id
        XCTAssertFalse(user.migrateLegacyPayments(calendar: calendar))
        XCTAssertEqual(user.payments?.first?.id, id)
        XCTAssertNotEqual(user.paymentRemindersEnabled, true)
    }

    func testCardsHaveIndependentDatesAndCannotBeDuplicated() throws {
        var user = ThriftyUser.sampleUser
        let first = ScheduledPayment(kind: .card, name: "", bank: "Chase", card: "0000", dueDate: "2027-01-10")
        let second = ScheduledPayment(kind: .card, name: "", bank: "Wells Fargo", card: "1111", dueDate: "2027-01-20")
        XCTAssertTrue(user.savePayment(first)); XCTAssertTrue(user.savePayment(second))
        var duplicate = first; duplicate.id = UUID()
        XCTAssertFalse(user.savePayment(duplicate))
        let decoded = try JSONDecoder().decode(ThriftyUser.self, from: JSONEncoder().encode(user))
        XCTAssertEqual(decoded.payments?.map(\.dueDate), ["2027-01-10", "2027-01-20"])
        XCTAssertTrue(decoded.months.isEmpty)
    }

    func testMoneyboardMetadataMergesCardsWithoutGuessingDueDatesOrImportingSpending() throws {
        var user = ThriftyUser.sampleUser
        let input = Data(#"{"statements":[{"bank":"Chase","card":"0000","close":"2026-12-01","rows":[{"amount":9999}]},{"bank":"Chase","card":"0000","close":"2026-12-20","dueDate":"2027-01-15"},{"bank":"Citi Costco","card":"1111","close":"2026-12-21"},{"bank":"Wells Fargo Checking","card":"2222","close":"2026-12-22"}],"fixed":[["Synthetic rent",100000,31]]}"#.utf8)
        let report = try MoneyboardPaymentsImport.apply(input, to: &user, now: date("2026-12-29"), calendar: calendar)
        XCTAssertEqual(report.added, 3)
        XCTAssertEqual(report.missingDates, 1)
        XCTAssertEqual(user.payments?.first { $0.bank == "Chase" }?.dueDate, "2027-01-15")
        XCTAssertNil(user.payments?.first { $0.bank == "Citi Costco" }?.dueDate)
        XCTAssertTrue(user.months.isEmpty)
        let ids = user.payments?.map(\.id)
        let repeatImport = try MoneyboardPaymentsImport.apply(input, to: &user, now: date("2026-12-29"), calendar: calendar)
        XCTAssertEqual(repeatImport.added, 0)
        XCTAssertEqual(user.payments?.map(\.id), ids)
    }

    func testInvalidMoneyboardInputDoesNotPartiallyChangePayments() throws {
        var user = ThriftyUser.sampleUser
        user.payments = [ScheduledPayment(kind: .recurring, name: "Existing", dueDate: "2027-01-01")]
        let prior = user.payments
        let input = Data(#"{"statements":[{"bank":"Chase","card":"0000","close":"2026-12-20"}],"fixed":[["Bad",-1,15]]}"#.utf8)
        XCTAssertThrowsError(try MoneyboardPaymentsImport.apply(input, to: &user, calendar: calendar))
        XCTAssertEqual(user.payments, prior)
    }
}
