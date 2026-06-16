import WidgetKit
import SwiftUI

private let suiteName = "group.com.jarom.heartbeat"
private let bpmKey    = "widget_partnerBPM"
private let pairedKey = "widget_isPaired"

// MARK: - Timeline entry

struct HeartbeatEntry: TimelineEntry {
    let date: Date
    let partnerBPM: Double
    let isPaired: Bool
}

// MARK: - Provider

struct HeartbeatProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeartbeatEntry {
        HeartbeatEntry(date: .now, partnerBPM: 72, isPaired: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeartbeatEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeartbeatEntry>) -> Void) {
        let entry = current()
        // Refresh every minute as a fallback; Watch app also calls reloadAllTimelines on BPM change
        let next = Calendar.current.date(byAdding: .minute, value: 1, to: .now)!
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func current() -> HeartbeatEntry {
        let defaults = UserDefaults(suiteName: suiteName)
        let bpm    = defaults?.double(forKey: bpmKey) ?? 0
        let paired = defaults?.bool(forKey: pairedKey) ?? false
        return HeartbeatEntry(date: .now, partnerBPM: bpm, isPaired: paired)
    }
}

// MARK: - Views

struct HeartbeatRectangularView: View {
    let entry: HeartbeatEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(entry.isPaired ? Color.red : Color.secondary)

            VStack(alignment: .leading, spacing: 2) {
                if entry.isPaired && entry.partnerBPM > 0 {
                    Text("\(Int(entry.partnerBPM))")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("bpm")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("heartbeat")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(entry.isPaired ? "waiting..." : "not paired")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 4)
        .containerBackground(.black, for: .widget)
    }
}

struct HeartbeatCircularView: View {
    let entry: HeartbeatEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if entry.isPaired && entry.partnerBPM > 0 {
                VStack(spacing: 0) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.red)
                    Text("\(Int(entry.partnerBPM))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                }
            } else {
                Image(systemName: "heart.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct HeartbeatCornerView: View {
    let entry: HeartbeatEntry

    var body: some View {
        Image(systemName: "heart.fill")
            .foregroundStyle(entry.isPaired ? Color.red : Color.secondary)
            .widgetLabel(entry.isPaired && entry.partnerBPM > 0 ? "\(Int(entry.partnerBPM))" : "—")
    }
}

struct HeartbeatWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: HeartbeatEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            HeartbeatCircularView(entry: entry)
        case .accessoryRectangular:
            HeartbeatRectangularView(entry: entry)
        case .accessoryCorner:
            HeartbeatCornerView(entry: entry)
        default:
            HeartbeatCircularView(entry: entry)
        }
    }
}

// MARK: - Widget definition

struct HeartbeatWatchWidget: Widget {
    let kind = "HeartbeatWatchWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HeartbeatProvider()) { entry in
            HeartbeatWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("heartbeat")
        .description("Your partner's heart rate.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryCorner,
        ])
    }
}

@main
struct HeartbeatWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        HeartbeatWatchWidget()
    }
}
