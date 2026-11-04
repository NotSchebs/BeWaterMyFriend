import Foundation

/// The user's choices for the suggested goal. All values are adjustable estimates.
///
/// Since 4 Nov 2026 extras taper and are capped, because the goal counts drinks
/// over the whole day and much of a long session's loss comes back with meals
/// (NATA position statement, Casa et al.). Drinking far more than you sweat is
/// what NATA and Houston Methodist warn about.
nonisolated struct GoalRules: Equatable, Sendable {
    /// Total water (food + drinks) per kg of body weight. Default: the median
    /// for adults in Mallett et al. 2021 (35.5 ml/kg), rounded.
    var mlPerKg = 35.0
    /// Share of total water that comes from food. EFSA (2010) assumes 20–30 %;
    /// the app tracks drinks only, so this part is taken off.
    var foodShare = 0.2
    /// Extra for the first hour of workouts (adjustable 250–1000 ml).
    var workoutMLPerHour = 500.0
    /// Hours 2–3 count 75 %, every hour after that 50 %.
    var taperShare = 0.75
    var lateShare = 0.5
    /// The workout extra never goes above this.
    var workoutCapML = 2000.0
    /// From this maximum temperature, hot days add `heatExtraML`…
    var heatThresholdC = 28.0
    var heatExtraML = 250.0
    /// …rising evenly to `heatMaxExtraML` at `heatMaxC` and above.
    var heatMaxC = 38.0
    var heatMaxExtraML = 750.0
    /// Today's maximum temperature at or below this adds `coldExtraML`
    /// (cold makes you pee more and feel less thirsty).
    var coldThresholdC = 3.0
    var coldExtraML = 250.0
    /// All extras together (workouts, heat, cold) never add more than this.
    var extrasCapML = 2500.0
}

/// What the suggested goal is made of, so the app can show the calculation.
nonisolated struct GoalBreakdown: Codable, Equatable, Sendable {
    var weightKg: Double
    /// Total water need from body weight (food + drinks).
    var totalWaterML: Double
    /// Part of that expected from food.
    var fromFoodML: Double
    var baseML: Double { totalWaterML - fromFoodML }
    var workoutMinutes: Double
    /// Workout extra after the taper, before the overlap with heat.
    var workoutML: Double
    /// Today's maximum temperature, if weather is used.
    var maxTempC: Double?
    /// Heat extra before the overlap with workouts.
    var heatML: Double
    var coldML: Double
    /// Rounded to 50 ml.
    var goalML: Double
    /// Taken off because heat and workouts overlap: half of the smaller one.
    var overlapML: Double = 0
    /// Taken off by the limits (+2.5 l extras, 4.5 l in total).
    var capML: Double = 0

    var isCapped: Bool { capML > 0 }
    /// What each extra adds after the overlap.
    var countedWorkoutML: Double { workoutML >= heatML ? workoutML : workoutML - overlapML }
    var countedHeatML: Double { workoutML >= heatML ? heatML - overlapML : heatML }
}

extension GoalBreakdown {
    private enum CodingKeys: String, CodingKey {
        case weightKg, totalWaterML, fromFoodML, workoutMinutes, workoutML, maxTempC, heatML, coldML, goalML, overlapML, capML
    }

    /// Breakdowns saved before 4 Nov have no overlap or cap.
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(weightKg: try c.decode(Double.self, forKey: .weightKg),
                  totalWaterML: try c.decode(Double.self, forKey: .totalWaterML),
                  fromFoodML: try c.decode(Double.self, forKey: .fromFoodML),
                  workoutMinutes: try c.decode(Double.self, forKey: .workoutMinutes),
                  workoutML: try c.decode(Double.self, forKey: .workoutML),
                  maxTempC: try c.decodeIfPresent(Double.self, forKey: .maxTempC),
                  heatML: try c.decode(Double.self, forKey: .heatML),
                  coldML: try c.decode(Double.self, forKey: .coldML),
                  goalML: try c.decode(Double.self, forKey: .goalML),
                  overlapML: try c.decodeIfPresent(Double.self, forKey: .overlapML) ?? 0,
                  capML: try c.decodeIfPresent(Double.self, forKey: .capML) ?? 0)
    }
}

nonisolated enum GoalCalculator {
    /// Goals are kept within a sensible range, whatever the inputs.
    static let minimumGoalML = 1000.0
    /// The suggested goal never goes above this (4 Nov 2026).
    static let maximumSuggestedML = 4500.0
    /// A goal set by hand can go a little higher.
    static let maximumManualML = 5000.0

    static func breakdown(weightKg: Double, workoutMinutes: Double, maxTempC: Double?,
                          rules: GoalRules) -> GoalBreakdown {
        let weight = max(weightKg, 0)
        let total = weight * rules.mlPerKg
        let food = total * min(max(rules.foodShare, 0), 0.9)
        let workout = workoutExtra(minutes: workoutMinutes, rules: rules)
        var heat = 0.0, cold = 0.0
        if let temp = maxTempC {
            heat = heatExtra(at: temp, rules: rules)
            if temp <= rules.coldThresholdC { cold = rules.coldExtraML }
        }
        // Heat raises sweat during exercise, but a hot day's extra already covers
        // part of that: the larger one counts fully, the smaller one half.
        let overlap = min(workout, heat) / 2
        let extras = workout + heat - overlap + cold
        let cappedExtras = min(extras, rules.extrasCapML)
        let raw = total - food + cappedExtras
        let rounded = (raw / 50).rounded() * 50
        let goal = suggestedGoal(fromRaw: raw)
        // Measured before rounding, so the breakdown lines add up to the goal.
        let cap = (extras - cappedExtras) + (goal == maximumSuggestedML ? max(raw - maximumSuggestedML, 0) : 0)
        return GoalBreakdown(weightKg: weight, totalWaterML: total, fromFoodML: food, workoutMinutes: max(workoutMinutes, 0),
                             workoutML: workout, maxTempC: maxTempC, heatML: heat, coldML: cold, goalML: goal,
                             overlapML: overlap, capML: cap)
    }

    /// Rounded to 50 ml and kept between the minimum and the suggestion's maximum.
    static func suggestedGoal(fromRaw raw: Double) -> Double {
        min(max((raw / 50).rounded() * 50, minimumGoalML), maximumSuggestedML)
    }

    /// Full rate for the 1st hour, `taperShare` for hours 2–3, `lateShare` after
    /// that; never more than `workoutCapML`.
    static func workoutExtra(minutes: Double, rules: GoalRules) -> Double {
        let hours = max(minutes, 0) / 60
        let first = min(hours, 1)
        let middle = min(max(hours - 1, 0), 2)
        let late = max(hours - 3, 0)
        let extra = rules.workoutMLPerHour * (first + middle * rules.taperShare + late * rules.lateShare)
        return min(extra, rules.workoutCapML)
    }

    /// 0 below the threshold; from `heatExtraML` at the threshold rising evenly
    /// to `heatMaxExtraML` at `heatMaxC`; capped there. Rounded to 50 ml.
    static func heatExtra(at temp: Double, rules: GoalRules) -> Double {
        guard temp >= rules.heatThresholdC else { return 0 }
        let span = rules.heatMaxC - rules.heatThresholdC
        let share = span > 0 ? min((temp - rules.heatThresholdC) / span, 1) : 1
        let extra = rules.heatExtraML + share * max(rules.heatMaxExtraML - rules.heatExtraML, 0)
        return (extra / 50).rounded() * 50
    }
}

/// Celsius / Fahrenheit for showing and entering temperatures. Stored in °C.
nonisolated enum TemperatureUnit: String, CaseIterable, Identifiable, Sendable {
    case celsius, fahrenheit

    var id: String { rawValue }
    var symbol: String { self == .celsius ? "°C" : "°F" }

    func fromCelsius(_ c: Double) -> Double { self == .celsius ? c : c * 9 / 5 + 32 }
    func toCelsius(_ value: Double) -> Double { self == .celsius ? value : (value - 32) * 5 / 9 }

    func format(_ celsius: Double) -> String {
        "\(Int(fromCelsius(celsius).rounded())) \(symbol)"
    }
}
