import SwiftUI

/// Answers shown in the FAQ (and reused elsewhere, e.g. the standard-drink info).
enum FAQ {
    static let standardDrink = String(localized: "One standard drink is 10 g of pure alcohol (the WHO's measure). A 330 ml beer with 5 % is about 1.3, a 150 ml glass of wine with 12 % about 1.4, a 40 ml shot with 40 % about 1.3. Apple Health uses the same unit.")

    static let items: [(question: String, answer: String)] = [
        (String(localized: "How is my goal calculated?"),
         String(localized: "Manual: you set it. Suggested: your weight × 35 ml per kg, minus about 20 % from food, plus extra for today's workouts (500 ml for the first hour, less for each hour after) and for hot or cold days. Heat and workouts overlap, so the smaller one counts half. The suggestion stays at 4.5 l or less; on very long or hot days, drink to thirst and add some salt. Settings › Daily water goal shows the calculation; every number can be changed under \"Adjust the formula\". All values are estimates, not medical advice.")),
        (String(localized: "Can you drink too much water?"),
         String(localized: "Yes, though it's rare. Drinking much more than you lose, especially plain water during long exercise, can dilute the salt in your blood (hyponatremia). Signs include headache, nausea, confusion and cramps. Your body handles about a litre an hour: drink steadily and to thirst, and on long or hot days add a little salt. If you feel unwell, get medical help. The drop mentions it calmly when you drink a lot quickly; turn this off in Settings › Daily water goal. General information, not medical advice.")),
        (String(localized: "Why does a beer count less than water?"),
         String(localized: "Each drink counts with a percentage toward your water goal. Automatic: non-alcoholic drinks count fully, alcoholic drinks count their non-alcohol part (a 5 % beer counts 95 %). You can set your own percentage per drink or preset.")),
        (String(localized: "What does \"std. drinks\" mean?"), standardDrink),
        (String(localized: "How do belts work?"),
         String(localized: "Every day you reach your goal is a goal day. Belts go from white to black, then ten Dan ranks. Earned ranks are never lost. After the 10th Dan you can choose to start again with a prestige seal.")),
        (String(localized: "How far back can I log a drink?"),
         String(localized: "Today and the two days before. Older days can't be filled in, so goal days and belts stay fair.")),
        (String(localized: "What goes into the Quick log?"),
         String(localized: "Up to 12 drinks for one-tap logging. New drinks ask whether to add them. In the Quick log's edit mode (long press), All drink presets lets you choose which ones show up; all others are still found with search when you tap +.")),
        (String(localized: "I tapped a drink by accident."),
         String(localized: "Tap Undo in the message that appears, or swipe the drink left under \"Today's drinks\" to delete it. Apple Health is updated too.")),
        (String(localized: "What's written to Apple Health?"),
         String(localized: "Water (with each drink's percentage), caffeine, alcohol and known nutrients, after the delay you chose. Edits and deletes are updated in Health. The app only changes entries it wrote itself.")),
        (String(localized: "What if I get a new phone or delete the app?"),
         String(localized: "Your drinks are stored only on this phone. Use Settings › Backup to export a file (for example to Files or iCloud Drive) and import it on the new phone. Deleting the app deletes its data; entries already in Apple Health stay there.")),
        (String(localized: "Is my data shared?"),
         String(localized: "No account, no server. Data stays on your phone and, if you allow it, in Apple Health. Only a barcode (for scanning) and a location rounded to about 1 km (for the weather, if turned on) are sent to look things up.")),
    ]
}

struct FAQView: View {
    var body: some View {
        List {
            ForEach(FAQ.items, id: \.question) { item in
                DisclosureGroup {
                    Text(Typesetting.tidy(item.answer))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } label: {
                    Text(Typesetting.tidy(item.question))
                }
            }
        }
        .dojoBackground()
        .navigationTitle("FAQ")
    }
}
