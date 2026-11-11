import Foundation
import HealthKit

/// Reads body weight and today's workouts from Apple Health for the suggested goal.
/// Read-only; HealthKit never tells an app whether reading was allowed, so
/// "no data" and "not allowed" look the same (both return nil / 0).
///
/// Apple documentation this relies on:
/// - https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/bodymass
/// - https://developer.apple.com/documentation/healthkit/hkobjecttype/workouttype()
/// - https://developer.apple.com/documentation/healthkit/hksamplequerydescriptor
/// - https://developer.apple.com/documentation/healthkit/hkquery/predicateforsamples(withstart:end:options:)
/// Sleep (11 Nov 2026, only when the user turns on "Use sleep from Health"):
/// - https://developer.apple.com/documentation/healthkit/hkcategorytypeidentifier/sleepanalysis
/// - https://developer.apple.com/documentation/healthkit/hkcategoryvaluesleepanalysis/allasleepvalues
/// - https://developer.apple.com/documentation/healthkit/hksamplequerydescriptor/predicate/categorysample(type:predicate:)
@MainActor
final class HealthReader {
    static let shared = HealthReader()

    private let store = HKHealthStore()
    private let bodyMass = HKQuantityType(.bodyMass)
    private let workouts = HKObjectType.workoutType()
    private let sleep = HKCategoryType(.sleepAnalysis)

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestReadAccess(weight: Bool, workouts readWorkouts: Bool) async {
        guard isAvailable else { return }
        var types: Set<HKObjectType> = []
        if weight { types.insert(bodyMass) }
        if readWorkouts { types.insert(workouts) }
        guard !types.isEmpty else { return }
        try? await store.requestAuthorization(toShare: [], read: types)
    }

    func requestSleepAccess() async {
        guard isAvailable else { return }
        try? await store.requestAuthorization(toShare: [], read: [sleep])
    }

    /// Times asleep (any stage, every source) in the interval; `Sleep.nights` merges
    /// them. Empty when not allowed or nothing recorded.
    func asleepIntervals(in interval: DateInterval) async -> [DateInterval] {
        guard isAvailable else { return [] }
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleep, predicate: HKQuery.predicateForSamples(withStart: interval.start, end: interval.end))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let found = (try? await descriptor.result(for: store)) ?? []
        return found.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }

    /// The most recent weight in kg, or nil.
    func latestWeightKg() async -> Double? {
        guard isAvailable else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: bodyMass)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        guard let sample = try? await descriptor.result(for: store).first else { return nil }
        return sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }

    /// Total workout minutes within the interval (e.g. today's logical day).
    func workoutMinutes(in interval: DateInterval) async -> Double {
        guard isAvailable else { return 0 }
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: []
        )
        let found = (try? await descriptor.result(for: store)) ?? []
        return found.reduce(0) { $0 + $1.duration } / 60
    }
}
