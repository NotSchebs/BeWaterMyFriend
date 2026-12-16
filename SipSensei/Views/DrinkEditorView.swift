import SwiftData
import SwiftUI

/// What the editor is creating or changing.
enum EditorMode: Identifiable {
    case newEntry
    case editEntry(DrinkEntry)
    case newPreset
    case editPreset(DrinkPreset)
    /// A new entry pre-filled from a barcode scan, shown for review.
    case scanned(DrinkDraft)
    /// A new entry pre-filled from one of the user's drinks (search).
    case prefilled(DrinkDraft)

    var id: String {
        switch self {
        case .newEntry: "newEntry"
        case .editEntry(let entry): "entry-\(entry.persistentModelID.hashValue)"
        case .newPreset: "newPreset"
        case .editPreset(let preset): "preset-\(preset.persistentModelID.hashValue)"
        case .scanned(let draft): "scan-\(draft.barcode ?? "")"
        case .prefilled(let draft): "prefilled-\(draft.name)-\(draft.volumeML)"
        }
    }

    var isPreset: Bool {
        switch self {
        case .newPreset, .editPreset: true
        default: false
        }
    }

    var isNew: Bool {
        switch self {
        case .newEntry, .newPreset, .scanned, .prefilled: true
        default: false
        }
    }
}

/// One form for entries and presets. Works on a `DrinkDraft` copy, so Cancel
/// discards everything and only Add / Save writes to the database.
struct DrinkEditorView: View {
    let mode: EditorMode

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: DrinkDraft
    private var volumeUnit: VolumeUnit { UnitStore.shared.unit }
    @State private var confirmDelete = false
    @State private var askQuickLog = false
    @State private var showCocktails = false
    @Query private var presets: [DrinkPreset]
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeBaseGoalDays) private var prestigeBase = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    /// Today and the days you can still log for, for the preview (no full history).
    @Query(filter: DrinkEditorView.recentFilter()) private var recentEntries: [DrinkEntry]
    /// Plays the gulp when the amount or type changes.
    @State private var reaction = 0

    @Query(filter: DrinkEditorView.recentGoalFilter()) private var recentGoals: [DayGoal]

    private static func recentGoalFilter() -> Predicate<DayGoal> {
        let calendar = Calendar.current
        let since = calendar.date(byAdding: .day, value: -(LogTimeLimit.daysBack + 1), to: calendar.startOfDay(for: .now)) ?? .now
        let key = DayGoals.key(for: since, calendar: calendar)
        return #Predicate { $0.dayKey >= key }
    }

    private static func recentFilter() -> Predicate<DrinkEntry> {
        let calendar = Calendar.current
        let since = calendar.date(byAdding: .day, value: -(LogTimeLimit.daysBack + 1), to: calendar.startOfDay(for: .now)) ?? .now
        return #Predicate { $0.timestamp >= since }
    }

    init(mode: EditorMode) {
        self.mode = mode
        switch mode {
        case .newEntry, .newPreset: _draft = State(initialValue: DrinkDraft())
        case .editEntry(let entry): _draft = State(initialValue: DrinkDraft(entry: entry))
        case .editPreset(let preset): _draft = State(initialValue: DrinkDraft(preset: preset))
        case .scanned(let scanned), .prefilled(let scanned): _draft = State(initialValue: scanned)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !mode.isPreset {
                    Section { preview }
                }

                if let note = draft.scanNote {
                    Section {
                        Label(note, systemImage: "barcode.viewfinder")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let code = draft.barcode, draft.fromOpenFoodFacts { ProductDataCredit(barcode: code) }
                    }
                }

                Section {
                    TextField("Name, e.g. Rivella Rot", text: $draft.name)
                    Picker("Type", selection: Binding<DrinkCategory?>(
                        get: { draft.needsType ? nil : draft.category },
                        set: { new in
                            guard let new else { return }
                            draft.category = new
                            draft.needsType = false
                        }
                    )) {
                        if draft.needsType {
                            Text("Choose…").tag(DrinkCategory?.none)
                        }
                        ForEach(DrinkCategory.allCases) { category in
                            Label {
                                Text(category.displayName)
                            } icon: {
                                CategoryIcon(category: category)
                            }
                            .tag(DrinkCategory?.some(category))
                        }
                    }
                    if draft.category.isPowderMix {
                        LabeledContent("Powder") {
                            HStack {
                                TextField("g", value: Binding(
                                    get: { draft.effectivePowderGrams },
                                    set: { draft.powderGrams = $0 }
                                ), format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                Text("g").foregroundStyle(.secondary)
                            }
                        }
                    }
                    LabeledContent(draft.category.isPowderMix ? "Mixed with" : "Amount") {
                        HStack {
                            // Typed in the chosen unit, stored in ml (`VolumeUnit.editedML`).
                            TextField(volumeUnit.symbol, value: Binding(
                                get: { volumeUnit.displayValue(draft.volumeML) },
                                set: { draft.volumeML = volumeUnit.editedML(old: draft.volumeML, typed: $0) }
                            ), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text(volumeUnit.symbol).foregroundStyle(.secondary)
                        }
                    }
                    // Premium money tracker (11 Nov 2026); water never needs a price.
                    if !PremiumAccess.isUnlocked(.stats) && ![.water, .sparklingWater].contains(draft.category) {
                        PremiumLink("Price (Premium)")
                    } else if ![.water, .sparklingWater].contains(draft.category) {
                        LabeledContent("Price") {
                            TextField("Optional", value: Binding(get: { draft.price }, set: { draft.price = $0.map { max($0, 0) } }),
                                      format: .currency(code: currency))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    if draft.category.usuallyHasCaffeine {
                        NutrientField(nutrient: .caffeine,
                                      value: $draft.nutrientsPer100ml[.caffeine],
                                      base: draft.nutrientBase,
                                      baseUnit: draft.category.isPowderMix ? "g" : "ml")
                            .accessibilityIdentifier("caffeineField")
                        if !draft.category.isPowderMix {
                            // Rough typical values per 100 ml (11 Nov): a tap fills the field.
                            Menu("Typical values (check the label)") {
                                ForEach(Self.typicalCaffeine.indices, id: \.self) { index in
                                    let drink = Self.typicalCaffeine[index]
                                    Button {
                                        draft.nutrientsPer100ml[.caffeine] = drink.mg
                                    } label: {
                                        Text(drink.name)
                                        Text("about \(Format.amount(drink.mg, unit: "mg")) per 100 ml")
                                    }
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                    if !mode.isPreset {
                        DatePicker("Time", selection: $draft.timestamp, in: timeRange)
                    }
                }

                hydrationSection

                if draft.category.isAlcoholic {
                    Section("Alcohol") {
                        LabeledContent("Alcohol by volume") {
                            HStack {
                                TextField("e.g. 5", value: $draft.alcoholPercent, format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                Text("%").foregroundStyle(.secondary)
                            }
                        }
                        if draft.category == .cocktail {
                            Button("Choose a cocktail (estimates)") { showCocktails = true }
                                .font(.subheadline)
                        } else {
                            // Rough typical strengths (18 Nov): a tap fills the field.
                            Menu("Typical values (estimates)") {
                                ForEach(Self.typicalAlcohol.indices, id: \.self) { index in
                                    let drink = Self.typicalAlcohol[index]
                                    Button {
                                        draft.alcoholPercent = drink.percent
                                    } label: {
                                        Text(drink.name)
                                        Text("about \((drink.percent / 100).formatted(.percent.precision(.fractionLength(0...1))))")
                                    }
                                }
                            }
                            .font(.subheadline)
                        }
                        let grams = DrinkMath.alcoholGrams(volumeML: draft.volumeML, alcoholPercent: draft.alcoholPercent)
                        if grams > 0 {
                            LabeledContent("Estimated",
                                           value: String(localized: "\(Format.amount(grams, unit: "g")) · \(Format.standardDrinks(DrinkMath.standardDrinks(alcoholGrams: grams))) std. drinks"))
                        }
                    }
                }

                nutrientSections

                if !mode.isNew {
                    Section {
                        Button(mode.isPreset ? "Delete preset" : "Delete drink", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .dojoBackground()
            .onChange(of: draft.category) { old, new in
                // Switching to a powder drink: start from a typical scoop and glass.
                if new.isPowderMix && !old.isPowderMix {
                    draft.powderGrams = draft.powderGrams ?? new.typicalPowderGrams
                    draft.volumeML = new.typicalLiquidML
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    // "Add" when logging a new drink, "Save" when changing something saved.
                    Button(mode.isNew && !mode.isPreset ? "Add" : "Save") { trySave() }
                        .disabled(!draft.isValid)
                }
            }
            .alert(QuickLogRules.isFull(presets) ? "Save \(trimmedName) for later?" : "Add \(trimmedName) to Quick log?",
                   isPresented: $askQuickLog) {
                Button(QuickLogRules.isFull(presets) ? "Save" : "Add to Quick log") { save(addToQuickLog: true) }
                Button("Not now", role: .cancel) { save(addToQuickLog: false) }
            } message: {
                QuickLogRules.isFull(presets)
                    ? Text("Your Quick log is full (\(QuickLogRules.maxItems) drinks). It will be in search and under All drink presets in the Quick log's edit mode, where you can swap it into the Quick log.")
                    : Text("Then it's one tap next time.")
            }
            .sheet(isPresented: $showCocktails) {
                CocktailPicker { draft.pick($0) }
            }
            .confirmationDialog(mode.isPreset ? "Delete this preset?" : "Delete this drink?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { delete() }
            }
        }
    }

    private var hydrationSection: some View {
        Section {
            Toggle("Automatic", isOn: Binding(
                get: { draft.hydrationPercent == nil },
                set: { draft.hydrationPercent = $0 ? nil : draft.automaticHydrationPercent }
            ))
            if let percent = draft.hydrationPercent {
                Slider(value: Binding(get: { percent }, set: { draft.hydrationPercent = $0 }),
                       in: 0...100, step: 5)
            }
            LabeledContent("Counts toward goal",
                           value: "\(Format.percent(draft.effectiveHydrationPercent / 100)) · \(Format.volume(DrinkMath.hydrationML(volumeML: draft.volumeML, percent: draft.effectiveHydrationPercent)))")
        } header: {
            InfoHeader("Water goal", info: draft.category.isAlcoholic
                 ? "Automatic counts the non-alcohol part of the drink (a 5 % beer counts 95 %). An estimate, not medical advice."
                 : "Automatic counts the whole drink. Lower it if you want this drink to count less.")
        }
    }

    @ViewBuilder
    private var nutrientSections: some View {
        // Caffeine is already up top for coffee, tea and the like; a group left
        // empty by that (the caffeine group) isn't shown.
        let shown = Nutrient.allCases.filter { !($0 == .caffeine && draft.category.usuallyHasCaffeine) }
        let groups = Nutrient.Group.allCases.filter { group in shown.contains { $0.group == group } }
        ForEach(groups, id: \.self) { group in
            Section {
                DisclosureGroup(group.title) {
                    ForEach(shown.filter { $0.group == group }) { nutrient in
                        NutrientField(nutrient: nutrient,
                                      value: $draft.nutrientsPer100ml[nutrient],
                                      base: draft.nutrientBase,
                                      baseUnit: draft.category.isPowderMix ? "g" : "ml")
                    }
                }
            } footer: {
                if group == groups.last {
                    HStack(spacing: 6) {
                        Text(draft.category.isPowderMix ? "Per 100 g powder." : "Per 100 ml.")
                        InfoButton(draft.category.isPowderMix
                             ? "Values per 100 g of powder, as on the package. Leave empty if unknown. All values are estimates."
                             : "Values per 100 ml. Leave empty if unknown. All values are estimates.")
                    }
                }
            }
        }
    }

    private static let typicalCaffeine: [(name: LocalizedStringKey, mg: Double)] = [
        ("Espresso", 210), ("Filter coffee", 40), ("Black tea", 20), ("Energy drink", 32), ("Cola", 10),
    ]

    private static let typicalAlcohol: [(name: LocalizedStringKey, percent: Double)] = [
        ("Beer", 5), ("Strong beer", 8), ("Wine", 12.5), ("Champagne / sparkling wine", 12), ("Spirits", 40),
    ]

    private var title: String {
        switch mode {
        case .newEntry: String(localized: "New drink")
        case .scanned: String(localized: "Scanned drink")
        case .prefilled: String(localized: "New drink")
        case .editEntry: String(localized: "Edit drink")
        case .newPreset: String(localized: "New preset")
        case .editPreset: String(localized: "Edit preset")
        }
    }

    /// The drop previews this drink live: the day's drop with this drink poured
    /// in (colour, fill, size), the mood it would cause at the drink's time, and
    /// where it gets you. It gulps whenever the amount or type changes.
    private var preview: some View {
        let editing: DrinkEntry? = if case .editEntry(let entry) = mode { entry } else { nil }
        let boundary = DayBoundary(dayEndMinutes: dayEndMinutes)
        let interval = boundary.interval(forLogicalDay: boundary.logicalDay(for: draft.timestamp))
        let dayGoal = DayGoals.make(rows: recentGoals, todayGoal: goalML, today: boundary.logicalDay(for: .now),
                                    calendar: boundary.calendar).goal(for: boundary.logicalDay(for: draft.timestamp))
        let others = recentEntries.filter { $0.persistentModelID != editing?.persistentModelID }
        let dayOthers = others.filter { interval.start <= $0.timestamp && $0.timestamp < interval.end }
        // No type yet: nothing is poured in, the drop can't know what it is.
        let drink = draft.needsType ? nil : draft.makeEntry()
        let before = CompanionLogic.moodState(entries: others, now: draft.timestamp).mood
        let after = CompanionLogic.moodState(entries: others + [drink].compactMap { $0 }, now: draft.timestamp).mood
        let belt = Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0))
        let ml = DrinkMath.hydrationML(volumeML: draft.volumeML, percent: draft.effectiveHydrationPercent)
        let progressBefore = dayGoal > 0 ? dayOthers.reduce(0) { $0 + $1.hydrationML } / dayGoal : 0
        let progressAfter = dayGoal > 0 && drink != nil ? progressBefore + ml / dayGoal : progressBefore
        return HStack(spacing: 10) {
            NinjaDrop(progress: progressAfter, belt: belt,
                      layers: CompanionLogic.fillLayers(entries: dayOthers + [drink].compactMap { $0 }, goalML: dayGoal),
                      mood: after, prestige: prestigeLevel, reaction: reaction)
                .frame(width: 52, height: 68)
                .padding(.leading, 4)
                .padding(.trailing, 16)
            SpeechBubble(text: draft.needsType
                         ? String(localized: "What kind of drink is it? Choose a type and I'll show you.")
                         : Self.previewText(before: before, after: after, ml: ml,
                                            progressBefore: progressBefore, progressAfter: progressAfter))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .onChange(of: draft.volumeML) { reaction += 1 }
        .onChange(of: draft.category) { reaction += 1 }
    }

    /// With `progressBefore`/`progressAfter` (share of the goal) it also says
    /// where this drink gets you, or that it reaches the goal.
    static func previewText(before: CompanionMood, after: CompanionMood, ml: Double,
                            progressBefore: Double? = nil, progressAfter: Double? = nil) -> String {
        guard after != before else {
            guard ml > 0 else { return String(localized: "This won't count toward your goal.") }
            if let progressBefore, let progressAfter {
                if progressBefore < 1 && progressAfter >= 1 { return String(localized: "This gets us to the goal! Oss!") }
                if progressAfter < 1 { return String(localized: "+\(Format.volume(ml)). We'd be at \(Format.percent(progressAfter)).") }
            }
            return String(localized: "This adds \(Format.volume(ml)) toward your goal.")
        }
        switch after {
        case .drunk: return String(localized: "Whoa, this would make me properly drunk. Maybe a water first?")
        case .tipsy: return String(localized: "This will make me a bit tipsy.")
        case .hyper: return String(localized: "Caffeine! This will make me hyper.")
        case .strong: return String(localized: "Protein! Time to flex.")
        case .charged: return String(localized: "Electrolytes! I'll be fully charged.")
        case .calm: return String(localized: "This adds \(Format.volume(ml)) toward your goal.")
        }
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespaces) }

    /// Drinks can be logged for today and the two days before, not earlier.
    private var timeRange: ClosedRange<Date> {
        let existing: Date? = if case .editEntry(let entry) = mode { entry.timestamp } else { nil }
        return LogTimeLimit.range(now: .now, boundary: DayBoundary(dayEndMinutes: dayEndMinutes), existing: existing)
    }

    /// New drinks that aren't saved yet: ask whether to add them to the Quick log.
    private func trySave() {
        let isNewDrink: Bool = switch mode {
        case .newEntry, .scanned, .prefilled: true
        default: false
        }
        let known = QuickLogRules.existingPreset(barcode: draft.barcode, name: draft.name,
                                                 category: draft.category, in: presets)
        if isNewDrink && known == nil {
            askQuickLog = true
        } else {
            save(addToQuickLog: false)
        }
    }

    private func save(addToQuickLog: Bool) {
        let full = QuickLogRules.isFull(presets)
        switch mode {
        case .newEntry, .prefilled:
            context.insert(draft.makeEntry())
            if addToQuickLog {
                let preset = draft.makePreset(sortOrder: presets.count)
                preset.isInQuickLog = !full
                context.insert(preset)
            }
        case .editEntry(let entry):
            draft.apply(to: entry)
        case .newPreset:
            let preset = draft.makePreset(sortOrder: presets.count)
            preset.isInQuickLog = !full
            context.insert(preset)
        case .editPreset(let preset):
            draft.apply(to: preset)
        case .scanned:
            context.insert(draft.makeEntry())
            // Always remember scans (corrections are reused for the barcode);
            // only shown in the Quick log if the user said so.
            rememberScannedPreset(showInQuickLog: addToQuickLog && !full)
        }
        try? context.save()
        dismiss()
    }

    /// Updates the preset with this barcode, or creates one, so the user's
    /// corrections are used the next time this product is scanned.
    private func rememberScannedPreset(showInQuickLog: Bool) {
        guard let barcode = draft.barcode else { return }
        let code: String? = barcode
        let existing = try? context.fetch(FetchDescriptor<DrinkPreset>(predicate: #Predicate { $0.barcode == code })).first
        if let existing {
            draft.apply(to: existing)
        } else {
            let preset = draft.makePreset(sortOrder: presets.count)
            preset.isInQuickLog = showInQuickLog
            context.insert(preset)
        }
    }

    private func delete() {
        switch mode {
        case .editEntry(let entry): EntryActions.delete([entry], in: context)
        case .editPreset(let preset):
            context.delete(preset)
            try? context.save()
        default: break
        }
        dismiss()
    }
}

/// Input for one nutrient per 100 ml, showing the total for the current amount.
struct NutrientField: View {
    let nutrient: Nutrient
    @Binding var value: Double?
    /// ml of drink, or g of powder for powder drinks.
    let base: Double
    let baseUnit: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(nutrient.displayName)
                if let total = DrinkMath.scale(value, toVolumeML: base) {
                    Text("\(Format.amount(total, unit: nutrient.unit)) in \(baseUnit == "ml" ? Format.volume(base) : Format.amount(base, unit: baseUnit))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            TextField("–", value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text(nutrient.unit)
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
        }
    }
}

#Preview {
    DrinkEditorView(mode: .newEntry)
        .modelContainer(PreviewData.container)
}

/// A category's symbol in its drink colour, also inside menus: iOS draws menu
/// icons in one colour unless the image already carries its colour, so the
/// symbol is pre-coloured (`.alwaysOriginal`) with the palette's icon colour.
struct CategoryIcon: View {
    var category: DrinkCategory
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let color = UIColor(category.tint.iconColor)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        if let image = UIImage(systemName: category.symbolName)?.withTintColor(color, renderingMode: .alwaysOriginal) {
            Image(uiImage: image)
        } else {
            Image(systemName: category.symbolName)
        }
    }
}

/// Searchable list of typical cocktails; a tap fills the editor and closes.
private struct CocktailPicker: View {
    let onPick: (Cocktail) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var shown: [Cocktail] {
        // "Cocktail (general)" and the mocktail stay visible, for drinks the search doesn't find.
        search.isEmpty ? Cocktail.all
            : Cocktail.named.filter { $0.name.localizedStandardContains(search) } + [.general, .mocktail]
    }

    var body: some View {
        NavigationStack {
            List(shown, id: \.self) { cocktail in
                Button {
                    onPick(cocktail)
                    dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(cocktail.name)
                        let grams = DrinkMath.alcoholGrams(volumeML: cocktail.volumeML, alcoholPercent: cocktail.alcoholPercent)
                        Group {
                            if grams > 0 {
                                Text("\(Format.volume(cocktail.volumeML)) · about \(Format.standardDrinks(DrinkMath.standardDrinks(alcoholGrams: grams))) std. drinks")
                            } else {
                                Text("\(Format.volume(cocktail.volumeML)) · alcohol-free")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .tint(.primary)
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search cocktails")
            .dojoBackground()
            .navigationTitle("Cocktails (estimates)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
