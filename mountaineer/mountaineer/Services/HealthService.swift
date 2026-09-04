import Foundation
import Combine
import HealthKit

@MainActor
final class HealthService: ObservableObject {
    @Published private(set) var authorizationState: AuthorizationState = .notRequested

    enum AuthorizationState {
        case notRequested
        case requesting
        case authorized
        case unavailable
        case denied
    }

    private let healthStore = HKHealthStore()

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationState = .unavailable
            return
        }

        authorizationState = .requesting
        let workoutType = HKObjectType.workoutType()

        do {
            try await healthStore.requestAuthorization(toShare: [], read: [workoutType])
            authorizationState = .authorized
        } catch {
            authorizationState = .denied
        }
    }
}