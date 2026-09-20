//
//  MountaineerWidget.swift
//  MountaineerWidget
//
//  Created by Pelangi Masita Wati on 07/09/26.
//

import WidgetKit
import SwiftUI

struct NextHikeEntry: TimelineEntry {
    let date: Date
    /// nil when there's no upcoming hike (or the widget can't read the app's plans).
    let plan: HikePlan?
    let daysUntil: Int
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> NextHikeEntry {
        NextHikeEntry(date: Date(), plan: .sample, daysUntil: 12)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextHikeEntry) -> ()) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date(), plans: HikeStore.loadPlans()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextHikeEntry>) -> ()) {
        let now = Date()
        let calendar = Calendar.current
        let plans = HikeStore.loadPlans()

        // Days-until changes at midnight, so emit an entry now and one at each of the next
        // seven midnights; each picks its own upcoming hike, so a hike that passes rolls
        // over to the next one without waiting for the app to reload the timeline.
        let midnights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let entries = ([now] + midnights).map { entry(at: $0, plans: plans) }

        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, plans: [HikePlan]) -> NextHikeEntry {
        guard let plan = HikeStore.upcomingPlan(in: plans, now: date) else {
            return NextHikeEntry(date: date, plan: nil, daysUntil: 0)
        }
        return NextHikeEntry(date: date, plan: plan, daysUntil: HikeStore.daysUntil(plan.date, from: date))
    }
}

struct MountaineerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextHikeEntry

    var body: some View {
        if let plan = entry.plan {
            switch family {
            case .systemMedium:
                HStack(alignment: .top, spacing: 16) {
                    summary(plan)
                    details(plan)
                }
            default:
                summary(plan)
            }
        } else {
            emptyState
        }
    }

    private func summary(_ plan: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Next hike", systemImage: "mountain.2.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Spacer(minLength: 0)

            Text(entry.daysUntil == 0 ? "Today" : "\(entry.daysUntil)")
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
    private func details(_ plan: HikePlan) -> some View {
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
        .padding(.top, 18)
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
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MountaineerWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Theme.heroTop, Theme.heroBottom], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Next Hike")
        .description("Your next planned hike and how many days are left.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    MountaineerWidget()
} timeline: {
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12)
    NextHikeEntry(date: .now, plan: nil, daysUntil: 0)
}

#Preview(as: .systemMedium) {
    MountaineerWidget()
} timeline: {
    NextHikeEntry(date: .now, plan: .sample, daysUntil: 12)
}
