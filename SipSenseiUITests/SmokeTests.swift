import XCTest

/// Smoke tests: tap through the app like a person would and fail if it crashes.
/// They catch the bugs the logic tests can't see (threads, animations, screens),
/// like the crash on 29 Oct. Run them on the iPhone, not only in the simulator:
///
///     xcodebuild test -scheme SmokeTests -destination 'id=<iPhone UDID>'
///
/// The app runs in UI test mode (`-UITestMode`, see `AppEnvironment`): sample
/// drinks in memory, separate settings, no Health, weather or reminders. A run
/// never changes the real drinks, settings or ranks on the phone.
@MainActor
final class SmokeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITestMode"]
        app.launch()
    }

    private func tab(_ name: String) {
        app.tabBars.buttons[name].firstMatch.tap()
    }

    /// Fails if the app is no longer running (it crashed or was killed).
    /// Opens a Settings sub-screen from the main list (going back to the list first).
    private func openSettings(_ id: String) {
        tab("Settings")
        let row = app.buttons[id].firstMatch
        for _ in 0..<3 where !row.waitForExistence(timeout: 1) {
            app.navigationBars.buttons.firstMatch.tap()
        }
        row.tap()
    }

    /// Scrolls down until the element is on screen (lists only build visible rows).
    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    private func assertAlive(_ step: String) {
        XCTAssertEqual(app.state, .runningForeground, "App stopped after: \(step)")
    }

    func testEveryTabOpens() {
        for name in ["History", "Stats", "Settings", "Today"] {
            tab(name)
            assertAlive("opening \(name)")
        }
    }

    func testFastTabSwitching() {
        for i in 0..<20 {
            tab(["Today", "History", "Stats", "Settings"][i % 4])
        }
        assertAlive("20 fast tab switches")
    }

    /// The day replay crashed reliably on the phone before the 29 Oct fix.
    func testDayReplayRepeatedlyAndWhileSwitchingTabs() {
        tab("History")
        let day = app.buttons["dayRow"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        let replay = app.buttons["replayButton"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        for _ in 0..<3 {
            replay.tap()
            sleep(1)
        }
        tab("Stats")  // leave mid-replay
        tab("History")
        replay.tap()
        sleep(4)
        assertAlive("replaying the day")
    }

    func testLogADrinkThroughTheEditor() {
        app.buttons["Add drink"].firstMatch.tap()
        let water = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Glass of water'")).firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        water.tap()
        let add = app.buttons["Add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        assertAlive("logging a drink")
    }

    /// Opening the scan screen made the drop jump; opening it repeatedly checks it stays stable.
    func testScanScreenOpensAndClosesRepeatedly() {
        for _ in 0..<3 {
            app.buttons["Scan"].firstMatch.tap()
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 5))
            sleep(1)
            cancel.tap()
        }
        assertAlive("opening the scanner three times")
    }

    /// Congratulations, then the quote line by line, ending with the Lao Tzu line.
    func testBlackBeltQuote() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UITestBlackBelt"]
        app.launch()
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "The black belt screen should appear")
        XCTAssertTrue(app.staticTexts["New belt!"].exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["Black belt is just the beginning"].waitForExistence(timeout: 5))
        let quote = app.staticTexts.containing(NSPredicate(format: "label ENDSWITH 'without trying to.'")).firstMatch
        XCTAssertTrue(quote.waitForExistence(timeout: 10), "Should fade over to the quote on its own")
        XCTAssertTrue(app.staticTexts["— Lao Tzu"].exists)
        let done = app.buttons["Keep flowing"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].firstMatch.waitForExistence(timeout: 5))
        assertAlive("the black belt quote")
    }

    /// A barcode that isn't in the database: a clear message, then manual entry.
    /// Works without internet too: then the error also offers manual entry.
    func testUnknownBarcodeIsNeverSilentlyWater() {
        app.buttons["Scan"].firstMatch.tap()
        let field = app.textFields["Barcode number"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("7610000000017")
        app.buttons["Look up"].tap()

        let manual = app.buttons["Enter it manually"]
        XCTAssertTrue(manual.waitForExistence(timeout: 15), "Should offer manual entry, not open a result")
        manual.tap()

        let add = app.buttons["Add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(add.isEnabled, "Nothing to add before a name and a type are given")

        let name = app.textFields.element(boundBy: 0)
        name.tap()
        name.typeText("Brand new drink")
        XCTAssertFalse(add.isEnabled, "A name alone isn't enough: nothing defaults to water")
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Type'")).firstMatch.tap()
        let juice = app.buttons["Juice"].firstMatch
        XCTAssertTrue(juice.waitForExistence(timeout: 3))
        juice.tap()
        XCTAssertTrue(add.isEnabled)
        add.tap()
        let notNow = app.buttons["Not now"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 3))
        notNow.tap()

        // Next time this barcode is known, without any internet.
        let scan = app.buttons["Scan"].firstMatch
        XCTAssertTrue(scan.waitForExistence(timeout: 5))
        sleep(1)
        scan.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("7610000000017")
        app.buttons["Look up"].tap()
        XCTAssertTrue(app.textFields["Name, e.g. Rivella Rot"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.textFields["Name, e.g. Rivella Rot"].value as? String, "Brand new drink")
        assertAlive("remembering an unknown drink")
    }

    /// Quick log edit mode, many times, as fast as a person could: long press opens it
    /// without logging, drag moves tiles, remove, add back, Done, leaving the tab.
    func testQuickLogEditModeStress() {
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log Glass of water, 250 ml")).firstMatch
        for _ in 0..<4 where !water.isHittable { app.swipeUp() }
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        for round in 0..<3 {
            water.press(forDuration: 0.8)
            let done = app.buttons["Done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 3), "Round \(round)")
            if round == 0 {
                // A long press opens the edit mode and never logs the drink.
                XCTAssertFalse(app.staticTexts["Undo"].exists, "A long press must not log the drink")
                XCTAssertFalse(app.buttons["Undo"].exists, "A long press must not log the drink")
                // Dragging really moves a tile.
                let first = app.otherElements["quickLogEdit-Glass of water"]
                XCTAssertTrue(first.waitForExistence(timeout: 3))
                let startX = first.frame.minX
                first.press(forDuration: 0.8, thenDragTo: app.otherElements["quickLogEdit-Espresso"])
                sleep(1)
                XCTAssertNotEqual(first.frame.minX, startX, "Dragging should move the tile")
            }
            let names = ["Glass of water", "Bottle of water", "Espresso", "Coffee", "Black tea", "Herbal tea"]
            for i in 0..<5 {
                app.otherElements["quickLogEdit-\(names[i])"]
                    .press(forDuration: 0.3, thenDragTo: app.otherElements["quickLogEdit-\(names[i + 1])"])
            }
            let remove = app.buttons["Remove Beer from the Quick log"]
            XCTAssertTrue(remove.exists)
            remove.tap()
            app.buttons["Add a drink to the Quick log"].tap()
            let beer = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Beer'")).firstMatch
            XCTAssertTrue(beer.waitForExistence(timeout: 5))
            beer.tap()
            // Opening the add sheet ended edit mode like Done (11 Nov); Beer is back as a normal tile.
            let beerTile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log Beer")).firstMatch
            XCTAssertTrue(beerTile.waitForExistence(timeout: 5), "Round \(round): Beer is back in the Quick log")
            XCTAssertFalse(done.exists, "Round \(round): the sheet ended edit mode")
            sleep(1)
        }
        // Leaving the tab during editing ends it cleanly.
        water.press(forDuration: 0.8)
        tab("Stats")
        tab("Today")
        XCTAssertTrue(app.buttons["Add drink"].firstMatch.waitForExistence(timeout: 3))
        assertAlive("stressing the Quick log")
    }

    /// Stars are the Quick log's top three, above a line: taking a
    /// star out of the Quick log lets the next drink move up and take its star.
    func testStarsAreTheTopThree() {
        tab("Today")
        let quickWater = app.buttons["Log Glass of water, 250 ml, star 1 on the widgets"].firstMatch
        for _ in 0..<4 where !quickWater.isHittable { app.swipeUp() }
        XCTAssertTrue(quickWater.waitForExistence(timeout: 5))
        // A line under the first row marks the widget drinks, outside edit mode too.
        let line = app.descendants(matching: .any)["quickLogWidgetLine"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(line.frame.minY, quickWater.frame.maxY, "The line sits under the widget drinks")
        let fourth = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log ' AND NOT (label CONTAINS 'on the widgets')")).firstMatch
        XCTAssertTrue(fourth.exists)
        XCTAssertLessThan(line.frame.maxY, fourth.frame.minY, "…and above the others")
        // Screenshot with the line clear of the tab bar, then back to the tile.
        app.swipeUp(velocity: .slow)
        attachScreenshot("widget-line")
        for _ in 0..<3 where !quickWater.isHittable { app.swipeDown(velocity: .slow) }
        quickWater.press(forDuration: 1.0)
        XCTAssertTrue(line.waitForExistence(timeout: 3), "Still there in edit mode")
        sleep(1)
        attachScreenshot("widget-line-edit")
        let editTile = app.descendants(matching: .any)["quickLogEdit-Glass of water"].firstMatch
        XCTAssertTrue(editTile.waitForExistence(timeout: 5))
        XCTAssertEqual(editTile.value as? String, "Star 1, on the widgets")
        let presetsLink = app.buttons["All drink presets"].firstMatch
        XCTAssertTrue(presetsLink.waitForExistence(timeout: 5))
        XCTAssertTrue(presetsLink.isHittable, "Must be reachable: the page doesn't scroll in edit mode")
        presetsLink.tap()
        let list = app.collectionViews["presetList"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for number in 1...3 {
            XCTAssertTrue(list.descendants(matching: .any)["Star \(number), on the widgets"].waitForExistence(timeout: 3))
        }
        XCTAssertFalse(list.descendants(matching: .any)["Star 4, on the widgets"].exists)
        // Glass of water is first: taking it out of the Quick log moves the others up.
        let firstRemove = list.buttons.matching(identifier: "Remove from Quick log").firstMatch
        XCTAssertTrue(firstRemove.waitForExistence(timeout: 3))
        firstRemove.tap()
        XCTAssertTrue(list.descendants(matching: .any)["Star 3, on the widgets"].waitForExistence(timeout: 3),
                      "The fourth drink moved up and took the free star")
        assertAlive("changing stars")
    }

    func testStatsChartsCanBeTapped() {
        tab("Stats")
        let window = app.windows.firstMatch
        // Tap around the charts (bars, donut) while scrolling down.
        for _ in 0..<3 {
            for x in [0.2, 0.5, 0.8] {
                window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.6)).tap()
            }
            app.swipeUp()
        }
        assertAlive("tapping the Stats charts")
    }

    /// Stats periods (18 Dec 2026): ‹ shows "Back to now", which returns; the dates open the picker;
    /// leaving the tab goes back to the current period.
    func testStatsPeriodPickerAndBackToNow() {
        tab("Stats")
        let back = app.buttons["statsBackToNow"]
        XCTAssertFalse(back.exists)
        app.buttons["Earlier"].firstMatch.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 3))
        app.buttons["statsPeriodDates"].tap()
        XCTAssertTrue(app.navigationBars["Pick a week"].waitForExistence(timeout: 3))
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Earlier"].firstMatch.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        tab("History")
        tab("Stats")
        XCTAssertTrue(app.buttons["Earlier"].waitForExistence(timeout: 3))
        XCTAssertFalse(back.exists)
        assertAlive("picking a Stats period")
    }

    /// Challenges (18 Dec 2026): start one on Stats, see it on Today, end it early.
    func testChallengeStartShowsOnTodayAndEndsEarly() {
        tab("Stats")
        let start = app.buttons["startChallenge"]
        scrollTo(start)
        start.tap()
        let confirm = app.buttons["confirmStartChallenge"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        tab("Today")
        XCTAssertTrue(app.staticTexts["todayChallengeLine"].waitForExistence(timeout: 3)
                      || app.descendants(matching: .any)["todayChallengeLine"].waitForExistence(timeout: 1))
        tab("Stats")
        let end = app.buttons["End early"]
        scrollTo(end)
        end.tap()
        app.buttons["End challenge"].firstMatch.tap()
        scrollTo(start)
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        assertAlive("a challenge")
    }

    /// Money page (18 Dec 2026): opens from the Money card and closes again.
    func testMoneyPageOpens() {
        tab("Stats")
        app.buttons["Edit"].firstMatch.tap()
        let add = app.buttons["Add Money"].firstMatch
        scrollTo(add)
        if add.exists { add.tap() }
        app.buttons["Done"].firstMatch.tap()
        let open = app.buttons["openMoneyPage"]
        scrollTo(open)
        XCTAssertTrue(open.exists, "the sample coffees have prices")
        attachScreenshot("money-card")
        open.tap()
        XCTAssertTrue(app.staticTexts["Spending per month"].waitForExistence(timeout: 3))
        attachScreenshot("money-page")
        app.buttons["Done"].firstMatch.tap()
        assertAlive("the Money page")
    }

    /// Caffeine page (18 Dec 2026): opens from the Caffeine card, steps back a day, closes.
    func testCaffeinePageOpens() {
        tab("Stats")
        let open = app.buttons["openCaffeinePage"]
        scrollTo(open)
        XCTAssertTrue(open.exists, "the Caffeine card is shown by default")
        open.tap()
        XCTAssertTrue(app.staticTexts["Latest coffee today"].waitForExistence(timeout: 3))
        app.buttons["Earlier day"].firstMatch.tap()
        attachScreenshot("caffeine-page")
        app.buttons["Done"].firstMatch.tap()
        assertAlive("the Caffeine page")
    }

    /// Alcohol page (18 Dec 2026): opens from the Alcohol card, sets a weekly limit, closes.
    func testAlcoholPageOpens() {
        tab("Stats")
        app.navigationBars.buttons["Edit"].firstMatch.tap()
        let add = app.buttons["addCard-alcohol"]
        for _ in 0..<6 where !add.isHittable { app.swipeUp() }
        add.tap()
        app.navigationBars.buttons["Done"].firstMatch.tap()
        let open = app.buttons["openAlcoholPage"]
        scrollTo(open)
        open.tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 3))
        app.steppers["alcoholWeeklyLimit"].buttons.element(boundBy: 1).tap()
        attachScreenshot("alcohol-page")
        app.buttons["Done"].firstMatch.tap()
        assertAlive("the Alcohol page")
    }

    /// Monthly reports (18 Dec 2026): Settings › Stats › Monthly reports opens a finished month.
    func testMonthlyReportOpens() {
        openSettings("settingsStats")
        let link = app.buttons["monthlyReportsLink"]
        scrollTo(link)
        link.tap()
        let month = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Goal on' OR label CONTAINS 'No drinks'")).firstMatch
        if month.waitForExistence(timeout: 3) {
            month.tap()
            XCTAssertTrue(app.staticTexts["Water"].waitForExistence(timeout: 3) || app.staticTexts["No drinks logged this month."].exists)
            attachScreenshot("monthly-report")
        } else {
            XCTAssertTrue(app.staticTexts["Your first report is ready after your first full month."].exists)
        }
        assertAlive("the monthly report")
    }

    /// Drink colours: choose a preset, make a copy, delete it again.
    func testDrinkColours() {
        openSettings("settingsAppearance")
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drink colours'")).firstMatch
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        link.tap()
        let garden = app.staticTexts["Garden"].firstMatch
        XCTAssertTrue(garden.waitForExistence(timeout: 5))
        garden.tap()
        let newPalette = app.buttons["New palette from Garden"].firstMatch
        scrollTo(newPalette)
        newPalette.tap()
        let mine = app.staticTexts["My Garden"].firstMatch
        scrollTo(mine)
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        mine.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertFalse(mine.waitForExistence(timeout: 2))
        assertAlive("deleting a palette")
    }

    /// Renaming a built-in palette from the list makes a copy with the new name.
    func testRenamePalette() {
        openSettings("settingsAppearance")
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drink colours'")).firstMatch
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        link.tap()
        let garden = app.staticTexts["Garden"].firstMatch
        XCTAssertTrue(garden.waitForExistence(timeout: 5))
        garden.swipeLeft()
        app.buttons["Rename"].firstMatch.tap()
        let alert = app.alerts["Rename palette"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let field = alert.textFields.firstMatch
        attachScreenshot("rename-alert")
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Meadow")
        let rename = alert.buttons["Rename"]
        XCTAssertTrue(rename.isEnabled, "Rename must work after the field was cleared and retyped")
        sleep(1)   // a tap while the keyboard's suggestion bar appears gets lost
        rename.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "the alert closes")
        let meadow = app.staticTexts["Meadow"].firstMatch
        scrollTo(meadow)
        XCTAssertTrue(meadow.waitForExistence(timeout: 5))
        XCTAssertTrue(garden.exists, "the built-in stays")
        attachScreenshot("renamed")
        assertAlive("renaming a palette")
    }

    /// Switching to fl oz changes what's shown everywhere, and back to ml shows the same amounts again.
    func testFluidOunces() {
        openSettings("settingsUnits")
        let picker = app.segmentedControls["volumeUnitPicker"]
        for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
        picker.buttons["fl oz (US)"].tap()
        openSettings("settingsGoal")
        XCTAssertTrue(app.staticTexts["Daily water goal, 68 fl oz"].waitForExistence(timeout: 5), "goal 2000 ml in fl oz")
        attachScreenshot("oz-goal")

        tab("Today")
        sleep(1)
        attachScreenshot("oz-today-top")
        app.buttons["Add drink"].firstMatch.tap()
        // A row in the sheet ("Bottle of water, …"), not the Quick log tile ("Log Bottle of water, …").
        let bottle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bottle of water'")).firstMatch
        XCTAssertTrue(bottle.waitForExistence(timeout: 5))
        bottle.tap()
        sleep(2)
        attachScreenshot("oz-editor")
        app.buttons["Cancel"].firstMatch.tap()

        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log Glass of water, 8.5 fl oz")).firstMatch
        for _ in 0..<4 where !water.isHittable { app.swipeUp() }
        XCTAssertTrue(water.waitForExistence(timeout: 5), "Quick log tiles in fl oz")
        attachScreenshot("oz-today")

        openSettings("settingsUnits")
        for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
        picker.buttons["ml"].tap()
        tab("Today")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log Glass of water, 250 ml")).firstMatch
            .waitForExistence(timeout: 5), "back to exactly 250 ml")
        assertAlive("switching units")
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Very large text: a swipe on a tile scrolls the page (the grid may not fit), holding drags.
    func testQuickLogEditModeWithLargeText() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log Glass of water, 250 ml")).firstMatch
        for _ in 0..<6 where !water.isHittable { app.swipeUp() }
        water.press(forDuration: 1.0)
        let first = app.otherElements["quickLogEdit-Glass of water"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        sleep(1)
        let startY = first.frame.minY
        let beer = app.otherElements["quickLogEdit-Beer"]
        // A real finger-length swipe that starts on the tile.
        let start = beer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)),
                    withVelocity: .fast, thenHoldForDuration: 0)
        sleep(1)
        XCTAssertLessThan(first.frame.minY, startY, "A swipe on a tile should scroll the page")
        XCTAssertTrue(app.buttons["All drink presets"].firstMatch.isHittable)
        app.swipeDown()
        sleep(1)
        let black = app.otherElements["quickLogEdit-Black tea"]
        let startX = black.frame.minX
        black.press(forDuration: 0.6, thenDragTo: app.otherElements["quickLogEdit-Coffee"])
        sleep(1)
        XCTAssertNotEqual(black.frame.minX, startX, "Holding and dragging should move the tile")
        assertAlive("editing with very large text")
    }

    /// A database that can't be opened: a clear message, no crash, and no app behind it.
    func testDatabaseProblemScreen() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UITestDatabaseProblem"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Your drinks couldn't be opened"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        assertAlive("showing the database problem")
    }

    /// The intro screens: Next through all four, then the app. Settings › About shows them again.
    func testTutorial() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UITestTutorial"]
        app.launch()
        let next = app.buttons["tutorialNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        attachScreenshot("tutorial-1")
        for step in 2...4 {
            next.tap()
            sleep(1)
            attachScreenshot("tutorial-\(step)")
        }
        next.tap()  // Start
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        openSettings("settingsAbout")
        app.buttons["showTutorial"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tutorialSkip"].waitForExistence(timeout: 5))
        app.buttons["tutorialSkip"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        assertAlive("the tutorial")
    }

    /// Stats edit mode: the real cards jiggle; add one from the tray, hide one, Done.
    func testStatsCustomise() {
        tab("Stats")
        app.navigationBars.buttons["Edit"].firstMatch.tap()
        let add = app.buttons["addCard-alcohol"]
        for _ in 0..<6 where !add.isHittable { app.swipeUp() }
        attachScreenshot("stats-edit")
        add.tap()
        XCTAssertFalse(add.waitForExistence(timeout: 1), "added cards leave the tray")
        for _ in 0..<6 { app.swipeDown() }
        app.buttons["Hide Daily amount"].firstMatch.tap()
        app.navigationBars.buttons["Done"].firstMatch.tap()
        let alcohol = app.staticTexts["Alcohol"].firstMatch
        for _ in 0..<6 where !alcohol.exists { app.swipeUp() }
        XCTAssertTrue(alcohol.exists, "the added card shows after Done")
        attachScreenshot("stats-after")
        assertAlive("customising Stats")
    }

    /// Delete all data: cancel at each of the four steps, then go through all of
    /// them (test mode: sample drinks in memory). The tutorial shows afterwards.
    func testDeleteAllDataSteps() {
        for cancelAt in 0...3 {
            openSettings("settingsData")
            let delete = app.buttons["deleteAllData"].firstMatch
            for _ in 0..<5 where !delete.isHittable { app.swipeUp() }
            delete.tap()
            XCTAssertTrue(app.otherElements["deleteStep0"].waitForExistence(timeout: 5) || app.buttons["deleteNext"].exists)
            for step in 0..<cancelAt {
                if step == 0 { attachScreenshot("delete-backup-offer") }
                app.buttons["deleteNext"].firstMatch.tap()
            }
            if cancelAt == 3 { attachScreenshot("delete-last-warning") }
            app.buttons["deleteCancelStep"].firstMatch.tap()
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "cancel at step \(cancelAt) goes back")
            assertAlive("cancel at step \(cancelAt)")
        }
        let delete = app.buttons["deleteAllData"].firstMatch
        delete.tap()
        for _ in 0..<3 { app.buttons["deleteNext"].firstMatch.tap() }
        app.buttons["deleteConfirm"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tutorialSkip"].waitForExistence(timeout: 5), "starts again like a new install")
        app.buttons["tutorialSkip"].tap()
        assertAlive("deleting all data")
    }

    /// CSV export opens the save dialog (Premium, unlocked for now).
    func testCSVExport() {
        openSettings("settingsData")
        let export = app.buttons["exportCSV"].firstMatch
        for _ in 0..<5 where !export.isHittable { app.swipeUp() }
        XCTAssertTrue(export.isEnabled)
        export.tap()
        sleep(2)
        attachScreenshot("csv-export")
        assertAlive("CSV export")
    }

    /// Premium (16 Dec 2026): the page must say it isn't a subscription; the tip jar opens.
    func testPremiumPageAndTipJar() {
        openSettings("settingsPremium")
        let footer = app.staticTexts["premiumNotSubscription"].firstMatch
        scrollTo(footer)
        XCTAssertTrue(footer.label.contains("not a subscription"), footer.label)
        attachScreenshot("premium")
        app.navigationBars.buttons.firstMatch.tap()
        openSettings("settingsAbout")
        let tipJar = app.buttons["aboutTipJar"].firstMatch
        scrollTo(tipJar)
        tipJar.tap()
        XCTAssertTrue(app.staticTexts["Tip jar"].firstMatch.waitForExistence(timeout: 3))
        attachScreenshot("tip-jar")
        assertAlive("Premium and tip jar")
    }

    /// Block 4 (16 Dec 2026): the background and app icon pickers open from Appearance.
    func testAppearanceLooks() {
        openSettings("settingsAppearance")
        let backgrounds = app.buttons["backgroundPicker"].firstMatch
        scrollTo(backgrounds)
        backgrounds.tap()
        XCTAssertTrue(app.staticTexts["Waves"].firstMatch.waitForExistence(timeout: 3))
        attachScreenshot("backgrounds")
        app.navigationBars.buttons.firstMatch.tap()
        let icons = app.buttons["appIconPicker"].firstMatch
        scrollTo(icons)
        icons.tap()
        XCTAssertTrue(app.staticTexts["SipSensei"].firstMatch.waitForExistence(timeout: 3))
        attachScreenshot("app-icons")
        assertAlive("Appearance looks")
    }
}
