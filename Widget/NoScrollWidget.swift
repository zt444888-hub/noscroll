import SwiftUI
import WidgetKit

/// Home-screen widget: streak, today's blocks and allowance status.
/// Reads the App Group snapshot; the app and extensions reload
/// timelines on state changes. No real-time usage is shown because
/// Apple does not expose it.
struct NoScrollEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct NoScrollProvider: TimelineProvider {
    func placeholder(in context: Context) -> NoScrollEntry {
        NoScrollEntry(date: Date(), data: .placeholder)
    }

    func getSnapshot(in context: Context,
                     completion: @escaping (NoScrollEntry) -> Void) {
        completion(NoScrollEntry(date: Date(),
                                 data: context.isPreview
                                    ? .placeholder : WidgetData.load()))
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<NoScrollEntry>) -> Void) {
        let now = Date()
        let entry = NoScrollEntry(date: now, data: WidgetData.load(now: now))
        // Refresh hourly, and always right after midnight so the
        // streak / today's blocks roll over.
        let cal = Calendar.current
        let nextHour = cal.date(byAdding: .hour, value: 1, to: now)
            ?? now.addingTimeInterval(3600)
        let midnight = cal.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime) ?? nextHour
        completion(Timeline(entries: [entry],
                            policy: .after(min(nextHour, midnight))))
    }
}

struct NoScrollWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NoScrollEntry

    private let accent = Color(red: 0.35, green: 0.55, blue: 1.0)
    private let background = Color(red: 0.05, green: 0.06, blue: 0.10)

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .containerBackground(background, for: .widget)
        .foregroundStyle(.white)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(.orange)
                Text("\(entry.data.streak)")
                    .font(.title.bold())
                Text("day streak")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(entry.data.blockedToday) blocks today")
                .font(.subheadline)
            statusPill
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            allowanceRing
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(.orange)
                    Text("\(entry.data.streak)-day streak")
                        .font(.headline)
                    Text("(best \(entry.data.bestStreak))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("\(entry.data.blockedToday) blocks today")
                    .font(.subheadline)
                statusPill
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Ring shows allowance + status. The arc is a status indicator,
    /// not measured usage (Apple exposes no real-time usage).
    private var allowanceRing: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 9)
            Circle()
                .trim(from: 0, to: entry.data.ringFraction)
                .stroke(ringColor,
                        style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(entry.data.allowanceMinutes)m")
                    .font(.title3.bold())
                Text("allowance")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 92, height: 92)
    }

    private var ringColor: Color {
        // Same priority as WidgetData.statusText / ringFraction:
        // emergency pass wins over exhausted/blocking.
        if !entry.data.blockingEnabled { return .gray }
        if entry.data.emergencyActive { return accent }
        if entry.data.allowanceExhausted || entry.data.manualBlock
            || entry.data.inBlockWindow {
            return .orange
        }
        return accent
    }

    private var statusPill: some View {
        Text(entry.data.statusText)
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(accent.opacity(0.22))
            .clipShape(Capsule())
    }
}

struct NoScrollWidget: Widget {
    let kind = "NoScrollWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NoScrollProvider()) { entry in
            NoScrollWidgetView(entry: entry)
        }
        .configurationDisplayName("NoScroll")
        .description("Your streak, today's blocks and allowance status.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct NoScrollWidgetBundle: WidgetBundle {
    var body: some Widget {
        NoScrollWidget()
    }
}
