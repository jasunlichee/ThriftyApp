import XCTest

final class ThriftyUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testPurchaseStylesApplyToSummaryHistoryAndPersist() {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo", "--thrifty-readme-fixtures", "-thrifty.nightMode", "NO"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 15))

        func settings() {
            app.tabBars.buttons["Settings"].tap()
            let link = app.buttons["settings.purchaseStyle"]
            for _ in 0..<6 where !link.isHittable { app.swipeUp() }
            XCTAssertTrue(link.isHittable)
            link.tap()
            XCTAssertTrue(app.navigationBars["Purchase style"].waitForExistence(timeout: 5))
        }
        func choose(_ value: String) {
            let button = app.descendants(matching: .any)["purchaseStyle." + value].firstMatch
            if !button.waitForExistence(timeout: 5) {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "Purchase-style-missing-control"; shot.lifetime = .keepAlways; add(shot)
                print("Synthetic style screen hierarchy: \(app.debugDescription)")
            }
            for _ in 0..<5 where !button.isHittable { app.swipeUp() }
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertEqual(button.value as? String, "Selected")
        }
        func summary(_ value: String) {
            app.tabBars.buttons["Home"].tap()
            app.descendants(matching: .any)["home.purchaseDetails"].firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["purchaseCard." + value].firstMatch.waitForExistence(timeout: 5))
        }

        settings()
        choose("iconTiles")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Purchase-style-settings"; shot.lifetime = .keepAlways; add(shot)
        choose("dots")
        summary("dots")
        app.tabBars.buttons["History"].tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMMM yyyy"
        let previous = formatter.string(from: Calendar.current.date(byAdding: .month, value: -1, to: Date())!)
        let month = app.buttons.containing(.staticText, identifier: previous).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 10))
        month.tap()
        XCTAssertTrue(app.descendants(matching: .any)["purchaseCard.dots"].firstMatch.waitForExistence(timeout: 5))
        for style in ["labels", "original"] {
            settings(); choose(style); summary(style)
            if style == "labels" {
                app.tabBars.buttons["Settings"].tap()
                app.buttons["Categories"].tap()
                app.buttons["Dining"].tap()
                let preview = app.descendants(matching: .any)["category.purchasePreview.labels"].firstMatch
                XCTAssertTrue(preview.waitForExistence(timeout: 5))
                XCTAssertTrue(app.staticTexts["Test purchase only. It is not added to your spending."].exists)
                replaceText(in: app.textFields["category.name"], with: "Preview category")
                XCTAssertTrue(preview.label.contains("Preview category"))
                app.navigationBars.buttons.element(boundBy: 0).tap()
                app.tabBars.buttons["Home"].tap()
            }
        }
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 15))
        summary("original")
        settings(); choose("iconTiles")
    }

    private func launchDemo(bankFixture: Bool = false, testAccount: Bool = false, historyFixture: Bool = false, ringFixture: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo"]
        if historyFixture { app.launchArguments.append("--thrifty-history-performance-fixtures") }
        if ringFixture { app.launchArguments.append("--thrifty-ring-ui-fixtures") }
        if bankFixture { app.launchArguments.append("--thrifty-bank-ui-fixtures") }
        if testAccount { app.launchArguments.append("--thrifty-test-account") }
        app.launch()
        XCTAssertTrue(app.staticTexts["Demo · changes stay on this device"].waitForExistence(timeout: 15))
        return app
    }

    func testBudgetPresetsAndSyncedSummaryStayConsistent() {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo", "--thrifty-budget-sync-fixtures"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.budget"].tap()
        XCTAssertTrue(app.textFields["budget.amount"].waitForExistence(timeout: 5))
        app.buttons["budget.preset.1500"].tap()
        XCTAssertEqual(app.textFields["budget.amount"].value as? String, "1500")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Feature-monthly-budget"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["budget.save"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["$1500.00"].waitForExistence(timeout: 5))
        app.buttons["home.purchaseDetails"].tap()
        XCTAssertTrue(app.staticTexts["$1500.00"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Settings"].tap()
        app.buttons["demo.syncBudget"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["$1000.00"].waitForExistence(timeout: 5))
        app.buttons["home.purchaseDetails"].tap()
        XCTAssertTrue(app.staticTexts["$1000.00"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["$1500.00"].exists)
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.budget"].tap()
        XCTAssertEqual(app.textFields["budget.amount"].value as? String, "1000.00")
    }

    func testCaptureReadmeFeatureGallery() {
        let app = XCUIApplication()
        func launch(dark: Bool) {
            app.launchArguments = ["--thrifty-demo", "--thrifty-readme-fixtures", "-thrifty.nightMode", dark ? "YES" : "NO"]
            app.launch()
            let summary = app.descendants(matching: .any)["home.purchaseDetails"].firstMatch
            if !summary.waitForExistence(timeout: 15) {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "Gallery-launch-debug"; shot.lifetime = .keepAlways; add(shot)
                print("Synthetic gallery hierarchy: \(app.debugDescription)")
                XCTFail("Synthetic gallery did not show its summary")
            }
        }
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "Feature-" + name; attachment.lifetime = .keepAlways; add(attachment)
        }
        launch(dark: false)
        capture("home-light")
        app.descendants(matching: .any)["home.purchaseDetails"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls["purchases.status"].waitForExistence(timeout: 5))
        capture("purchases-date")
        app.buttons["Sort"].tap()
        app.buttons["Category: A–Z"].tap()
        capture("purchases-category")
        app.segmentedControls["purchases.status"].buttons["Uncategorized"].tap()
        capture("uncategorized")
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["Purchase History"].waitForExistence(timeout: 10))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMMM yyyy"
        let previousMonth = formatter.string(from: Calendar.current.date(byAdding: .month, value: -1, to: Date())!)
        let month = app.buttons.containing(.staticText, identifier: previousMonth).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 10))
        capture("history")
        month.tap()
        XCTAssertTrue(app.navigationBars[previousMonth].waitForExistence(timeout: 5))
        capture("history-month")
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.buttons["Add category"].waitForExistence(timeout: 5))
        capture("categories")
        app.buttons["Dining"].tap()
        XCTAssertTrue(app.textFields["category.name"].waitForExistence(timeout: 5))
        capture("category-icons")
        let color = app.buttons["category.color"]
        for _ in 0..<6 where !color.isHittable { app.swipeUp() }
        XCTAssertTrue(color.isHittable)
        app.swipeUp()
        capture("category-colors")
        app.tabBars.buttons["Home"].tap()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.payments"].tap()
        XCTAssertTrue(app.switches["payments.reminders"].waitForExistence(timeout: 5))
        capture("payments")
        app.tabBars.buttons["Home"].tap()
        app.buttons["Add purchase"].tap()
        XCTAssertTrue(app.textFields["purchase.name"].waitForExistence(timeout: 5))
        capture("new-purchase")
        launch(dark: true)
        capture("home-dark")
        app.descendants(matching: .any)["home.purchaseDetails"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls["purchases.status"].waitForExistence(timeout: 5))
        capture("purchases-dark")
    }

    // Record this flow with simctl using only local sample purchases for store media.
    func testRecordAppStorePreview() {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo", "--thrifty-readme-fixtures", "-thrifty.nightMode", "NO"]
        app.launch()
        let summary = app.descendants(matching: .any)["home.purchaseDetails"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        print("THRIFTY_PREVIEW_READY")
        fflush(stdout)
        Thread.sleep(forTimeInterval: 5)
        summary.tap()
        XCTAssertTrue(app.segmentedControls["purchases.status"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        app.buttons["Sort"].tap()
        app.buttons["Category: A–Z"].tap()
        Thread.sleep(forTimeInterval: 3)
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["Purchase History"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMMM yyyy"
        let previousMonth = formatter.string(from: Calendar.current.date(byAdding: .month, value: -1, to: Date())!)
        let month = app.buttons.containing(.staticText, identifier: previousMonth).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        month.tap()
        XCTAssertTrue(app.navigationBars[previousMonth].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.payments"].tap()
        XCTAssertTrue(app.switches["payments.reminders"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        print("THRIFTY_PREVIEW_FINISHED")
        fflush(stdout)
    }

    func testCategoryAddRenameAndDelete() {
        let app = launchDemo()
        app.tabBars.buttons["Categories"].tap()
        app.buttons["Add category"].tap()
        let name = app.textFields["category.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Pets")
        app.buttons["pawprint"].tap()
        app.buttons["category.save"].tap()
        let pets = app.buttons["Pets"]
        XCTAssertTrue(pets.waitForExistence(timeout: 5))
        pets.tap()
        replaceText(in: app.textFields["category.name"], with: "Pet care")
        app.buttons["category.save"].tap()
        let renamed = app.buttons["Pet care"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        renamed.swipeLeft()
        app.buttons["Delete"].tap()
        app.buttons["Delete category"].tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Pet care"])
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
        XCTAssertTrue(app.buttons["Uncategorized"].exists)
    }

    func testInvalidAmountAndFilteredDeletion() {
        let app = launchDemo()
        app.buttons["Add purchase"].tap()
        let name = app.textFields["purchase.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("SYNTHETIC LUNCH")
        let amount = app.textFields["purchase.amount"]
        amount.tap(); amount.typeText("12.345")
        let add = app.navigationBars.buttons["Add"]
        XCTAssertFalse(add.isEnabled)
        replaceText(in: amount, with: "19.95")
        XCTAssertFalse(app.textFields["purchase.tags"].exists)
        let dining = app.buttons["purchase.category.Dining"]
        for _ in 0..<5 where !dining.isHittable { app.swipeUp() }
        XCTAssertTrue(dining.isHittable)
        dining.tap()
        XCTAssertTrue(add.isEnabled)
        add.tap()
        let details = app.buttons["home.purchaseDetails"]
        for _ in 0..<4 where !details.isHittable { app.swipeUp() }
        details.tap()
        let search = app.searchFields.firstMatch
        if !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("LUNCH")
        let lunch = app.cells.containing(.staticText, identifier: "SYNTHETIC LUNCH").firstMatch
        XCTAssertTrue(lunch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["SYNTHETIC CAFE"].exists)
        lunch.swipeLeft()
        app.buttons["Delete"].tap()
        replaceText(in: search, with: "")
        XCTAssertTrue(app.staticTexts["SYNTHETIC CAFE"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["SYNTHETIC LUNCH"].exists)
    }

    func testSummaryCountOpensUncategorizedAndClearsAfterCategorizing() {
        let app = launchDemo()
        XCTAssertFalse(app.buttons["home.uncategorized"].exists)
        app.buttons["Add purchase"].tap()
        let name = app.textFields["purchase.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("SYNTHETIC UNKNOWN")
        let amount = app.textFields["purchase.amount"]
        amount.tap(); amount.typeText("8.25")
        let uncategorized = app.buttons["purchase.category.Uncategorized"]
        for _ in 0..<5 where !uncategorized.isHittable { app.swipeUp() }
        XCTAssertTrue(uncategorized.isHittable)
        uncategorized.tap()
        app.navigationBars.buttons["Add"].tap()
        let count = app.buttons["home.uncategorized"]
        for _ in 0..<5 where !count.isHittable { app.swipeUp() }
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertTrue(count.label.contains("1 uncategorized"))
        count.tap()
        let picker = app.segmentedControls["purchases.status"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["Uncategorized"].isSelected)
        XCTAssertFalse(app.staticTexts["SYNTHETIC CAFE"].exists)
        app.cells.containing(.staticText, identifier: "SYNTHETIC UNKNOWN").firstMatch.tap()
        let editorLoaded = app.textFields["purchase.name"].waitForExistence(timeout: 5)
        if !editorLoaded { print("Synthetic purchase navigation hierarchy: \(app.debugDescription)") }
        XCTAssertTrue(editorLoaded)
        XCTAssertEqual(app.textFields["purchase.amount"].value as? String, "8.25")
        let dining = app.buttons["purchase.category.Dining"]
        for _ in 0..<5 where !dining.isHittable { app.swipeUp() }
        if !dining.isHittable { print("Synthetic purchase editor hierarchy: \(app.debugDescription)") }
        XCTAssertTrue(dining.isHittable)
        dining.tap()
        let done = app.navigationBars.buttons["Done"]
        XCTAssertTrue(done.isEnabled)
        done.tap()
        let returnedToList = picker.waitForExistence(timeout: 5)
        if !returnedToList { print("Synthetic purchase save hierarchy: \(app.debugDescription)") }
        XCTAssertTrue(returnedToList)
        XCTAssertTrue(picker.buttons["Uncategorized"].isSelected)
        XCTAssertFalse(app.staticTexts["SYNTHETIC UNKNOWN"].exists)
        picker.buttons["Categorized"].tap()
        XCTAssertTrue(app.staticTexts["SYNTHETIC UNKNOWN"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SYNTHETIC CAFE"].exists)
        app.navigationBars["Purchases"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["home.purchaseDetails"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.uncategorized"].exists)
    }

    func testBankCaptureToggleAndTemplateForNormalAccount() {
        let app = launchDemo(bankFixture: true)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertFalse(app.buttons["settings.notificationTools"].exists)
        app.buttons["settings.bankPurchases"].tap()
        let capture = app.switches["bank.capture"]
        XCTAssertTrue(capture.waitForExistence(timeout: 5))
        XCTAssertEqual(capture.value as? String, "0")
        XCTAssertFalse(app.buttons["bank.addShortcut"].exists)
        XCTAssertFalse(app.buttons["bank.manageApps"].exists)
        XCTAssertFalse(app.buttons["bank.instructions"].exists)
        capture.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(capture.value as? String, "1")
        let add = app.buttons["bank.addShortcut"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bank.diagnostics.refresh"].exists)
        add.tap()
        let openedURL = app.staticTexts["demo.openedSetupURL"]
        XCTAssertTrue(openedURL.waitForExistence(timeout: 5))
        XCTAssertEqual(openedURL.label, "https://www.icloud.com/shortcuts/0f3fb13425e04883a80b7d6a52a7ed94")
        app.buttons["bank.manageApps"].tap()
        let managed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "shortcuts://"), object: openedURL)
        XCTAssertEqual(XCTWaiter.wait(for: [managed], timeout: 5), .completed)
        capture.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["bank.addShortcut"].exists)
        XCTAssertFalse(app.buttons["bank.manageApps"].exists)
        XCTAssertFalse(app.buttons["bank.instructions"].exists)
    }

    func testBankSetupGuideFitsScreenAndHidesTabBar() {
        let app = launchDemo(bankFixture: true)
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "README-home-synthetic"; home.lifetime = .keepAlways; add(home)
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.bankPurchases"].tap()
        let capture = app.switches["bank.capture"]
        XCTAssertTrue(capture.waitForExistence(timeout: 5))
        if capture.value as? String != "1" {
            capture.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        app.buttons["bank.instructions"].tap()
        for index in 0..<5 {
            let image = app.images["bank.setup.image.\(index)"]
            XCTAssertTrue(image.waitForExistence(timeout: 5))
            XCTAssertFalse(app.tabBars.firstMatch.exists)
            XCTAssertTrue(app.buttons["Close"].exists)
            XCTAssertFalse(app.buttons["Next"].exists)
            XCTAssertFalse(app.buttons["Back"].exists)
            XCTAssertEqual(app.buttons["Add Shortcut"].exists, index == 0)
            // The image's source is translated to crop the status bar; verify the
            // visible page remains stationary during a vertical gesture.
            XCTAssertLessThanOrEqual(image.frame.width, app.frame.width)
            let before = image.frame
            image.swipeUp()
            XCTAssertEqual(image.frame.minY, before.minY, accuracy: 2)
            XCTAssertEqual(image.frame.height, before.height, accuracy: 2)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "README-setup-\(index + 1)"; shot.lifetime = .keepAlways; add(shot)
            if index < 4 {
                image.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: image.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)))
            } else {
                XCTAssertTrue(app.staticTexts["Done! Repeat this for each bank"].exists)
                app.buttons["Close"].tap()
            }
        }
        XCTAssertTrue(app.switches["bank.capture"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.firstMatch.exists)
    }

    func testCaptureDiagnosticsAreAvailableForTestAccount() {
        let app = launchDemo(bankFixture: true, testAccount: true)
        app.tabBars.buttons["Settings"].tap()
        let tools = app.buttons["settings.notificationTools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 5))
        tools.tap()
        XCTAssertTrue(app.buttons["bank.diagnostics.refresh"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["notification.parserTests"].exists)
    }

    func testHistoryMergesStatementAndTrackedDaysWithoutRestoringBillDays() {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo", "--thrifty-monthlies-fixtures", "--thrifty-daily-history-fixtures"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 15))
        app.tabBars.buttons["History"].tap()
        let spent = app.staticTexts["$535.00"]
        XCTAssertTrue(spent.waitForExistence(timeout: 10))
        spent.tap()
        XCTAssertTrue(app.staticTexts["SYNTHETIC TRACKED FALLBACK"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SYNTHETIC CAFE"].exists)
        XCTAssertTrue(app.staticTexts["SYNTHETIC SHOP"].exists)
        XCTAssertFalse(app.staticTexts["SYNTHETIC REPLACED"].exists)
        XCTAssertFalse(app.staticTexts["SYNTHETIC BILL DAY"].exists)
        XCTAssertFalse(app.staticTexts["Rent"].exists)
    }

    func testSyncedMonthliesShowLogosAndHistoryExcludesBills() {
        let app = XCUIApplication()
        app.launchArguments = ["--thrifty-demo", "--thrifty-monthlies-fixtures"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.payments"].tap()
        XCTAssertTrue(app.staticTexts["Netflix"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["payment.serviceLogo.netflix"].exists)
        XCTAssertTrue(app.staticTexts["Detected in Moneyboard"].exists)
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Synced-monthly-payments"; preview.lifetime = .keepAlways; add(preview)
        app.tabBars.buttons["History"].tap()
        let spent = app.staticTexts["$500.00"]
        XCTAssertTrue(spent.waitForExistence(timeout: 10))
        spent.tap()
        XCTAssertTrue(app.staticTexts["SYNTHETIC CAFE"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SYNTHETIC SHOP"].exists)
        XCTAssertFalse(app.staticTexts["Rent"].exists)
        XCTAssertFalse(app.staticTexts["Netflix"].exists)
        XCTAssertFalse(app.staticTexts["Tesla Car Payment"].exists)
        let history = XCTAttachment(screenshot: app.screenshot())
        history.name = "History-without-monthly-bills"; history.lifetime = .keepAlways; add(history)
    }

    func testCardsRecurringPaymentsAndReminderPreference() {
        let app = launchDemo()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.payments"].tap()
        let reminders = app.switches["payments.reminders"]
        XCTAssertTrue(reminders.waitForExistence(timeout: 5))
        XCTAssertEqual(reminders.value as? String, "0")
        app.buttons["payments.addCard"].tap()
        let cardName = app.textFields["payment.name"]
        XCTAssertTrue(cardName.waitForExistence(timeout: 5))
        cardName.tap(); cardName.typeText("SYNTHETIC CARD")
        app.buttons["payment.bank"].tap()
        app.buttons["Chase"].tap()
        let monthlyDay = app.pickerWheels.firstMatch
        XCTAssertTrue(monthlyDay.waitForExistence(timeout: 5))
        monthlyDay.adjust(toPickerWheelValue: "28")
        let card = app.textFields["payment.card"]
        card.tap(); card.typeText("0000")
        let save = app.buttons["payment.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.staticTexts["SYNTHETIC CARD •••• 0000"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Monthly · Due")).firstMatch.exists)
        app.buttons.containing(.staticText, identifier: "SYNTHETIC CARD •••• 0000").firstMatch.tap()
        XCTAssertTrue(monthlyDay.waitForExistence(timeout: 5))
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Monthly-card-due-day"; preview.lifetime = .keepAlways; add(preview)
        XCTAssertEqual(monthlyDay.value as? String, "28")
        let hasDate = app.switches["payment.hasDate"]
        hasDate.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertFalse(monthlyDay.exists)
        hasDate.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(monthlyDay.waitForExistence(timeout: 5))
        XCTAssertEqual(monthlyDay.value as? String, "28")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["payments.addRecurring"].tap()
        let billName = app.textFields["payment.name"]
        XCTAssertTrue(billName.waitForExistence(timeout: 5))
        XCTAssertTrue(monthlyDay.waitForExistence(timeout: 5))
        monthlyDay.adjust(toPickerWheelValue: "15")
        billName.tap(); billName.typeText("SYNTHETIC SUBSCRIPTION")
        let amount = app.textFields["payment.amount"]
        amount.tap(); amount.typeText("12.345")
        XCTAssertFalse(save.isEnabled)
        replaceText(in: amount, with: "12.34")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let bill = app.staticTexts["SYNTHETIC SUBSCRIPTION"]
        XCTAssertTrue(bill.waitForExistence(timeout: 5))
        app.buttons.containing(.staticText, identifier: "SYNTHETIC SUBSCRIPTION").firstMatch.tap()
        XCTAssertTrue(monthlyDay.waitForExistence(timeout: 5))
        XCTAssertEqual(monthlyDay.value as? String, "15")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        reminders.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(reminders.value as? String, "1")
        XCTAssertTrue(app.staticTexts["At 10 AM the day before each payment."].exists)
        let row = app.cells.containing(.staticText, identifier: "SYNTHETIC SUBSCRIPTION").firstMatch
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertFalse(bill.exists)
        XCTAssertTrue(app.staticTexts["SYNTHETIC CARD •••• 0000"].exists)
    }

    func testNightModePersistsAcrossLaunches() {
        let app = launchDemo()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Night Mode"].tap()
        let toggle = app.switches["settings.nightMode"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.value as? String == "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.terminate(); app.launch()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Night Mode"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testLargeStatementHistoryOpensAndNavigationRemainsResponsive() {
        let app = launchDemo(historyFixture: true)
        app.tabBars.buttons["History"].tap()
        let month = app.buttons.containing(.staticText, identifier: "October 2026").firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 8))
        month.tap()
        XCTAssertTrue(app.navigationBars["October 2026"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SYNTHETIC STATEMENT"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Bank statements"].exists)
        app.navigationBars["October 2026"].buttons["Sort"].tap()
        app.buttons["Price: highest first"].tap()
        app.navigationBars["October 2026"].buttons["Sort"].tap()
        app.buttons["Category: A–Z"].tap()
        app.navigationBars["October 2026"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["Add purchase"].waitForExistence(timeout: 5))
        for _ in 0..<2 {
            app.tabBars.buttons["History"].tap()
            XCTAssertTrue(month.waitForExistence(timeout: 2))
            XCTAssertFalse(app.progressIndicators["history.loading"].exists)
            app.tabBars.buttons["Home"].tap()
        }
        app.tabBars.buttons["History"].tap()
        app.scrollViews.firstMatch.swipeDown()
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertFalse(app.progressIndicators["history.loading"].exists)
    }

    func testReturningToSettingsResetsItsNavigation() {
        let app = launchDemo()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Night Mode"].tap()
        XCTAssertTrue(app.switches["settings.nightMode"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["settings.nightMode"].exists)
    }

    func testRingReleaseClearsSelection() {
        let app = launchDemo(ringFixture: true)
        let ring = app.otherElements["home.spendingRing"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5))
        let right = ring.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        let left = ring.coordinate(withNormalizedOffset: CGVector(dx: 0.07, dy: 0.5))
        right.tap()
        XCTAssertFalse(app.staticTexts["Dining"].exists)
        right.press(forDuration: 0.3, thenDragTo: left)
        XCTAssertFalse(app.staticTexts["Travel"].exists)
        let summary = app.buttons["home.purchaseDetails"]
        XCTAssertTrue(summary.isHittable)
        let y = summary.frame.minY
        app.swipeUp()
        XCTAssertEqual(summary.frame.minY, y, accuracy: 1)
    }

    private func replaceText(in field: XCUIElement, with text: String) {
        field.tap()
        if let value = field.value as? String, !value.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        if !text.isEmpty { field.typeText(text) }
    }
}
