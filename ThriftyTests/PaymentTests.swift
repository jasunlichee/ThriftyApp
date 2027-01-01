import XCTest
import SwiftUI
import UIKit
@testable import Thrifty

final class PaymentTests: XCTestCase {

    @MainActor
    func testHistoryCacheSurvivesOrdinaryUserUpdatesButClearsOnAccountChange() {
        let user = ThriftyUser.sampleUser
        let manager = FirebaseService(previewUser: user)
        let input = HistoryProjectionInput(user: manager.currentUser, months: manager.currentUser.months)
        manager.historyProjection = HistoryProjection(input: input, statements: [], trackedBillIDs: [:])
        manager.currentUser.paymentRemindersEnabled = true
        XCTAssertEqual(manager.historyProjection?.input, input)
        manager.currentUser = ThriftyUser(id: "different-owner", email: "", billingCycle: Date(), budget: 100)
        XCTAssertNil(manager.historyProjection)
    }

    func testHistoryCacheInvalidatesForFinancialChangesAndMonthRollover() {
        var user = ThriftyUser.sampleUser
        let now = date("2027-01-01")
        let before = HistoryProjectionInput(user: user, months: user.months, now: now)
        XCTAssertEqual(before, HistoryProjectionInput(user: user, months: user.months, now: now))
        user.budget += 100
        XCTAssertNotEqual(before, HistoryProjectionInput(user: user, months: user.months, now: now))
        let updatedBudget = HistoryProjectionInput(user: user, months: user.months, now: now)
        user.payments = [ScheduledPayment(kind: .recurring, name: "Rent", amountMinor: 200000)]
        XCTAssertNotEqual(updatedBudget, HistoryProjectionInput(user: user, months: user.months, now: now))
        let updatedBills = HistoryProjectionInput(user: user, months: user.months, now: now)
        user.moneyboardStatements = [.init(bank: "Synthetic", card: "0000", close: "2026-12-31", rows: [
            .init(date: "2026-12-01", name: "Rent", amount: 200000, isMonthly: true)])]
        XCTAssertNotEqual(updatedBills, HistoryProjectionInput(user: user, months: user.months, now: now))
        XCTAssertNotEqual(before, HistoryProjectionInput(user: ThriftyUser.sampleUser, months: [], now: date("2027-02-01")))
    }

    private func monthlySnapshot(_ entries: [MoneyboardMonthliesSync.Entry]) throws -> String {
        String(decoding: try JSONEncoder().encode(MoneyboardMonthliesSync.Snapshot(version: 1, entries: entries)), as: UTF8.self)
    }

    private var syntheticMonthlies: [MoneyboardMonthliesSync.Entry] {
        [.init(id: "planned:rent", origin: .planned, name: "Rent", amountMinor: 200000, day: 1, category: "Housing"),
         .init(id: "planned:car", origin: .planned, name: "Tesla Car Payment", amountMinor: 98000, day: 15, category: "Transport", logo: "tesla"),
         .init(id: "detected:netflix", origin: .detected, name: "Netflix", amountMinor: 2000, day: 31, category: "Leisure", logo: "netflix")]
    }

    func testMonthliesSyncIsIdempotentAndDoesNotCreateSpending() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        XCTAssertTrue(try MoneyboardMonthliesSync.apply(to: &user, now: date("2027-02-01"), calendar: calendar))
        let original = try XCTUnwrap(user.payments)
        XCTAssertEqual(original.count, 3)
        XCTAssertTrue(user.months.isEmpty)
        XCTAssertEqual(original.last?.logo, "netflix")
        XCTAssertEqual(original.last?.nextDueDate(onOrAfter: date("2027-02-01"), calendar: calendar), date("2027-02-28"))
        XCTAssertFalse(try MoneyboardMonthliesSync.apply(to: &user, now: date("2027-02-01"), calendar: calendar))
        XCTAssertEqual(user.payments, original)
        var entries = syntheticMonthlies
        entries[0].amountMinor = 210000; entries[0].day = 5
        user.moneyboardMonthliesJSON = try monthlySnapshot(entries)
        XCTAssertTrue(try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar))
        XCTAssertEqual(user.payments?.map(\.id), original.map(\.id))
        XCTAssertEqual(user.payments?.first?.amountMinor, 210000)
        XCTAssertEqual(user.payments?.first?.anchorDate(calendar: calendar).map { calendar.component(.day, from: $0) }, 5)
    }

    func testMonthliesSyncKeepsLocalEditsPauseAndDeletedSchedules() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        let original = user.payments![0]
        user.payments![0].name = "My rent"
        user.payments![0].amountMinor = 190000
        user.payments![0].dueDate = "2027-01-04"
        user.payments![0].isActive = false
        user.payments![0].preserveLocalEdits(comparedTo: original)
        let local = user.payments![0]
        let deletedID = user.payments![1].id
        user.removePayments([deletedID])
        let manual = ScheduledPayment(kind: .recurring, name: "Phone only", amountMinor: 1234)
        user.payments!.append(manual)
        var entries = syntheticMonthlies
        entries[0].name = "New desktop rent"; entries[0].amountMinor = 220000; entries[0].day = 10
        user.moneyboardMonthliesJSON = try monthlySnapshot(entries)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        XCTAssertEqual(user.payments?.first { $0.id == original.id }, local)
        XCTAssertFalse(user.payments!.contains { $0.id == deletedID })
        XCTAssertTrue(user.payments!.contains(manual))
        user.moneyboardMonthliesJSON = try monthlySnapshot([])
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        XCTAssertEqual(user.payments, [manual])
    }

    func testMonthliesAdoptsExistingManualAndLegacyBillsOnce() throws {
        var user = ThriftyUser.sampleUser
        let manual = ScheduledPayment(kind: .recurring, name: "Netflix", amountMinor: 2000, dueDate: "2027-01-31")
        let legacy = ScheduledPayment(kind: .recurring, name: "Rent", amountMinor: 180000, sourceKey: "moneyboard.bill|Rent")
        user.payments = [manual, legacy]
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        XCTAssertEqual(user.payments?.count, 3)
        XCTAssertEqual(user.payments?.first { $0.name == "Rent" }?.id, legacy.id)
        XCTAssertEqual(user.payments?.first { $0.name == "Netflix" }?.id, manual.id)
    }

    func testInvalidMonthliesSnapshotCannotPartiallyChangePayments() throws {
        var user = ThriftyUser.sampleUser
        user.payments = [ScheduledPayment(kind: .recurring, name: "Keep me")]
        let original = user.payments
        for kind in 0..<4 {
            var entries = syntheticMonthlies
            if kind == 0 { entries.append(entries[0]) }
            if kind == 1 { entries[2].amountMinor = -1 }
            if kind == 2 { entries[2].day = 32 }
            if kind == 3 { entries[2].logo = "https://example.com/private" }
            user.moneyboardMonthliesJSON = try monthlySnapshot(entries)
            XCTAssertThrowsError(try MoneyboardMonthliesSync.apply(to: &user))
            XCTAssertEqual(user.payments, original)
        }
    }

    func testRecurringBrandArtworkAndSpecificServices() {
        XCTAssertEqual(RecurringServiceBrand.matching("NETFLIX.COM")?.id, "netflix")
        XCTAssertEqual(RecurringServiceBrand.matching("APPLE MUSIC")?.name, "Apple Music")
        XCTAssertEqual(RecurringServiceBrand.matching("ICLOUD")?.name, "iCloud")
        XCTAssertNil(RecurringServiceBrand.assetName("../private"))
        for id in RecurringServiceBrand.logoIDs {
            XCTAssertNotNil(UIImage(named: RecurringServiceBrand.assetName(id)!), id)
        }
    }

    func testHistoryExcludesMonthliesFrom3500To500WithoutDeletingRawRows() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        let rows = [Purchase(name: "Bilt Rent", date: date("2026-12-01"), cost: 2000, category: "Housing"),
                    Purchase(name: "Tesla Car Payment", date: date("2026-12-15"), cost: 980, category: "Transport"),
                    Purchase(name: "NETFLIX.COM", date: date("2026-12-31"), cost: 20, category: "Leisure"),
                    Purchase(name: "Cafe", date: date("2026-12-12"), cost: 200, category: "Dining"),
                    Purchase(name: "Shopping", date: date("2026-12-18"), cost: 300, category: "Shopping")]
        let excluded = user.monthlyBillIDs(in: rows)
        XCTAssertEqual(excluded.count, 3)
        XCTAssertEqual(Month.spendingOutsideBills(rows, billIDs: excluded), 500)
        user.moneyboardStatements = [MoneyboardStatement(bank: "Synthetic", card: "0000", close: "2026-12-31", rows: rows.enumerated().map { i, row in
            .init(date: PaymentDates.isoString(row.date), name: row.name, amount: Int(row.cost * 100), cat: row.category, isMonthly: i < 3)
        })]
        let history = user.statementMonths(now: date("2027-01-01"))
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(Month.moneySpent(for: history[0]), 500)
        XCTAssertEqual(history[0].purchases.map(\.name), ["Cafe", "Shopping"])
        XCTAssertEqual(user.moneyboardStatements?.first?.rows.count, 5)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.cost }, 3500)
    }

    func testHistoryExplicitFlagsKeepOneOffsAndEmptyMonthDoesNotFallBack() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        let first = Purchase(name: "Netflix", date: date("2026-12-01"), cost: 20, category: "Leisure")
        let second = Purchase(name: "Netflix", date: date("2026-12-02"), cost: 20, category: "Leisure")
        let credit = Purchase(name: "Unrelated credit", date: date("2026-12-04"), cost: -10, category: "Credits")
        XCTAssertEqual(user.monthlyBillIDs(in: [first, second, credit], classifications: [first.id: true, second.id: false]), [first.id.uuidString])
        XCTAssertEqual(user.monthlyBillIDs(in: [first, second], classifications: [first.id: true]), [first.id.uuidString])
        user.moneyboardStatements = [.init(bank: "Synthetic", card: "0000", close: "2026-12-31", rows: [
            .init(date: "2026-12-01", name: "Rent", amount: 200000, cat: "Housing", isMonthly: true)])]
        let result = user.statementMonths(now: date("2027-01-01"))
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue(result[0].purchases.isEmpty)
        XCTAssertEqual(Month.moneySpent(for: result[0]), 0)
    }

    func testHistoryRefundForExcludedBillDoesNotReduceOrdinarySpendingTwice() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user, calendar: calendar)
        let charge = Purchase(name: "Netflix", date: date("2026-12-01"), cost: 20, category: "Leisure")
        let refund = Purchase(name: "Netflix", date: date("2026-12-03"), cost: -20, category: "Credits")
        let unrelated = Purchase(name: "Cafe", date: date("2026-12-04"), cost: 50, category: "Dining")
        XCTAssertEqual(Month.spendingOutsideBills([charge, refund, unrelated], billIDs: user.monthlyBillIDs(in: [charge, refund, unrelated])), 50)
    }

    @MainActor
    func testRenderPurchaseStyleOptionsInBothAppearances() throws {
        if #available(iOS 17.0, *) {
            for dark in [false, true] {
                let view = VStack(alignment: .leading, spacing: 18) {
                    ForEach(PurchaseListStyle.allCases) { style in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(style.title).font(.headline)
                            ForEach(PurchaseStyleSettingsView.samples) { purchase in
                                PurchaseCardContent(purchase: purchase, appearance: .defaultAppearance(for: purchase.category),
                                                    style: style, showsChevron: true)
                            }
                        }
                    }
                }
                .padding(16).frame(width: 390)
                .background(Color(uiColor: .systemGroupedBackground))
                .environment(\.colorScheme, dark ? .dark : .light)
                let renderer = ImageRenderer(content: view); renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                let attachment = XCTAttachment(image: image)
                attachment.name = "Purchase-styles-\(dark ? "dark" : "light")"
                attachment.lifetime = .keepAlways; add(attachment)
            }
        }
    }

    func testBankBrandsCoverSupportedIssuersAndKeepMatchingBounded() {
        let names = ["Chase", "Wells Fargo", "Citi", "Citibank", "Bank of America", "BofA",
                     "Capital One", "American Express", "Amex", "Discover", "U.S. Bank", "US Bank",
                     "PNC", "Truist", "TD Bank", "USAA", "Navy Federal", "Regions", "Citizens",
                     "Fifth Third", "Huntington", "Santander", "Ally", "SoFi", "BMO", "HSBC", "Synchrony", "Barclays"]
        for name in names { XCTAssertNotNil(BankBrand.matching(name), name) }
        XCTAssertEqual(BankBrand.matching("Citi Costco")?.id, "citi")
        XCTAssertEqual(BankBrand.matching("WELLS FARGO Checking")?.id, "wells-fargo")
        XCTAssertEqual(BankBrand.matching("U.S. Bank Visa")?.id, "us-bank")
        XCTAssertEqual(BankBrand.matching("Citi-Mobile")?.id, "citi")
        for name in ["", "Unknown issuer", "Universally", "Discoverable", "Chasewood", "Somewhere"] {
            XCTAssertNil(BankBrand.matching(name), name)
        }
        XCTAssertNil(BankBrand.matching(nil))
        XCTAssertEqual(Set(BankBrand.all.map(\.id)).count, 24)
        for brand in BankBrand.all {
            XCTAssertNotNil(UIImage(named: brand.assetName), "Missing bank image: " + brand.name)
        }
    }

    @MainActor
    func testRenderBankLogoGallery() throws {
        if #available(iOS 17.0, *) {
            for dark in [false, true] {
                let view = LazyVGrid(columns: Array(repeating: GridItem(.fixed(130)), count: 4), spacing: 18) {
                    ForEach(BankBrand.all) { brand in
                        VStack(spacing: 6) {
                            PaymentBankIcon(bank: brand.name)
                            Text(brand.name).font(.system(size: 11)).lineLimit(1)
                        }.frame(width: 130, height: 66)
                    }
                }
                .padding(20)
                .background(dark ? Color(white: 0.14) : .white)
                .foregroundStyle(dark ? .white : .black)
                .environment(\.colorScheme, dark ? .dark : .light)
                let renderer = ImageRenderer(content: view); renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                let attachment = XCTAttachment(image: image)
                attachment.name = "Bank-logos-\(dark ? "dark" : "light")"
                attachment.lifetime = .keepAlways; add(attachment)
            }
        }
    }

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
        XCTAssertEqual(Month.moneySpent(for: history[0]), 111)
        let repeated = user.statementMonths(now: date("2026-02-15"))
        XCTAssertEqual(history[0].id, repeated[0].id)
        XCTAssertEqual(history[0].purchases.map(\.id), repeated[0].purchases.map(\.id))
        XCTAssertEqual(user.months[0].purchases[0].id, purchase.id)
        XCTAssertEqual(Month.moneySpent(for: user.months[0]), 99)
    }

    func testDailyHistoryMergeUsesAllStatementRowsOnCoveredDaysAndTrackedRowsOtherwise() {
        var user = ThriftyUser.sampleUser
        let covered = Purchase(name: "Tracked replaced", date: date("2026-12-05"), cost: 90, category: "Dining")
        let uncovered = Purchase(name: "Tracked retained", date: date("2026-12-06"), cost: 30, category: "Dining")
        let coveredOtherCard = Purchase(name: "Other card same day", date: date("2026-12-05"), cost: 50, category: "Dining")
        user.months = [Month(budget: 800, purchases: [covered, uncovered, coveredOtherCard], startDate: date("2026-12-01"), endDate: date("2026-12-31"))]
        let original = user.months
        user.moneyboardStatements = [
            .init(bank: "Chase", card: "0000", close: "2026-12-31", rows: [
                .init(date: "2026-12-05", name: "Statement A", amount: 1000),
                .init(date: "2026-12-05", name: "Statement B", amount: 2000)]),
            .init(bank: "Citi", card: "1111", close: "2026-12-31", rows: [
                .init(date: "2026-12-05", name: "Statement other card", amount: 500)])]
        let result = user.statementMonths(now: date("2027-01-01"))
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(Set(result[0].purchases.map(\.name)), ["Statement A", "Statement B", "Statement other card", "Tracked retained"])
        XCTAssertEqual(Month.moneySpent(for: result[0]), 65)
        XCTAssertEqual(result[0].budget, 800)
        XCTAssertTrue(result[0].purchases.contains { $0.id == uncovered.id })
        XCTAssertEqual(user.months, original)
        XCTAssertEqual(user.moneyboardStatements?.flatMap(\.rows).count, 3)
    }

    func testDailyHistoryMergeKeepsBillOnlyDaysCoveredAndExcludesFallbackBills() throws {
        var user = ThriftyUser.sampleUser
        user.moneyboardMonthliesJSON = try monthlySnapshot(syntheticMonthlies)
        try MoneyboardMonthliesSync.apply(to: &user)
        user.months = [Month(budget: 1000, purchases: [
            Purchase(name: "Tracked covered day", date: date("2026-12-01"), cost: 90, category: "Dining"),
            Purchase(name: "Netflix", date: date("2026-12-20"), cost: 20, category: "Leisure"),
            Purchase(name: "Tracked cafe", date: date("2026-12-21"), cost: 12, category: "Dining")],
            startDate: date("2026-12-01"), endDate: date("2026-12-31"))]
        user.moneyboardStatements = [.init(bank: "Synthetic", card: "0000", close: "2026-12-31", rows: [
            .init(date: "2026-12-01", name: "Rent", amount: 200000, isMonthly: true)])]
        let result = user.statementMonths(now: date("2027-01-01"))
        XCTAssertEqual(result[0].purchases.map(\.name), ["Tracked cafe"])
        XCTAssertEqual(Month.moneySpent(for: result[0]), 12)
    }

    func testDailyHistoryMergePreservesCreditsAndIgnoresInvalidOrCurrentStatements() {
        var user = ThriftyUser.sampleUser
        user.months = [Month(budget: 100, purchases: [
            Purchase(name: "Covered charge", date: date("2026-12-05"), cost: 90, category: "Dining"),
            Purchase(name: "Saved charge", date: date("2026-12-06"), cost: 40, category: "Dining"),
            Purchase(name: "Saved credit", date: date("2026-12-07"), cost: -5, category: "Credits")],
            startDate: date("2026-12-01"), endDate: date("2026-12-31"))]
        user.moneyboardStatements = [
            .init(bank: "Synthetic", card: "0000", close: "2026-12-31", rows: [.init(date: "2026-12-05", name: "Statement credit", amount: -1000)]),
            .init(bank: "Synthetic", card: "bad", close: "2026-12-31", rows: [.init(date: "2026-12-06", name: "Invalid", amount: 99999)]),
            .init(bank: "Synthetic", card: "1111", close: "2027-01-31", rows: [.init(date: "2027-01-05", name: "Current", amount: 99999)])]
        let result = user.statementMonths(now: date("2027-01-10"))
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(Set(result[0].purchases.map(\.name)), ["Statement credit", "Saved charge", "Saved credit"])
        XCTAssertEqual(Month.moneySpent(for: result[0]), 25)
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

    func testMonthlyDaySelectionInShortMonthsKeepsItsIntendedDay() throws {
        let anchor = try XCTUnwrap(PaymentDates.monthlyAnchor(day: 31, now: date("2027-02-10"), calendar: calendar))
        let payment = ScheduledPayment(kind: .card, name: "Synthetic card", dueDate: anchor)
        XCTAssertEqual(payment.frequency, .monthly)
        XCTAssertEqual(payment.nextDueDate(onOrAfter: date("2027-02-10"), calendar: calendar), date("2027-02-28"))
        XCTAssertEqual(payment.nextDueDate(onOrAfter: date("2027-03-01"), calendar: calendar), date("2027-03-31"))
        XCTAssertEqual(payment.nextDueDate(onOrAfter: date("2027-04-01"), calendar: calendar), date("2027-04-30"))
        let leap = try XCTUnwrap(PaymentDates.monthlyAnchor(day: 31, now: date("2028-02-10"), calendar: calendar))
        let leapPayment = ScheduledPayment(kind: .card, name: "Synthetic card", dueDate: leap)
        XCTAssertEqual(leapPayment.nextDueDate(onOrAfter: date("2028-02-10"), calendar: calendar), date("2028-02-29"))
    }

    func testMonthlyDayEditsPreserveUnchangedFutureStatementDates() {
        XCTAssertEqual(PaymentDates.monthlyAnchor(day: 15, preserving: "2027-07-15", now: date("2026-12-31"), calendar: calendar), "2027-07-15")
        let changed = PaymentDates.monthlyAnchor(day: 20, preserving: "2027-07-15", now: date("2026-12-31"), calendar: calendar)
        XCTAssertEqual(changed, "2026-01-20")
        for day in [0, 32, -1] { XCTAssertNil(PaymentDates.monthlyAnchor(day: day, calendar: calendar)) }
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
