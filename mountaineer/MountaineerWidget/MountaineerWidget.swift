//
//  MountaineerWidget.swift
//  MountaineerWidget
//
//  Created by Pelangi Masita Wati on 07/09/26.
//

import AppIntents
import WidgetKit
import SwiftUI

struct NextHikeEntry: TimelineEntry {
    let date: Date
    /// nil when there's no upcoming hike (or the widget can't read the app's plans).
    let plan: HikePlan?
    /// Negative once the chosen hike's date has passed.
    let daysUntil: Int
    let style: HikeWidgetStyle
    /// True when the user pinned a specific hike rather than "next upcoming".
    let isPinned: Bool

    init(date: Date, plan: HikePlan?, daysUntil: Int, style: HikeWidgetStyle = .countdown, isPinned: Bool = false) {
        self.date = date
        self.plan = plan
        self.daysUntil = daysUntil
        self.style = style
        self.isPinned = isPinned
    }
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NextHikeEntry {
        NextHikeEntry(date: Date(), plan: .sample, daysUntil: 12)
    }

    func snapshot(for configuration: HikeWidgetConfigurationIntent, in context: Context) async -> NextHikeEntry {
        context.isPreview
            ? NextHikeEntry(date: Date(), plan: .sample, daysUntil: 12, style: configuration.style)
            : entry(at: Date(), plans: HikeStore.loadPlans(), configuration: configuration)
    }

    func timeline(for configuration: HikeWidgetConfigurationIntent, in context: Context) async -> Timeline<NextHikeEntry> {
        let now = Date()
        let calendar = Calendar.current
        let plans = HikeStore.loadPlans()

        // Days-until changes at midnight, so emit an entry now and one at each of the next
        // seven midnights; each picks its own upcoming hike, so a hike that passes rolls
        // over to the next one without waiting for the app to reload the timeline.
        let midnights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let entries = ([now] + midnights).map { entry(at: $0, plans: plans, configuration: configuration) }

        return Timeline(entries: entries, policy: .atEnd)
    }

    private func entry(at date: Date, plans: [HikePlan], configuration: HikeWidgetConfigurationIntent) -> NextHikeEntry {
        let style = configuration.style

        // A pinned hike stays on screen even after it passes; if it was deleted, fall back to next.
        if let pinnedID = configuration.hike?.id, let pinned = plans.first(where: { $0.id == pinnedID }) {
            return NextHikeEntry(date: date, plan: pinned, daysUntil: HikeStore.daysUntil(pinned.date, from: date), style: style, isPinned: true)
        }

        guard let plan = HikeStore.upcomingPlan(in: plans, now: date) else {
            return NextHikeEntry(date: date, plan: nil, daysUntil: 0, style: style)
        }
        return NextHikeEntry(date: date, plan: plan, daysUntil: HikeStore.daysUntil(plan.date, from: date), style: style)
    }
}

struct MountaineerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextHikeEntry

    var body: some View {
        if let plan = entry.plan {
            switch entry.style {
            case .countdown:
                countdown(plan)
            case .trailStats:
                trailStats(plan)
            case .packing:
                packing(plan)
            }
        } else {
            emptyState
        }
    }

    private var headerTitle: String { entry.isPinned ? "Hike" : "Next hike" }

    private func countdown(_ plan: HikePlan) -> some View {
        Group {
            if family == .systemMedium {
                HStack(alignment: .top, spacing: 16) {
                    summary(plan)
                    details(plan)
                }
            } else {
                summary(plan)
            }
        }
    }

    private func trailStats(_ plan: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(headerTitle, systemImage: "mountain.2.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Text(plan.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)

            details(plan, topPadding: 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func packing(_ plan: HikePlan) -> some View {
        let packed = plan.checklist.filter(\.isPacked).count
        let total = plan.checklist.count
        let remaining = plan.checklist.filter { !$0.isPacked }

        return VStack(alignment: .leading, spacing: 4) {
            Label(headerTitle, systemImage: "backpack.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Text(plan.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if total == 0 {
                Text("No checklist yet")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text("\(packed) of \(total) packed")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                ProgressView(value: Double(packed), total: Double(total))
                    .tint(Theme.accent)

                if family == .systemMedium, !remaining.isEmpty {
                    Text("Still to pack: " + remaining.prefix(3).map(\.title).joined(separator: ", "))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ plan: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(headerTitle, systemImage: "mountain.2.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Spacer(minLength: 0)

            Text(entry.daysUntil == 0 ? "Today" : entry.daysUntil < 0 ? "Done" : "\(entry.daysUntil)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            if entry.daysUntil > 0 {
                Text(entry.daysUntil == 1 ? "day to go" : "days to go")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            Text(plan.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .padding(.top, 4)

            Text(plan.formattedDate)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Each row only when the value is known: a freshly added hike has no length or gain yet.
    private func details(_ plan: HikePlan, topPadding: CGFloat = 18) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            detailRow(icon: "mappin.and.ellipse", text: plan.location)
            if plan.lengthKilometers > 0 {
                detailRow(icon: "point.topleft.down.curvedto.point.bottomright.up", text: plan.formattedLength)
            }
            if plan.elevationGain > 0 {
                detailRow(icon: "arrow.up.right", text: "\(plan.elevationGain) m gain")
            }
            if plan.heightMeters > 0 {
                detailRow(icon: "mountain.2.fill", text: plan.formattedHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, topPadding)
    }

    private func detailRow(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(2)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Next hike", systemImage: "mountain.2.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Spacer(minLength: 0)

            Text("No upcoming hike")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)

            Text("Add one in Mountaineer.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MountaineerWidget: Widget {
    let kind: String = "MountaineerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HikeWidgetConfigurationIntent.self, provider: Provider()) { entry in
            MountaineerWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Theme.heroTop, Theme.heroBottom], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Next Hike")
        .description("Your next planned hike, or one you pick, as a countdown, trail stats or packing progress.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    MountaineerWidget()
} timeline: {
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12)
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12, style: .trailStats, isPinned: true)
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12, style: .packing)
    NextHikeEntry(date: .now, plan: nil, daysUntil: 0)
}

#Preview(as: .systemMedium) {
    MountaineerWidget()
} timeline: {
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12)
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12, style: .packing)
}
