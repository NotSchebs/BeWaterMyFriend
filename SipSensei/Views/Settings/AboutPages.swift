import SwiftUI

/// Settings › About (6 Nov 2026): story, how the goal works, privacy, credits,
/// contact, version and what's new. Each topic is a short sub-screen.
enum AboutInfo {
    /// Placeholder until there's a real address.
    static let contactEmail = "feedback@example.com"

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(short) (\(build))"
    }

    // Attribution links. Open-Meteo (CC BY 4.0) asks for "Weather data by Open-Meteo.com"
    // next to every place its data is shown; Open Food Facts (ODbL) asks for the licence
    // and a link to openfoodfacts.org or the product page. Checked 6 Nov 2026 on
    // open-meteo.com/en/licence and world.openfoodfacts.org/terms-of-use.
    static let openMeteo = URL(string: "https://open-meteo.com/")!
    static let ccBy4 = URL(string: "https://creativecommons.org/licenses/by/4.0/")!
    static let openFoodFacts = URL(string: "https://openfoodfacts.org")!
    static let odbl = URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!
    static let dbcl = URL(string: "https://opendatacommons.org/licenses/dbcl/1-0/")!

    static func productPage(barcode: String) -> URL? {
        URL(string: "https://world.openfoodfacts.org/product/\(barcode)")
    }
}

/// "Weather data by Open-Meteo.com", required next to any weather value.
struct WeatherCredit: View {
    var font: Font = .caption

    var body: some View {
        Link("Weather data by Open-Meteo.com", destination: AboutInfo.openMeteo)
            .font(font)
    }
}

/// Open Food Facts credit for one scanned product: licence and product page.
struct ProductDataCredit: View {
    var barcode: String

    var body: some View {
        if let url = AboutInfo.productPage(barcode: barcode) {
            Link(destination: url) {
                Text("Product data: Open Food Facts (ODbL)") + Text(verbatim: " ↗")
            }
            .font(.caption)
        }
    }
}

// MARK: Story

struct AboutStoryView: View {
    var body: some View {
        SettingsPage("The story") {
            Section {
                Text(tidy: "SipSensei started as a university project in which we were asked to build an app with the help of AI. It turned into the answer to a problem I actually had: I wanted a free water tracker where I choose the features I like, and no paywall stands between me and what I want.")
                Text(tidy: "The first spark was Bruce Lee's famous “be water” idea. For legal reasons the quote isn't in the app, but the dojo stayed. As a Brazilian Jiu-Jitsu practitioner, I used the belt system for progression.")
                Text(tidy: "And as a data science student, I love tracking my health, my training and what I drink: water, but also caffeine and alcohol. Clear graphs and honest health data matter to me, and that's what SipSensei is built around.")
            }
        }
    }
}

// MARK: How the goal works

struct AboutGoalView: View {
    private let rules = GoalRules()

    var body: some View {
        SettingsPage("How your goal works") {
            Section {
                Text(tidy: "Adults take in about \(Int(rules.mlPerKg)) ml of water per kg of body weight a day, from food and drinks together. About a fifth comes from food, so the app takes that part off.")
                Text(tidy: "Workouts add \(Format.volume(rules.workoutMLPerHour)) for the first hour and less for each hour after. Hot days add \(Format.volume(rules.heatExtraML)) to \(Format.volume(rules.heatMaxExtraML)), cold days \(Format.volume(rules.coldExtraML)).")
                Text(tidy: "The extras stop at \(Format.volume(rules.extrasCapML)) and the goal at \(Format.volume(GoalCalculator.maximumSuggestedML)). On long or hot days, drink to thirst and add a little salt.")
            } footer: {
                Text(tidy: "Your own numbers: Settings › Goal › How today's goal is calculated. A manual goal skips all of this.")
            }
            Section("Sources") {
                source("EFSA Panel on Dietetic Products, Nutrition and Allergies (2010). Scientific Opinion on Dietary Reference Values for water. EFSA Journal 8(3):1459.")
                source("Mallett LJ et al. (2021). Total water intake by kilogram of body weight. Nutrition & Dietetics 78(5):496–505.")
                source("Casa DJ et al. National Athletic Trainers' Association position statement: fluid replacement for the physically active.")
                source("Orysiak J et al. (2025). Hydration of Workers in Thermal Environments—Practical Recommendation. Nutrients 18(1):64.")
            }
            Section {
                Label("Estimates, not medical advice.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Citations stay as published, in every language.
    private func source(_ text: String) -> some View {
        Text(verbatim: text).font(.footnote)
    }
}

// MARK: Privacy

struct AboutPrivacyView: View {
    var body: some View {
        SettingsPage("Privacy") {
            Section {
                Label("Your drinks stay on your iPhone. There's no account and no server.", systemImage: "iphone")
                Label("No tracking, no ads, no analytics.", systemImage: "eye.slash")
                Label("Apple Health, the weather and barcode scans are off until you turn them on.", systemImage: "switch.2")
            } footer: {
                Text(tidy: "To look things up, only a barcode (for scanning) and a location rounded to about 1 km (for the weather) leave your iPhone. Backups go only where you save them.")
            }
        }
    }
}

// MARK: Credits

struct AboutCreditsView: View {
    var body: some View {
        SettingsPage("Credits") {
            Section {
                Text(tidy: "Barcode scans use Open Food Facts, a free database made by volunteers.")
                Link(destination: AboutInfo.openFoodFacts) { Text(verbatim: "openfoodfacts.org") }
                Link(destination: AboutInfo.odbl) { Text(verbatim: "Open Database License (ODbL)") }
                Link(destination: AboutInfo.dbcl) { Text(verbatim: "Database Contents License (DbCL)") }
            } header: {
                Text(verbatim: "Open Food Facts")
            } footer: {
                Text(tidy: "Product data © Open Food Facts contributors, available under the ODbL; individual contents under the DbCL.")
            }
            Section {
                WeatherCredit(font: .body)
                Link(destination: AboutInfo.ccBy4) { Text(verbatim: "Creative Commons Attribution 4.0 (CC BY 4.0)") }
            } header: {
                Text(verbatim: "Open-Meteo")
            } footer: {
                Text(tidy: "The app uses only today's highest temperature from the forecast.")
            }
            Section("Lao Tzu, Tao Te Ching, chapter 8") {
                Text("English translation by Stephen Mitchell (1988).")
                // English-only hand-in: add back with German: Text("German translation by Richard Wilhelm (1911).")
            }
        }
    }
}

// MARK: What's new

struct AboutWhatsNewView: View {
    /// Newest first. Updated at the end of every batch, with the version number (CLAUDE.md).
    private let versions: [(number: String, items: [LocalizedStringResource])] = [
        ("1.11", [
            "The Apple Watch app now also installs on older watches, from watchOS 10.",
        ]),
        ("1.10", [
            "The watch face corner shows today's % with a blue arc that fills up as you drink.",
        ]),
        ("1.9", [
            "The app icon starts on the white belt in dark and tinted mode too.",
        ]),
        ("1.8", [
            "SipSensei on Apple Watch: today's ring with the drop, and your three starred drinks one tap away, with a short Undo.",
            "Watch faces: a ring with today's %, a rectangle with the drop, and a corner gauge.",
            "Drinks logged on the watch are saved by your iPhone, the same way as from a widget.",
        ]),
        ("1.7", [
            "If Premium ends (a trial or a refund), Premium colours and app icons switch back to the normal ones. Your choice is kept and returns once Premium is back.",
        ]),
        ("1.6", [
            "Monthly reports: one page per finished month, in Settings › Stats › Monthly reports. Premium.",
            "Share a report as an image or a PDF, with or without alcohol and money.",
            "With Premium, a short note tells you when a new month's report is ready.",
        ]),
        ("1.5", [
            "Two new Premium widgets: This week (water each day with your goal) and Caffeine (now, at bedtime and your latest coffee), also on the Lock Screen.",
            "The SipSensei widget stays free.",
        ]),
        ("1.4", [
            "Alcohol: tap \"Weekly limit, streaks and cost\" on the Alcohol card.",
            "Set an optional weekly limit in standard drinks and see your current alcohol-free streak. Free.",
            "Premium: your longest streak, alcohol-free days per week, the cost per month and when you drink.",
        ]),
        ("1.3", [
            "Caffeine: tap \"Latest coffee, past days and sleep\" on the Caffeine card.",
            "See the latest time for a coffee that still leaves little caffeine at bedtime, also on Caffeine today. Free.",
            "Premium: the caffeine curve of earlier days, caffeine before short nights (with sleep from Apple Health) and how late your last coffee is each week.",
        ]),
        ("1.2", [
            "Money (Premium): tap \"By month, budget and this year\" on the Money card for a year of spending, each drink type, cost per day and your most expensive habit.",
            "Set an optional monthly budget. It only shows on that page: no reminders.",
            "Premium cards now carry a small gold seal.",
        ]),
        ("1.1", [
            "Challenges: pick one rule for 7 or 30 days, like no caffeine after 15:00 or nothing spent on drinks. A missed day never ends it.",
            "The challenge shows on Stats and as a small line under the drop on Today.",
            "Keep a 30-day challenge on most days for a stamp in the Dojo.",
        ]),
        ("1.0", [
            "New app icon: a white belt, like every beginner. The black-belt icon now has the classic red ends.",
            "Two new icons to earn: 1st–5th Dan and 6th–10th Dan.",
            "The app icon follows your iPhone's dark and tinted Home Screen. The Dark icon is replaced by a new Light icon (Premium).",
            "Widgets look right on tinted and clear Home Screens.",
            "The app is smaller: the icons take less than half the space.",
        ]),
        ("0.9", [
            "Stats: tap the dates to jump to any week, month or year.",
            "Looking at a past period? \"Back to now\" brings you back. Leaving Stats or the app also returns to now.",
        ]),
        ("0.8", [
            "With the hat and the forehead plate on, the plate's ends now hang behind the drop.",
            "The Golden Dragon background is softer in dark mode, so the text on it is easier to read.",
        ]),
        ("0.7", [
            "New looks in Settings › Appearance. Streaks unlock 12 zodiac backgrounds, from the rat at 3 days to the dragon at a year, and they stay once earned.",
            "Each belt you reach unlocks an app icon in its colour.",
            "Premium looks for later: straw hat, forehead plate, orb, bamboo stick, Sakura and Golden Dragon backgrounds, three palettes and three app icons. Free for now.",
            "Something hidden waits for the most loyal ninjas.",
        ]),
        ("0.6", [
            "Stats: go back to earlier weeks and months with ‹ ›, all the way to your first drink.",
            "Stats has a Year view: one bar per month, compared with last year.",
        ]),
        ("0.5", [
            "Premium is ready for later: long-term stats and extras as a one-time purchase, never a subscription. Everything stays free for now.",
            "Training & weather, CSV export and sharing a card are free for good.",
            "A tip jar in About. Your first tip gives the drop a coffee cup.",
        ]),
        ("0.4", [
            "Importing a backup keeps the palettes you made since, and the one you're using.",
            "Damaged backups are refused before anything changes, and a backup from a newer version asks you to update first.",
        ]),
        ("0.3", [
            "Typical alcohol values for beer, wine and spirits.",
            "Pick a classic cocktail to fill in its glass and alcohol, or a mocktail. Estimates.",
            "Caffeine today now reaches zero.",
        ]),
        ("0.2", [
            "Stats rebuilt: 12 cards, including Habits, Routine, Caffeine today and Sleep & drinking.",
            "Month view: the last 30 days or the calendar month.",
            "Caffeine: choose how fast it wears off, and set your bedtime or use sleep from Apple Health.",
            "Prices on drinks and a Money card (Premium).",
            "Electrolytes: powder or tablet, and ready-to-drink sports drinks.",
            "The Goal page shows your weight, workouts and weather at a glance.",
            "New Units & day page, now with °C or °F.",
            "Info bubbles and longer texts read more cleanly.",
            "The tutorial asks for your weight if Apple Health has none, and offers automatic backups.",
            "Faster logging, even with many drinks.",
        ]),
        ("0.1", [
            "Stats: 26 cards to choose from. Long-press to arrange them.",
            "A short tutorial for new installs, with a suggested goal.",
            "Settings: delete all data, export as CSV, start of week, haptics.",
            "Automatic backups to a folder you choose.",
            "Widgets on the Home Screen and Lock Screen.",
            // English-only hand-in: add back with the languages: "Now in German, Swiss German, French and Spanish.",
        ]),
    ]

    var body: some View {
        SettingsPage("What's new") {
            ForEach(versions, id: \.number) { version in
                Section {
                    ForEach(version.items.indices, id: \.self) { index in
                        Label { Text(tidy: version.items[index]) } icon: { Image(systemName: "sparkle") }
                    }
                } header: {
                    Text("Version \(version.number)")
                } footer: {
                    if version.number == versions.first?.number {
                        Text("This app: \(AboutInfo.version)")
                    }
                }
            }
        }
    }
}
