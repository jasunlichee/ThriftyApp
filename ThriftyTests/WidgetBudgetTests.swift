import XCTest
import SwiftUI
import UIKit
@testable import Thrifty

final class WidgetBudgetTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ text: String, calendar: Calendar? = nil) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar ?? self.calendar
        formatter.timeZone = formatter.calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }
    private func record(_ amount: Int64, _ date: String, pending: Bool = false, id: UUID = UUID()) -> WidgetSpendRecord {
        .init(id: id, date: self.date(date), amountMinor: amount, category: "Dining", pendingCapture: pending)
    }
    private func snapshot(_ records: [WidgetSpendRecord] = [], budget: Int64 = 100000) -> WidgetBudgetSnapshot {
        .init(ownerID: "synthetic-widget-account", budgetMinor: budget, updatedAt: date("2026-06-16 12:00"), records: records,
              categories: ["Dining": .init(icon: "fork.knife", colorHex: "#FEF6E4")], recentPurchases: [])
    }
    private func store() throws -> (WidgetBudgetStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return (WidgetBudgetStore(directory: directory), directory)
    }

    func testFirstDayDividesByActualMonthLength() {
        let value = snapshot().budget(at: date("2026-06-01 09:00"), calendar: calendar)
        XCTAssertEqual(value.daysRemaining, 30)
        XCTAssertEqual(value.dailyAllowanceMinor, 3333)
        XCTAssertEqual(value.availableTodayMinor, 3333)
        XCTAssertEqual(value.remainingMinor, 100000)
    }

    func testOverspendingEarlierInMonthReducesFutureDailyAllowance() {
        let value = snapshot([record(62500, "2026-06-10 09:00")]).budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(value.daysRemaining, 15)
        XCTAssertEqual(value.dailyAllowanceMinor, 2500)
        XCTAssertEqual(value.availableTodayMinor, 2500)
    }

    func testTodaySpendingDoesNotReduceItsOwnBaselineTwice() {
        let value = snapshot([record(62500, "2026-06-10 09:00"), record(1000, "2026-06-16 09:00")])
            .budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(value.dailyAllowanceMinor, 2500)
        XCTAssertEqual(value.spentTodayMinor, 1000)
        XCTAssertEqual(value.availableTodayMinor, 1500)
        XCTAssertEqual(value.remainingMinor, 36500)
    }

    func testTodayCanBeOverAllowanceWithoutBeingOverMonthlyBudget() {
        let value = snapshot([record(62500, "2026-06-10 09:00"), record(3000, "2026-06-16 09:00")])
            .budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(value.availableTodayMinor, -500)
        XCTAssertEqual(value.remainingMinor, 34500)
    }

    func testMidnightRebalancesAndMonthBoundaryResetsWithoutOpeningApp() {
        let saved = snapshot([record(62500, "2026-06-10 09:00"), record(1000, "2026-06-16 09:00")])
        let tomorrow = saved.budget(at: date("2026-06-17 00:00"), calendar: calendar)
        XCTAssertEqual(tomorrow.dailyAllowanceMinor, 36500 / 14)
        XCTAssertEqual(tomorrow.spentTodayMinor, 0)
        let nextMonth = saved.budget(at: date("2026-07-01 00:00"), calendar: calendar)
        XCTAssertEqual(nextMonth.remainingMinor, 100000)
        XCTAssertEqual(nextMonth.dailyAllowanceMinor, 100000 / 31)
        XCTAssertTrue(nextMonth.segments.isEmpty)
        XCTAssertTrue(nextMonth.recentPurchases.isEmpty)
    }

    func testZeroBudgetOverBudgetRefundsAndFutureDates() {
        let now = date("2026-06-16 12:00")
        let over = snapshot([record(110000, "2026-06-10 09:00"), record(2000, "2026-06-16 09:00")]).budget(at: now, calendar: calendar)
        XCTAssertEqual(over.dailyAllowanceMinor, 0)
        XCTAssertEqual(over.availableTodayMinor, -2000)
        XCTAssertEqual(over.remainingMinor, -12000)
        XCTAssertEqual(snapshot(budget: 0).budget(at: now, calendar: calendar).dailyAllowanceMinor, 0)
        let refunds = snapshot([record(62500, "2026-06-10 09:00"), record(-7500, "2026-06-12 09:00")]).budget(at: now, calendar: calendar)
        XCTAssertEqual(refunds.dailyAllowanceMinor, 3000)
        let future = snapshot([record(10000, "2026-06-17 09:00")]).budget(at: now, calendar: calendar)
        XCTAssertEqual(future.spentMinor, 0)
    }

    func testCalendarDaysAcrossDSTAndLeapYear() {
        var local = calendar
        local.timeZone = TimeZone(identifier: "America/Vancouver")!
        let spring = snapshot().budget(at: date("2026-03-08 12:00", calendar: local), calendar: local)
        XCTAssertEqual(spring.daysRemaining, 24)
        let autumn = snapshot().budget(at: date("2026-11-01 12:00", calendar: local), calendar: local)
        XCTAssertEqual(autumn.daysRemaining, 30)
        let leap = snapshot().budget(at: date("2028-02-15 12:00"), calendar: calendar)
        XCTAssertEqual(leap.daysRemaining, 15)
    }

    func testTimelineIncludesNextLocalMidnightAndNewMonth() {
        let now = date("2026-06-30 23:59")
        let dates = WidgetBudgetTimeline.dates(from: now, calendar: calendar)
        XCTAssertEqual(dates.count, 8)
        XCTAssertEqual(dates[0], now)
        XCTAssertEqual(dates[1], date("2026-07-01 00:00"))
        XCTAssertEqual(dates, dates.sorted())
    }

    func testMoneyConversionRejectsNonfiniteAndOversizedValues() {
        XCTAssertEqual(WidgetMoney.wholeDollarText(50476), WidgetMoney.text(50500))
        XCTAssertEqual(WidgetMoney.wholeDollarText(50449), WidgetMoney.text(50400))
        XCTAssertEqual(WidgetMoney.wholeDollarText(50450), WidgetMoney.text(50500))
        XCTAssertEqual(WidgetMoney.wholeDollarText(-50450), WidgetMoney.text(-50500))
        XCTAssertEqual(WidgetMoney.wholeDollarText(-49), WidgetMoney.text(0))
        XCTAssertEqual(WidgetMoney.minorUnits(12.34), 1234)
        XCTAssertEqual(WidgetMoney.minorUnits(-12.34), -1234)
        XCTAssertNil(WidgetMoney.minorUnits(.nan))
        XCTAssertNil(WidgetMoney.minorUnits(.infinity))
        XCTAssertNil(WidgetMoney.minorUnits(1_000_000_000))
        XCTAssertFalse(snapshot([record(Int64.min, "2026-06-10 09:00")]).isValid)
    }

    func testDuplicateIDsOnlyAffectSpendingOnce() {
        let item = record(2500, "2026-06-16 09:00")
        let value = snapshot([item, item]).budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(value.spentMinor, 2500)
        XCTAssertEqual(value.spentTodayMinor, 2500)
    }

    func testPublisherUsesSyncedAccountBudgetAndExcludesBills() {
        let now = date("2026-06-16 12:00")
        let purchase = Purchase(name: "Synthetic lunch", date: now, cost: 10, category: "Dining")
        let bill = Purchase(name: "Synthetic card bill", date: now, cost: 500, category: "Monthly")
        let month = Month(budget: 1500, purchases: [purchase, bill], startDate: date("2026-06-01 00:00"), endDate: date("2026-06-30 00:00"))
        var user = ThriftyUser(id: "synthetic-widget-account", email: "", billingCycle: now, months: [month], budget: 1000)
        user.moneyboardBillIDs = [bill.id.uuidString]
        var appearance = CategoryAppearance(icon: "cup.and.saucer", theme: .pblue)
        appearance.colorHex = "#123456"
        user.categoryAppearances = ["Dining": appearance]
        let saved = WidgetBudgetPublisher.snapshot(for: user, at: now, calendar: calendar)
        XCTAssertEqual(saved.budgetMinor, 100000)
        XCTAssertEqual(saved.budget(at: now, calendar: calendar).spentMinor, 1000)
        XCTAssertEqual(saved.recentPurchases.map(\.id), [purchase.id])
        XCTAssertEqual(saved.categories["Dining"]?.colorHex, "#123456")
        XCTAssertEqual(saved.categories["Dining"]?.icon, "cup.and.saucer")
    }

    func testPendingCaptureAndLedgerUUIDAreNotCountedTwice() {
        let now = date("2026-06-16 12:00")
        let id = UUID()
        let item = Purchase(id: id, name: "Synthetic lunch", date: now, cost: 25, category: "Dining")
        let month = Month(budget: 1000, purchases: [item], startDate: date("2026-06-01 00:00"), endDate: date("2026-06-30 00:00"))
        let user = ThriftyUser(id: "synthetic-widget-account", email: "", billingCycle: now, months: [month], budget: 1000)
        let pending = BankCaptureStore.Entry(id: id, ownerID: user.id, merchant: "Synthetic lunch", amountMinor: 2500, receivedAt: now, category: "Dining")
        let saved = WidgetBudgetPublisher.snapshot(for: user, pending: [pending], at: now, calendar: calendar)
        XCTAssertEqual(saved.records.count, 1)
        XCTAssertFalse(saved.records[0].pendingCapture)
        XCTAssertEqual(saved.budget(at: now, calendar: calendar).spentMinor, 2500)
    }

    func testStorePreservesRacingCaptureButNeverResurrectsDeletedLedgerRows() throws {
        let (store, _) = try store()
        let original = snapshot()
        try store.replace(original, calendar: calendar)
        let item = record(2500, "2026-06-16 11:00", pending: true)
        let recent = WidgetRecentPurchase(id: item.id, name: "Synthetic cafe", date: item.date, amountMinor: item.amountMinor, category: item.category)
        XCTAssertTrue(try store.appendCapture(ownerID: original.ownerID, record: item, recent: recent))
        XCTAssertFalse(try store.appendCapture(ownerID: original.ownerID, record: item, recent: recent))
        try store.replace(original, calendar: calendar) // Foreground save took its snapshot before capture.
        XCTAssertEqual(try store.read()?.records.map(\.id), [item.id])
        var imported = original
        var ledger = item; ledger.pendingCapture = false
        imported.records = [ledger]; imported.recentPurchases = [recent]
        try store.replace(imported, calendar: calendar)
        try store.replace(original, calendar: calendar) // User subsequently deletes the ledger purchase.
        XCTAssertTrue(try XCTUnwrap(store.read()).records.isEmpty)
    }

    func testSignOutClearsWidgetDataAndRejectsLateCaptures() throws {
        let (store, directory) = try store()
        let saved = snapshot([record(2500, "2026-06-16 09:00")])
        try store.replace(saved)
        let file = directory.appendingPathComponent("snapshot.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        // Simulator files live on the Mac filesystem, which has no iOS data-protection class.
        #if !targetEnvironment(simulator)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.path)[.protectionKey] as? FileProtectionType,
                       .completeUntilFirstUserAuthentication)
        #endif
        try store.clear()
        XCTAssertNil(try store.read())
        let item = record(1000, "2026-06-16 10:00", pending: true)
        let recent = WidgetRecentPurchase(id: item.id, name: "Synthetic", date: item.date, amountMinor: 1000, category: "Dining")
        XCTAssertFalse(try store.appendCapture(ownerID: saved.ownerID, record: item, recent: recent))
        XCTAssertNil(try store.read())
    }

    func testSwitchingAccountDoesNotMergePreviousAccountsCaptures() throws {
        let (store, _) = try store()
        let previous = snapshot([record(2500, "2026-06-16 09:00", pending: true)])
        try store.replace(previous)
        var next = snapshot(); next.ownerID = "different-synthetic-account"
        try store.replace(next)
        XCTAssertEqual(try store.read()?.ownerID, next.ownerID)
        XCTAssertTrue(try XCTUnwrap(store.read()).records.isEmpty)
    }

    func testValidSaveRecoversCorruptCacheAndInvalidSaveKeepsPreviousSnapshot() throws {
        let (store, directory) = try store()
        let saved = snapshot()
        try store.replace(saved)
        try Data("bad cache".utf8).write(to: directory.appendingPathComponent("snapshot.json"))
        XCTAssertThrowsError(try store.read())
        try store.replace(saved)
        XCTAssertEqual(try store.read(), saved)
        var bad = saved; bad.budgetMinor = Int64.max
        XCTAssertThrowsError(try store.replace(bad))
        XCTAssertEqual(try store.read(), saved)
    }

    @MainActor
    func testWidgetDeepLinksOnlyOpenKnownDestinations() {
        let navigation = WidgetPurchaseNavigation()
        XCTAssertTrue(navigation.open(URL(string: "thrifty://summary")!))
        XCTAssertEqual(navigation.destination, .summary)
        let id = UUID()
        XCTAssertTrue(navigation.open(URL(string: "thrifty://purchase?id=\(id)")!))
        XCTAssertEqual(navigation.destination, .summary)
        XCTAssertFalse(navigation.open(URL(string: "https://example.com/summary")!))
        XCTAssertFalse(navigation.open(URL(string: "thrifty://purchase?id=invalid")!))
        XCTAssertEqual(navigation.destination, .summary)
    }

    func testAmountModesUseMonthlyTotalsAndDescribeOverspending() {
        let value = snapshot([record(2345, "2026-06-15 10:00")]).budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(WidgetBudgetAmount.left.minorUnits(in: value), 97655)
        XCTAssertEqual(WidgetBudgetAmount.spent.minorUnits(in: value), 2345)
        XCTAssertEqual(WidgetBudgetAmount.left.label, "left")
        XCTAssertEqual(WidgetBudgetAmount.spent.label, "spent")
        XCTAssertTrue(WidgetBudgetAmount.spent.accessibilityLabel(in: value).hasSuffix("spent this month"))
        let over = snapshot([record(105000, "2026-06-15 10:00")]).budget(at: date("2026-06-16 12:00"), calendar: calendar)
        XCTAssertEqual(WidgetBudgetAmount.left.minorUnits(in: over), -5000)
        XCTAssertEqual(WidgetBudgetAmount.spent.minorUnits(in: over), 105000)
        XCTAssertTrue(WidgetBudgetAmount.left.accessibilityLabel(in: over).hasSuffix("over this month's budget"))
    }

    @MainActor
    func testRenderAllWidgetLayoutsAndSignedOutStates() throws {
        if #available(iOS 17.0, *) {
            let now = date("2026-06-15 12:00")
            let value = WidgetBudgetSnapshot.example(at: now).budget(at: now, calendar: calendar)
            let layouts: [(WidgetBudgetLayout, String, CGSize)] = [
                (.small, "small", .init(width: 170, height: 170)),
                (.medium, "medium", .init(width: 360, height: 170)),
                (.large, "large", .init(width: 360, height: 376)),
                (.circular, "circular", .init(width: 76, height: 76)),
                (.inline, "inline", .init(width: 250, height: 26))
            ]
            for (layout, name, size) in layouts {
              for amount in WidgetBudgetAmount.allCases {
                for dark in [false, true] {
                    let view = WidgetBudgetView(budget: value, layout: layout, amount: amount)
                        .padding(layout == .small ? 12 : (layout == .medium || layout == .large ? 14 : 0))
                        .frame(width: size.width, height: size.height)
                        .environment(\.colorScheme, dark ? .dark : .light)
                        .background(dark ? Color(white: 0.14) : .white)
                    let renderer = ImageRenderer(content: view); renderer.scale = 2
                    let image = try XCTUnwrap(renderer.uiImage)
                    XCTAssertEqual(image.size, size)
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "Widget-\(name)-\(dark ? "dark" : "light")-\(amount.rawValue)"
                    attachment.lifetime = .keepAlways; add(attachment)
                }
                let view = WidgetBudgetView(budget: nil, layout: layout, amount: amount)
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, .light)
                    .background(.white)
                let renderer = ImageRenderer(content: view); renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                let attachment = XCTAttachment(image: image)
                attachment.name = "Widget-\(name)-signed-out-\(amount.rawValue)"; attachment.lifetime = .keepAlways; add(attachment)
              }
            }
        }
    }
}
