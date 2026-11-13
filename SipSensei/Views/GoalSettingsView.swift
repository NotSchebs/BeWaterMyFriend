import SwiftUI

/// Daily goal: set by hand, or suggested from weight, workouts and weather,
/// with the calculation shown line by line.
struct GoalSection: View {
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @AppStorage(SettingsKey.goalMode) private var goalMode = "manual"
    @AppStorage(SettingsKey.temperatureUnit) private var unitRaw = TemperatureUnit.celsius.rawValue
    @AppStorage(SettingsKey.paceNotes) private var paceNotes = true
    private var service = GoalService.shared

    var body: some View {
        goalSection
        if goalMode == "suggested" {
            GoalInputsSections()
        }
    }

    private var goalSection: some View {
        Section {
            Picker("Goal", selection: $goalMode) {
                Text("Manual").tag("manual")
                Text("Suggested").tag("suggested")
            }
            .pickerStyle(.segmented)

            if goalMode == "manual" {
                Stepper(value: volumeBinding($goalML, mlStep: 250), in: volumeStepperRange(500...GoalCalculator.maximumManualML), step: UnitStore.shared.unit.step(forML: 250)) {
                    StackedValue("Daily water goal", value: Format.volume(goalML))
                }
            } else {
                LabeledContent("Today's goal") {
                    HStack(spacing: 8) {
                        if service.isUpdating { ProgressView() }
                        Text(Format.volume(goalML)).bold()
                    }
                }
                // The calculation and its numbers live one level deeper.
                NavigationLink("How today's goal is calculated") {
                    Form {
                        if let b = service.breakdown {
                            Section {
                                GoalBreakdownRows(breakdown: b, rules: GoalService.rules(),
                                                  unit: TemperatureUnit(rawValue: unitRaw) ?? .celsius,
                                                  weightFromHealth: service.weightIsFromHealth)
                            }
                        }
                        Section {
                            NavigationLink("Adjust the formula") {
                                GoalRulesView()
                            }
                        }
                    }
                    .dojoBackground()
                    .navigationTitle("Today's goal")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .accessibilityIdentifier("goalCalculationLink")
            }
            Toggle("Drinking pace notes", isOn: $paceNotes)
                .accessibilityIdentifier("paceNotesToggle")
        } header: {
            InfoHeader("Daily water goal", info: "Pace notes: the drop mentions it calmly when you drink more than \(Format.volume(HydrationPace.fastLimitML)) within an hour, or far past your goal.")
        } footer: {
            Text("Estimate, change it any time.")
        }
        .onChange(of: goalMode) { _, mode in
            guard mode == "suggested" else { return }
            Task {
                await HealthReader.shared.requestReadAccess(weight: true, workouts: true)
                await service.refresh(refreshWeather: true)
            }
        }
    }
}

/// What today's suggested goal is built from, on the Goal page itself (13 Nov):
/// weight, workouts and weather with today's values. The fine-tuning stays in
/// `GoalRulesView`.
struct GoalInputsSections: View {
    @AppStorage(SettingsKey.weightFromHealth) private var weightFromHealth = true
    @AppStorage(SettingsKey.manualWeightKg) private var manualWeight = 70.0
    @AppStorage(SettingsKey.useWorkouts) private var useWorkouts = true
    @AppStorage(SettingsKey.useWeather) private var useWeather = false
    @AppStorage(SettingsKey.temperatureUnit) private var unitRaw = TemperatureUnit.celsius.rawValue
    @State private var locationDenied = false
    @FocusState private var typingWeight: Bool
    private var service = GoalService.shared

    private var unit: TemperatureUnit { TemperatureUnit(rawValue: unitRaw) ?? .celsius }

    var body: some View {
        let b = service.breakdown
        Section {
            Toggle("Weight from Apple Health", isOn: $weightFromHealth)
            if weightFromHealth && service.weightIsFromHealth, let b {
                LabeledContent("Body weight", value: Format.amount(b.weightKg, unit: "kg"))
            } else {
                LabeledContent("Body weight") {
                    HStack(spacing: 4) {
                        // Kept within GoalSetup.weightRange, like the tutorial's field.
                        TextField("kg", value: Binding(get: { manualWeight },
                                                       set: { GoalSetup.enterWeight($0) }),
                                  format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad)
                            .focused($typingWeight)
                            // The number pad has no return key, and this page may not scroll.
                            .toolbar {
                                ToolbarItemGroup(placement: .keyboard) {
                                    Spacer()
                                    Button("Done") { typingWeight = false }
                                }
                            }
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 80)
                            .accessibilityLabel("Body weight in kg")
                        Text(verbatim: "kg").foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Body weight")
        } footer: {
            if weightFromHealth && !service.weightIsFromHealth {
                Text("No weight in Apple Health yet, so this one is used.")
            }
        }

        Section {
            Toggle("Add workouts from Apple Health", isOn: $useWorkouts)
            if useWorkouts, let b {
                StackedValue("Today (\(Int(b.workoutMinutes.rounded())) min)", value: "+ \(Format.volume(b.workoutML))")
            }
        } header: {
            Text("Workouts")
        }

        Section {
            Toggle("Adjust for weather", isOn: $useWeather)
            if locationDenied {
                Text("Location is turned off for SipSensei. You can allow it in the iPhone's Settings app.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                OpenIPhoneSettingsLink()
            }
            if useWeather {
                if let b, let temp = b.maxTempC {
                    StackedValue("Today (max \(unit.format(temp)))", value: "+ \(Format.volume(b.heatML + b.coldML))")
                    WeatherCredit()
                } else if !locationDenied {
                    Text("No temperature yet. It's loaded when you're online.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Weather")
        }

        Section {
            NavigationLink("Adjust the formula") { GoalRulesView() }
        } footer: {
            Text("Water per kg, extras per workout hour and per degree.")
        }
        .onChange(of: useWeather) { _, on in
            Task {
                await GoalService.shared.refresh(refreshWeather: true)
                // After the refresh: it waits for the answer to the location question.
                locationDenied = on && WeatherService.shared.isDenied
            }
        }
        .onAppear { locationDenied = useWeather && WeatherService.shared.isDenied }
        .onChange(of: [weightFromHealth, useWorkouts]) {
            Task { await GoalService.shared.refresh() }
        }
        // Once typing ends, not per digit: "82" would first save 8 (raised to 30).
        .onChange(of: typingWeight) { _, typing in
            if !typing { Task { await GoalService.shared.refresh() } }
        }
    }
}

/// The calculation, one line per part.
struct GoalBreakdownRows: View {
    var breakdown: GoalBreakdown
    var rules: GoalRules
    var unit: TemperatureUnit
    var weightFromHealth: Bool

    var body: some View {
        let b = breakdown
        row("Body weight \(Format.amount(b.weightKg, unit: "kg"))\(weightFromHealth ? " (Health)" : "") × \(Int(rules.mlPerKg)) ml/kg",
            Format.volume(b.totalWaterML))
        row("From food (about \(Int((rules.foodShare * 100).rounded())) %)", "− \(Format.volume(b.fromFoodML))")
        if b.workoutML > 0 {
            row("Workouts today (\(Int(b.workoutMinutes.rounded())) min)", "+ \(Format.volume(b.workoutML))")
        }
        if let temp = b.maxTempC {
            if b.heatML > 0 {
                row("Hot day (max \(unit.format(temp)))", "+ \(Format.volume(b.heatML))")
            } else if b.coldML > 0 {
                row("Cold day (max \(unit.format(temp)))", "+ \(Format.volume(b.coldML))")
            } else {
                row("Weather (max \(unit.format(temp)))", "+ \(Format.volume(0))")
            }
            WeatherCredit()
        }
        if b.overlapML > 0 {
            row("Heat and workout overlap", "− \(Format.volume(b.overlapML))")
        }
        if b.isCapped {
            row("Limit (\(Format.volume(GoalCalculator.maximumSuggestedML)) at most)", "− \(Format.volume(b.capML))")
            Text("Capped at \(Format.volume(GoalCalculator.maximumSuggestedML)). On very long or hot days, drink to thirst and add some salt.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        LabeledContent {
            Text(value).monospacedDigit()
        } label: {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// Every number of the formula, adjustable, with sources.
struct GoalRulesView: View {
    @AppStorage(SettingsKey.weightFromHealth) private var weightFromHealth = true
    @AppStorage(SettingsKey.manualWeightKg) private var manualWeight = 70.0
    @AppStorage(SettingsKey.goalMlPerKg) private var mlPerKg = GoalRules().mlPerKg
    @AppStorage(SettingsKey.workoutMlPerHour) private var workoutMlPerHour = GoalRules().workoutMLPerHour
    @AppStorage(SettingsKey.heatThresholdC) private var heatThreshold = GoalRules().heatThresholdC
    @AppStorage(SettingsKey.heatExtraML) private var heatExtra = GoalRules().heatExtraML
    @AppStorage(SettingsKey.heatMaxExtraML) private var heatMaxExtra = GoalRules().heatMaxExtraML
    @AppStorage(SettingsKey.coldThresholdC) private var coldThreshold = GoalRules().coldThresholdC
    @AppStorage(SettingsKey.coldExtraML) private var coldExtra = GoalRules().coldExtraML
    @AppStorage(SettingsKey.temperatureUnit) private var unitRaw = TemperatureUnit.celsius.rawValue

    private var unit: TemperatureUnit { TemperatureUnit(rawValue: unitRaw) ?? .celsius }

    var body: some View {
        Form {
            Section {
                Stepper(value: $mlPerKg, in: 25...50, step: 1) {
                    StackedValue("Water per kg", value: "\(Int(mlPerKg)) ml")
                }
            } header: {
                InfoHeader("Body weight", info: weightFromHealth
                    ? "Uses your latest weight in Apple Health, so the goal follows your weight. If there is none, \(Format.amount(manualWeight, unit: "kg")) is used. About 20 % of water comes from food, so the app takes that part off."
                    : "About 20 % of water comes from food, so the app takes that part off.")
            }

            Section {
                Stepper(value: volumeBinding($workoutMlPerHour, mlStep: 250), in: volumeStepperRange(250...1000), step: UnitStore.shared.unit.step(forML: 250)) {
                    StackedValue("Extra for the 1st hour", value: Format.volume(workoutMlPerHour))
                }
            } header: {
                InfoHeader("Workouts", info: "People typically sweat \(Format.volume(500)) to \(Format.volume(2000)) per hour of exercise, more in heat. Long sessions count less per hour (75 % for hours 2–3, then 50 %) and add at most \(Format.volume(GoalRules().workoutCapML)): meals bring back part of the loss, and drinking far more than you sweat isn't healthy.")
            }

            Section {
                Stepper(value: temperature($heatThreshold), in: unit.fromCelsius(20)...unit.fromCelsius(40), step: 1) {
                    StackedValue("Hot from", value: unit.format(heatThreshold))
                }
                Stepper(value: volumeBinding($heatExtra, mlStep: 50), in: volumeStepperRange(0...1500), step: UnitStore.shared.unit.step(forML: 50)) {
                    StackedValue("Extra from \(unit.format(heatThreshold))", value: Format.volume(heatExtra))
                }
                Stepper(value: volumeBinding($heatMaxExtra, mlStep: 50), in: volumeStepperRange(0...2000), step: UnitStore.shared.unit.step(forML: 50)) {
                    StackedValue("Extra at \(unit.format(GoalRules().heatMaxC))+", value: Format.volume(heatMaxExtra))
                }
                Stepper(value: temperature($coldThreshold), in: unit.fromCelsius(-15)...unit.fromCelsius(10), step: 1) {
                    StackedValue("Cold up to", value: unit.format(coldThreshold))
                }
                Stepper(value: volumeBinding($coldExtra, mlStep: 250), in: volumeStepperRange(0...1000), step: UnitStore.shared.unit.step(forML: 250)) {
                    StackedValue("Extra on cold days", value: Format.volume(coldExtra))
                }
            } header: {
                InfoHeader("Weather", info: "Uses today's highest temperature where you are (approximate location, from Open-Meteo). On hot days the extra rises evenly with the temperature, up to \(unit.format(GoalRules().heatMaxC)). With a workout on a hot day, the larger extra counts fully and the smaller one half. Cold also counts: the body makes more urine and you feel less thirsty.")
            }

            Section("Sources") {
                Text("EFSA Panel on Dietetic Products, Nutrition and Allergies (2010). Scientific Opinion on Dietary Reference Values for water. EFSA Journal 8(3):1459. About 20–30 % of water comes from food.")
                Text("Mallett LJ et al. (2021). Total water intake by kilogram of body weight. Nutrition & Dietetics 78(5):496–505. Median for adults: 35.5 ml/kg (food and drinks). This is what people drink, not a minimum requirement.")
                Text("Casa DJ et al. National Athletic Trainers' Association position statement: fluid replacement for the physically active. Sweat losses 0.5 to over 2.5 l per hour; don't drink more than you sweat; drink to thirst on long days and add some salt.")
                Text("Orysiak J et al. (2025). Hydration of Workers in Thermal Environments—Practical Recommendation. Nutrients 18(1):64. In heat: 150–250 ml every 15–20 minutes while working (NIOSH/OSHA); drinks needed from about 25 °C outdoors or below 10 °C.")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .dojoBackground()
        .navigationTitle("Goal formula")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: [mlPerKg, workoutMlPerHour, heatThreshold, heatExtra, heatMaxExtra, coldThreshold, coldExtra]) {
            Task { await GoalService.shared.refresh() }
        }
    }

    /// Shows and edits a °C value in the chosen unit.
    private func temperature(_ celsius: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { unit.fromCelsius(celsius.wrappedValue).rounded() },
            set: { celsius.wrappedValue = unit.toCelsius($0) }
        )
    }
}

/// A stepper over a value stored in ml, shown in the chosen unit (fl oz values snap
/// to whole steps; see `VolumeUnit.stepperValue`).
func volumeBinding(_ ml: Binding<Double>, mlStep: Double) -> Binding<Double> {
    let unit = UnitStore.shared.unit
    return Binding(
        get: { unit.stepperValue(ml.wrappedValue, step: unit.step(forML: mlStep)) },
        set: { ml.wrappedValue = unit.toML($0) }
    )
}

func volumeStepperRange(_ ml: ClosedRange<Double>) -> ClosedRange<Double> {
    let unit = UnitStore.shared.unit
    return unit.fromML(ml.lowerBound).rounded()...unit.fromML(ml.upperBound).rounded()
}
