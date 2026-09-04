import Foundation

struct TrainingRecommendation: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let systemImage: String
    let tint: String
}

extension HikePlan {
    var trainingRecommendations: [TrainingRecommendation] {
        var recommendations = [
            TrainingRecommendation(
                title: "Build endurance",
                detail: "Complete 2-3 steady cardio sessions this week, keeping one day easy before the hike.",
                systemImage: "heart.fill",
                tint: "red"
            ),
            TrainingRecommendation(
                title: "Strengthen your legs",
                detail: "Use step-ups, squats, and lunges to prepare for approximately \(elevationGain) m of climbing.",
                systemImage: "figure.strengthtraining.traditional",
                tint: "orange"
            ),
            TrainingRecommendation(
                title: "Protect your recovery",
                detail: "Schedule mobility work and a rest day so your legs are fresh for the \(durationHours)-hour effort.",
                systemImage: "bed.double.fill",
                tint: "blue"
            )
        ]

        if elevationGain >= 1500 {
            recommendations.append(
                TrainingRecommendation(
                    title: "Practice climbing",
                    detail: "Add stairs or an incline walk to one session to rehearse sustained uphill movement.",
                    systemImage: "figure.walk.motion",
                    tint: "green"
                )
            )
        }

        return recommendations
    }
}