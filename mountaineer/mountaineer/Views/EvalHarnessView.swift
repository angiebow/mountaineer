#if DEBUG
import SwiftUI
import FoundationModels

/// A debug-only screen to run `ReviewEvalCorpus` and `MemoryEvalCorpus` against a live
/// on-device model, for the CFP evaluation ("Pre-Execution Review and Selective Memory for
/// On-Device Tool-Calling Agents"). Wired into `ContentView` behind `#if DEBUG` — this
/// entire file, and the tab that shows it, are compiled out of release builds, so it never
/// reaches the App Store.
///
/// Must be run on a real device with Apple Intelligence enabled; `EvalHarness.modelAvailability`
/// reports whether that's currently true and the corpus runs are disabled otherwise.
struct EvalHarnessView: View {
    // Owns its own services rather than sharing an instance with another tab — matching
    // how HikesView/TrainingView/HikeNavigationView each construct their own
    // HealthService/LocationService already.
    @StateObject private var healthService: HealthService
    @StateObject private var locationService: LocationService
    @StateObject private var harness: EvalHarness
    @State private var selectedArm: EvalArm = .treatment

    init() {
        let health = HealthService()
        let location = LocationService()
        _healthService = StateObject(wrappedValue: health)
        _locationService = StateObject(wrappedValue: location)
        _harness = StateObject(wrappedValue: EvalHarness(healthService: health, locationService: location))
    }

    var body: some View {
        NavigationStack {
            List {
                availabilitySection
                reviewSection
                memorySection
                exportSection
            }
            .navigationTitle("Eval Harness")
        }
    }

    private var availabilitySection: some View {
        Section("Model availability") {
            switch harness.modelAvailability {
            case .available:
                Label("Available", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .unavailable(let reason):
                Label("Unavailable: \(String(describing: reason))", systemImage: "xmark.circle.fill").foregroundStyle(.red)
            }
            if let statusMessage = harness.statusMessage {
                Text(statusMessage).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var reviewSection: some View {
        Section("Pre-Execution Review (\(ReviewEvalCorpus.scenarios.count) scenarios)") {
            Picker("Arm", selection: $selectedArm) {
                Text("Baseline").tag(EvalArm.baseline)
                Text("Treatment").tag(EvalArm.treatment)
            }
            .pickerStyle(.segmented)

            Button("Run corpus") {
                Task { await harness.runReviewCorpus(arm: selectedArm) }
            }
            .disabled(harness.isRunning)

            ForEach(harness.reviewResults) { result in
                HStack {
                    Image(systemName: iconName(forPassRate: result.passRate))
                        .foregroundStyle(color(forPassRate: result.passRate))
                    VStack(alignment: .leading) {
                        Text(result.scenarioID).font(.subheadline)
                        Text("\(result.matchedCount)/\(result.runs) matched \(result.expectedVerdict.rawValue) · \(result.mismatchedCount) wrong verdict · \(result.neverCalledCount) never called · \(result.erroredCount) errored")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        // This is the number that should actually differ between a Baseline
                        // and a Treatment run of the same scenario — the counts above run
                        // through the same gate logic regardless of arm (see
                        // ReviewEvalRunResult's doc comment).
                        Text("Concern surfaced to user: \(result.concernSurfacedCount)/\(result.runs)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var memorySection: some View {
        Section("Selective Memory (\(MemoryEvalCorpus.scenarios.count) scenarios)") {
            Button("Run corpus") {
                Task { await harness.runMemoryCorpus() }
            }
            .disabled(harness.isRunning)

            ForEach(harness.memoryResults) { result in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: iconName(forPassRate: result.passRate))
                            .foregroundStyle(color(forPassRate: result.passRate))
                        Text(result.scenarioID).font(.subheadline)
                        Spacer()
                        Text("\(result.passedCount)/\(result.runs)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let latest = result.latestOutcome, !latest.missingFacts.isEmpty {
                        Text("Latest run missing: \(latest.missingFacts.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let latest = result.latestOutcome {
                        Text(latest.response)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(3)
                    }
                }
            }
        }
    }

    private var exportSection: some View {
        Section("Export") {
            Button("Export logged tool-review results (JSON)") {
                harness.exportLoggedResults()
            }

            Button("Generate Markdown report") {
                harness.exportMarkdownReport()
            }
            .disabled(harness.reviewResults.isEmpty && harness.memoryResults.isEmpty)

            if let reportFileURL = harness.reportFileURL {
                ShareLink(item: reportFileURL) {
                    Label("Share report", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    // Pass rate thresholds are for at-a-glance color only, not a grading claim: 1.0 is
    // "consistently correct across every run," 0.0 is "consistently wrong," and anything
    // between is exactly the "varies between runs" case worth flagging in the writeup —
    // shown as orange rather than a false green/red binary.
    private func iconName(forPassRate rate: Double) -> String {
        switch rate {
        case 1.0: return "checkmark.circle.fill"
        case 0.0: return "xmark.circle.fill"
        default: return "questionmark.circle.fill"
        }
    }

    private func color(forPassRate rate: Double) -> Color {
        switch rate {
        case 1.0: return .green
        case 0.0: return .red
        default: return .orange
        }
    }
}
#endif
