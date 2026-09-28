import Foundation
import Combine
@preconcurrency import HealthKit

struct RecentActivitySummary {
    let workoutCount: Int
    let totalDuration: TimeInterval
    let lastWorkoutDate: Date?
    let lastWorkoutName: String?

    var totalMinutes: Int {
        Int(totalDuration / 60)
    }
}

struct WorkoutEntry: Identifiable {
    let id = UUID()
    let name: String
    let date: Date
    let duration: TimeInterval

    var durationMinutes: Int {
        Int(duration / 60)
    }
}

/// A heart-rate-recovery reading Apple Watch already took after a workout — the same quantity
/// the Readiness tab's Cardio Recovery Test measures by hand (drop in bpm one minute after
/// exertion), read from `HKQuantityTypeIdentifier.heartRateRecoveryOneMinute` instead.
struct HeartRateRecoverySample {
    let bpm: Double
    let date: Date
}

struct HealthActivitySummary {
    var stepCount: Double?
    var activeEnergyBurned: Double?
    var distanceMeters: Double?
    var flightsClimbed: Double?
    var restingHeartRate: Double?

    var distanceKilometers: Double? {
        distanceMeters.map { $0 / 1000 }
    }

    var hasAnyValue: Bool {
        stepCount != nil || activeEnergyBurned != nil || distanceMeters != nil || flightsClimbed != nil || restingHeartRate != nil
    }
}

@MainActor
final class HealthService: ObservableObject {
    @Published private(set) var authorizationState: AuthorizationState = .notRequested
    @Published private(set) var recentActivity: RecentActivitySummary?
    @Published private(set) var recentWorkouts: [WorkoutEntry] = []
    @Published private(set) var activitySummary: HealthActivitySummary?
    /// Longest single walking/hiking workout in the last 90 days — used as a proxy for
    /// "longest continuous training walk to date" in the endurance readiness check.
    @Published private(set) var longestWalkDuration: TimeInterval?
    /// The user's walking and hiking workouts from the last year that recorded both distance and
    /// ascent (Apple Watch does), used to personalize `DurationEstimator`.
    @Published private(set) var pastHikes: [PastHike] = []
    /// False until the first read of `pastHikes` has finished, so an estimate isn't saved from an
    /// empty list that only means "not loaded yet".
    @Published private(set) var pastHikesLoaded = false
    /// The most recent heart-rate-recovery reading from a workout in the last 30 days, if Apple
    /// Watch recorded one — read into the Cardio Recovery Test card in place of a manual entry
    /// when it's available. Older than that isn't trusted as a current fitness signal.
    @Published private(set) var latestHeartRateRecovery: HeartRateRecoverySample?

    enum AuthorizationState {
        case notRequested
        case requesting
        case authorized
        case unavailable
        case denied
    }

    private let healthStore = HKHealthStore()
    private let workoutType = HKObjectType.workoutType()

    private lazy var readTypes: Set<HKObjectType> = {
        var types: Set<HKObjectType> = [workoutType]
        let identifiers: [HKQuantityTypeIdentifier] = [
            .stepCount, .activeEnergyBurned, .distanceWalkingRunning, .flightsClimbed, .restingHeartRate,
            .heartRateRecoveryOneMinute
        ]
        for identifier in identifiers {
            if let type = HKQuantityType.quantityType(forIdentifier: identifier) {
                types.insert(type)
            }
        }
        return types
    }()

    init() {
        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationState = .unavailable
            return
        }

        // HealthKit hides granted vs. denied read access for privacy, but it does
        // still report `.notDetermined` accurately per type until that specific
        // type has been included in a `requestAuthorization` call the user acted
        // on. Check every type we read, not just one, so adding a new metric
        // later doesn't get silently skipped because an older type was already
        // answered.
        let hasUndeterminedType = readTypes.contains { healthStore.authorizationStatus(for: $0) == .notDetermined }
        authorizationState = hasUndeterminedType ? .notRequested : .authorized
    }

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationState = .unavailable
            return
        }

        authorizationState = .requesting

        do {
            try await healthStore.requestAuthorization(toShare: [], read: readTypes)
            authorizationState = .authorized
            await fetchRecentActivity()
        } catch {
            authorizationState = .denied
        }
    }

    func fetchRecentActivity() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            print("[HealthService] HealthKit is not available on this device/simulator.")
            return
        }

        for type in readTypes {
            let status = healthStore.authorizationStatus(for: type)
            print("[HealthService] authorizationStatus for \(type): \(status.rawValue) (0=notDetermined, 1=sharingDenied, 2=sharingAuthorized)")
        }

        let workouts = await fetchWorkouts()
        print("[HealthService] fetched \(workouts.count) workout(s) in the last 7 days")
        recentWorkouts = workouts.map {
            WorkoutEntry(name: Self.displayName(for: $0.workoutActivityType), date: $0.startDate, duration: $0.duration)
        }

        let totalDuration = workouts.reduce(0) { $0 + $1.duration }
        recentActivity = RecentActivitySummary(
            workoutCount: workouts.count,
            totalDuration: totalDuration,
            lastWorkoutDate: workouts.first?.startDate,
            lastWorkoutName: workouts.first.map { Self.displayName(for: $0.workoutActivityType) }
        )

        let steps = await fetchSum(.stepCount, unit: .count())
        let activeEnergy = await fetchSum(.activeEnergyBurned, unit: .kilocalorie())
        let distance = await fetchSum(.distanceWalkingRunning, unit: .meter())
        let flights = await fetchSum(.flightsClimbed, unit: .count())
        let restingHeartRate = await fetchMostRecentQuantity(
            .restingHeartRate,
            unit: HKUnit.count().unitDivided(by: .minute())
        )

        activitySummary = HealthActivitySummary(
            stepCount: steps,
            activeEnergyBurned: activeEnergy,
            distanceMeters: distance,
            flightsClimbed: flights,
            restingHeartRate: restingHeartRate
        )

        longestWalkDuration = await fetchLongestWalkDuration()
        pastHikes = await fetchPastHikes()
        pastHikesLoaded = true
        latestHeartRateRecovery = await fetchLatestHeartRateRecovery()
    }

    private func fetchLatestHeartRateRecovery(daysBack: Int = 30) async -> HeartRateRecoverySample? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: .heartRateRecoveryOneMinute) else {
            print("[HealthService] heartRateRecoveryOneMinute is not a valid quantity type on this OS version.")
            return nil
        }

        let start = Calendar.current.date(byAdding: .day, value: -daysBack, to: Date()) ?? Date()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        let sample: HKQuantitySample? = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: quantityType, predicate: predicate, limit: 1, sortDescriptors: [sortDescriptor]) { _, samples, error in
                if let error {
                    print("[HealthService] heart-rate-recovery query error: \(error.localizedDescription)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample])?.first)
            }
            healthStore.execute(query)
        }

        guard let sample else { return nil }
        let bpm = sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        return HeartRateRecoverySample(bpm: bpm, date: sample.startDate)
    }

    private func fetchPastHikes(daysBack: Int = 365) async -> [PastHike] {
        let start = Calendar.current.date(byAdding: .day, value: -daysBack, to: Date()) ?? Date()
        let datePredicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        let typePredicate = NSCompoundPredicate(orPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .walking),
            HKQuery.predicateForWorkouts(with: .hiking)
        ])
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, typePredicate])

        let workouts: [HKWorkout] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: workoutType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    print("[HealthService] past-hikes query error: \(error.localizedDescription)")
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }

        // A workout without recorded distance or ascent can't be compared with Naismith's Rule,
        // so it is left out rather than guessed at.
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        return workouts.compactMap { workout in
            guard let meters = workout.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter()),
                  let ascent = (workout.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()) else {
                return nil
            }
            return PastHike(date: workout.startDate, durationHours: workout.duration / 3600, distanceKilometers: meters / 1000, ascentMeters: ascent)
        }
    }

    private func fetchLongestWalkDuration(daysBack: Int = 90) async -> TimeInterval? {
        let start = Calendar.current.date(byAdding: .day, value: -daysBack, to: Date()) ?? Date()
        let datePredicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        let activityPredicate = HKQuery.predicateForWorkouts(with: .walking)
        let hikingPredicate = HKQuery.predicateForWorkouts(with: .hiking)
        let typePredicate = NSCompoundPredicate(orPredicateWithSubpredicates: [activityPredicate, hikingPredicate])
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, typePredicate])

        let workouts: [HKWorkout] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: workoutType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    print("[HealthService] longest-walk query error: \(error.localizedDescription)")
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }

        return workouts.map(\.duration).max()
    }

    private func fetchWorkouts() async -> [HKWorkout] {
        let predicate = Self.last7DaysPredicate()
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        return await withCheckedContinuation { (continuation: CheckedContinuation<[HKWorkout], Never>) in
            let query = HKSampleQuery(
                sampleType: workoutType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error {
                    print("[HealthService] workout query error: \(error.localizedDescription)")
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }
    }

    private func fetchSum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            print("[HealthService] \(identifier) is not a valid quantity type on this OS version.")
            return nil
        }
        let predicate = Self.last7DaysPredicate()

        let quantity: HKQuantity? = await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    print("[HealthService] \(identifier) sum query error: \(error.localizedDescription)")
                }
                continuation.resume(returning: statistics?.sumQuantity())
            }
            healthStore.execute(query)
        }

        let value = quantity?.doubleValue(for: unit)
        if let value {
            print("[HealthService] \(identifier) sum = \(value)")
        } else {
            print("[HealthService] \(identifier) sum = nil")
        }
        return value
    }

    private func fetchMostRecentQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            print("[HealthService] \(identifier) is not a valid quantity type on this OS version.")
            return nil
        }
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        let quantity: HKQuantity? = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: quantityType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error {
                    print("[HealthService] \(identifier) latest-sample query error: \(error.localizedDescription)")
                }
                let sample = (samples as? [HKQuantitySample])?.first
                continuation.resume(returning: sample?.quantity)
            }
            healthStore.execute(query)
        }

        return quantity?.doubleValue(for: unit)
    }

    private static func last7DaysPredicate() -> NSPredicate {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return HKQuery.predicateForSamples(withStart: sevenDaysAgo, end: Date(), options: .strictStartDate)
    }

    private static func displayName(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .hiking: return "Hiking"
        case .walking: return "Walking"
        case .running: return "Running"
        case .cycling: return "Cycling"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Strength training"
        case .yoga: return "Yoga"
        case .coreTraining: return "Core training"
        case .stairClimbing: return "Stair climbing"
        default: return "Workout"
        }
    }
}
