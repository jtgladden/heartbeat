import ActivityKit
import WidgetKit
import SwiftUI

struct TapEntry: Codable, Hashable {
    var sender: String
    var label: String
    var time: Double
}

struct HeartbeatActivityAttributes: ActivityAttributes {
    var roomCode: String
    var myName: String
    var partnerName: String

    public struct ContentState: Codable, Hashable {
        var myBPM: Double
        var partnerBPM: Double
        var isPaired: Bool
        var recentTaps: [TapEntry]
    }
}

// Safe conversion — Int(_:) crashes on NaN or infinity
private func safeBPM(_ value: Double) -> Int {
    guard value.isFinite, value > 0 else { return 0 }
    return Int(value)
}

private func bpmText(_ bpm: Double) -> String {
    let n = safeBPM(bpm)
    return n > 0 ? "\(n)" : "--"
}

private func tapTimeString(_ age: TimeInterval) -> String {
    if age < 60 { return "just now" }
    if age < 3600 { return "\(Int(age / 60))m ago" }
    return "\(Int(age / 3600))h ago"
}

struct HeartbeatLiveActivityWidget: Widget {
    let kind = "HeartbeatLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: HeartbeatActivityAttributes.self) { context in
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    VStack(spacing: 2) {
                        Text(bpmText(context.state.myBPM))
                            .font(.system(size: 28, weight: .thin, design: .monospaced))
                            .foregroundStyle(Color.red)
                        Text("BPM")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.red.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)

                    Image(systemName: "heart.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.white.opacity(0.6))

                    VStack(spacing: 2) {
                        Text(bpmText(context.state.partnerBPM))
                            .font(.system(size: 28, weight: .thin, design: .monospaced))
                            .foregroundStyle(Color.pink)
                        Text("BPM")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.pink.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                }

                if !context.state.recentTaps.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(context.state.recentTaps, id: \.time) { tap in
                            let age = Date().timeIntervalSince1970 - tap.time
                            Text("\(tap.sender) · \(tap.label) · \(tapTimeString(age))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Color.red)
                            .font(.system(size: 14))
                        Text(bpmText(context.state.myBPM))
                            .foregroundStyle(Color.red)
                            .font(.system(size: 22, weight: .light))
                    }
                    .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 4) {
                        Text(bpmText(context.state.partnerBPM))
                            .foregroundStyle(Color.pink)
                            .font(.system(size: 22, weight: .light))
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Color.pink)
                            .font(.system(size: 14))
                    }
                    .padding(.trailing, 8)
                }
            } compactLeading: {
                Image(systemName: "heart.fill")
                    .foregroundStyle(Color.red)
                    .font(.system(size: 12))
            } compactTrailing: {
                Text(bpmText(context.state.partnerBPM))
                    .foregroundStyle(Color.pink)
                    .font(.system(size: 12, weight: .medium))
            } minimal: {
                Image(systemName: "heart.fill")
                    .foregroundStyle(Color.red)
                    .font(.system(size: 12))
            }
        }
    }
}

@main
struct HeartbeatLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        HeartbeatLiveActivityWidget()
    }
}
