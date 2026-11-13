import XCTest
@testable import SipSensei

final class TypesettingTests: XCTestCase {
    private let nb = "\u{00A0}"

    func testOneLetterWordStaysWithTheNextWord() {
        XCTAssertEqual(Typesetting.tidy("a problem I actually had: I wanted a free tracker today"),
                       "a\(nb)problem I\(nb)actually had: I\(nb)wanted a\(nb)free tracker\(nb)today")
    }

    func testShortLastWordsStayTogether() {
        XCTAssertEqual(Typesetting.tidy("More than halfway. Keep flowing."), "More than halfway. Keep\(nb)flowing.")
    }

    func testUpToThreeShortLastWordsStayTogether() {
        XCTAssertEqual(Typesetting.tidy("What if I get a new phone or delete the app?"),
                       "What if I\(nb)get a\(nb)new phone or delete\(nb)the\(nb)app?")
    }

    func testShortHyphenatedWordsDontBreak() {
        XCTAssertEqual(Typesetting.tidy("Stats cards. Long-press to arrange them"),
                       "Stats cards. Long\u{2011}press to\(nb)arrange\(nb)them")
        XCTAssertEqual(Typesetting.tidy("Brazilian Jiu-Jitsu fighter here"), "Brazilian Jiu\u{2011}Jitsu fighter\(nb)here")
        XCTAssertEqual(Typesetting.tidy("Wasser-Trinkgewohnheiten"), "Wasser-Trinkgewohnheiten")
        XCTAssertEqual(Typesetting.tidy("- a list dash"), "- a\(nb)list\(nb)dash")
    }

    func testLongLastWordsMayStillBreak() {
        let text = "Clear graphs and honest observations matter"
        XCTAssertEqual(Typesetting.tidy("Clear graphs and honest observations matter"), text)
    }

    func testEachLineOnItsOwn() {
        XCTAssertEqual(Typesetting.tidy("Well done.\nYou made it"), "Well\(nb)done.\nYou\(nb)made\(nb)it")
    }

    func testLeavesShortAndEmptyTextAlone() {
        XCTAssertEqual(Typesetting.tidy(""), "")
        XCTAssertEqual(Typesetting.tidy("Water"), "Water")
    }

    func testDigitsAreNotGlued() {
        XCTAssertEqual(Typesetting.tidy("Drink 2 more glasses of water please"), "Drink 2 more glasses of\(nb)water\(nb)please")
    }
}
