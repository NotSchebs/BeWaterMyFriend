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

    /// Long press → edit mode (without logging), drag, remove, add, Done.
    func testQuickLogEditMode() {
        let water = app.buttons["Log Glass of water, 250 ml"].firstMatch
        for _ in 0..<4 where !water.isHittable { app.swipeUp() }
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        water.press(forDuration: 1.0)

        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 3), "Long press should open the edit mode")
        XCTAssertFalse(app.staticTexts["Undo"].exists, "A long press must not log the drink")
        XCTAssertFalse(app.buttons["Undo"].exists, "A long press must not log the drink")

        // Drag the first tile onto the third: its position must change.
        let first = app.otherElements["quickLogEdit-Glass of water"]
        let third = app.otherElements["quickLogEdit-Espresso"]
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        let startX = first.frame.minX
        first.press(forDuration: 0.8, thenDragTo: third)
        sleep(1)
        XCTAssertNotEqual(first.frame.minX, startX, "Dragging should move the tile")

        // Remove one.
        let remove = app.buttons["Remove Herbal tea from the Quick log"]
        if remove.exists {
            remove.tap()
            sleep(1)
            XCTAssertFalse(app.otherElements["quickLogEdit-Herbal tea"].exists)
        }

        // "+" lists drinks not in the Quick log; tapping one brings it back.
        let add = app.buttons["Add a drink to the Quick log"]
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        add.tap()
        let herbal = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Herbal tea'")).firstMatch
        XCTAssertTrue(herbal.waitForExistence(timeout: 5), "A removed drink should be offered again")
        herbal.tap()
        XCTAssertTrue(app.otherElements["quickLogEdit-Herbal tea"].waitForExistence(timeout: 5))

        done.tap()
        XCTAssertTrue(water.waitForExistence(timeout: 3), "Done should end the edit mode")
        assertAlive("editing the Quick log")
    }

    /// Congratulations, then the quote line by line, ending with "Be water, my friend."
    func testBlackBeltQuote() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UITestBlackBelt"]
        app.launch()
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "The black belt screen should appear")
        XCTAssertTrue(app.staticTexts["New belt!"].exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["Black belt is just the beginning"].waitForExistence(timeout: 5))
        let quote = app.staticTexts.containing(NSPredicate(format: "label ENDSWITH 'Be water, my friend.'")).firstMatch
        XCTAssertTrue(quote.waitForExistence(timeout: 10), "Should fade over to the quote on its own")
        XCTAssertTrue(app.staticTexts["— Bruce Lee"].exists)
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

    /// Everything in the Quick log edit mode, many times, as fast as a person could.
    func testQuickLogEditModeStress() {
        let water = app.buttons["Log Glass of water, 250 ml"].firstMatch
        for _ in 0..<4 where !water.isHittable { app.swipeUp() }
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        for round in 0..<3 {
            water.press(forDuration: 0.8)
            let done = app.buttons["Done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 3), "Round \(round)")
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
            XCTAssertTrue(app.otherElements["quickLogEdit-Beer"].waitForExistence(timeout: 5))
            done.tap()
            sleep(1)
        }
        // Leaving the tab during editing ends it cleanly.
        water.press(forDuration: 0.8)
        tab("Stats")
        tab("Today")
        XCTAssertTrue(app.buttons["Add drink"].firstMatch.waitForExistence(timeout: 3))
        assertAlive("stressing the Quick log")
    }

    /// Stars in the preset list (Quick log edit mode): numbered, a fourth needs a choice,
    /// removing moves others up.
    func testStarsInPresets() {
        tab("Today")
        let quickWater = app.buttons["Log Glass of water, 250 ml"].firstMatch
        for _ in 0..<4 where !quickWater.isHittable { app.swipeUp() }
        XCTAssertTrue(quickWater.waitForExistence(timeout: 5))
        quickWater.press(forDuration: 1.0)
        let presetsLink = app.buttons["All drink presets"].firstMatch
        XCTAssertTrue(presetsLink.waitForExistence(timeout: 5))
        XCTAssertTrue(presetsLink.isHittable, "Must be reachable: the page doesn't scroll in edit mode")
        presetsLink.tap()
        // The tiles behind the sheet have the same star labels.
        let list = app.collectionViews["presetList"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let starCoffee = list.buttons["Star Coffee for the widgets"]
        XCTAssertFalse(starCoffee.exists, "All three are taken at the start, so it's a menu")
        let replace = list.buttons["Star Coffee instead of another drink"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        let first = list.buttons["Glass of water, star 1. Change"]
        XCTAssertTrue(first.exists)
        first.tap()
        let removeStar = app.buttons["Remove star"]
        XCTAssertTrue(removeStar.waitForExistence(timeout: 3))
        removeStar.tap()
        XCTAssertTrue(list.buttons["Bottle of water, star 1. Change"].waitForExistence(timeout: 3), "Others move up")
        XCTAssertTrue(starCoffee.waitForExistence(timeout: 3), "A number is free now, so one tap stars it")
        starCoffee.tap()
        XCTAssertTrue(list.buttons["Coffee, star 3. Change"].waitForExistence(timeout: 3))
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

    /// Drink colours: choose a preset, make a copy, delete it again.
    func testDrinkColours() {
        tab("Settings")
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drink colours'")).firstMatch
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        link.tap()
        let garden = app.staticTexts["Garden"].firstMatch
        XCTAssertTrue(garden.waitForExistence(timeout: 5))
        garden.tap()
        app.buttons["New palette from Garden"].firstMatch.tap()
        let mine = app.staticTexts["My Garden"].firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        mine.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["The original look"].waitForExistence(timeout: 5))
        XCTAssertFalse(mine.exists)
    }

    /// Very large text: a swipe on a tile scrolls the page (the grid may not fit), holding drags.
    func testQuickLogEditModeWithLargeText() {
        app.terminate()
        app.launchArguments = ["-UITestMode", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        let water = app.buttons["Log Glass of water, 250 ml"].firstMatch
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
}
