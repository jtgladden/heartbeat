import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HeartEvent.timestamp, order: .reverse) private var events: [HeartEvent]
    @EnvironmentObject var firebaseManager: FirebaseManager
    @AppStorage("my_name")      private var myName      = ""
    @AppStorage("partner_name") private var partnerName = ""

    @State private var selected: HeartEvent?
    @State private var showNotifSettings = false

    // MARK: - Grouped events

    // Only show events from the room we're currently in, so a new partner starts
    // with a clean history and switching back to a previous room restores theirs.
    private var roomEvents: [HeartEvent] {
        events.filter { $0.roomCode == firebaseManager.roomCode }
    }

    private var grouped: [(key: String, events: [HeartEvent])] {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .none

        var map: [(key: String, events: [HeartEvent])] = []
        var seen: [String: Int] = [:]

        for event in roomEvents {
            let label = relativeDay(event.timestamp, formatter: formatter)
            if let idx = seen[label] {
                map[idx].events.append(event)
            } else {
                seen[label] = map.count
                map.append((key: label, events: [event]))
            }
        }
        return map
    }

    private func relativeDay(_ date: Date, formatter: DateFormatter) -> String {
        if Calendar.current.isDateInToday(date)     { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return formatter.string(from: date)
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                header

                if roomEvents.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                            ForEach(grouped, id: \.key) { section in
                                Section {
                                    ForEach(section.events) { event in
                                        eventRow(event)
                                            .onTapGesture { selected = event }
                                    }
                                } header: {
                                    dayHeader(section.key)
                                }
                            }
                        }
                        .padding(.bottom, 40)
                    }
                }
            }
        }
        .sheet(item: $selected) { event in
            EventDetailSheet(event: event, partnerName: partnerName.isEmpty ? "Her" : partnerName)
        }
        .sheet(isPresented: $showNotifSettings) {
            NotificationSettingsSheet()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("history")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.textSecondary)
                .tracking(8)
                .textCase(.uppercase)

            Spacer()

            Button { showNotifSettings = true } label: {
                Image(systemName: "bell.badge")
                    .font(.system(size: 16))
                    .foregroundColor(Theme.textSecondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 64)
        .padding(.bottom, 20)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        Spacer()
            .frame(maxHeight: .infinity)
            .overlay(
                VStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 40, weight: .thin))
                        .foregroundColor(Theme.textDim)
                    Text("No history yet")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                    Text("Taps and sync moments\nwill appear here")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textDim)
                        .multilineTextAlignment(.center)
                }
            )
    }

    // MARK: - Section header

    private func dayHeader(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Theme.textDim)
            .tracking(3)
            .textCase(.uppercase)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.85))
    }

    // MARK: - Event row

    private func eventRow(_ event: HeartEvent) -> some View {
        HStack(spacing: 14) {
            // Icon
            ZStack {
                Circle()
                    .fill(iconColor(event).opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: iconName(event))
                    .font(.system(size: 15))
                    .foregroundColor(iconColor(event))
            }

            // Description
            VStack(alignment: .leading, spacing: 3) {
                Text(eventTitle(event))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                Text(eventSubtitle(event))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textDim)
                if let sender = senderName(event) {
                    Text(sender)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textDim.opacity(0.6))
                }
            }

            Spacer()

            // Time
            Text(shortTime(event.timestamp))
                .font(.system(size: 12))
                .foregroundColor(Theme.textDim)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    // MARK: - Helpers

    private func iconName(_ e: HeartEvent) -> String {
        switch e.type {
        case .syncMoment: return "heart.fill"
        case .tap:
            guard let raw = e.tapPattern, let p = TapPattern(rawValue: raw) else {
                return "hand.tap.fill"
            }
            return p.icon
        }
    }

    private func iconColor(_ e: HeartEvent) -> Color {
        e.type == .syncMoment ? Theme.myHeart :
            (e.isSent ? Theme.partnerHeart : Theme.myHeart)
    }

    private func eventTitle(_ e: HeartEvent) -> String {
        switch e.type {
        case .syncMoment:
            return "Sync moment"
        case .tap:
            guard let raw = e.tapPattern, let p = TapPattern(rawValue: raw) else {
                return "Tap"
            }
            if p == .custom {
                return e.tapMessage?.isEmpty == false ? e.tapMessage! : "Custom"
            }
            return p.label
        }
    }

    private func eventSubtitle(_ e: HeartEvent) -> String {
        switch e.type {
        case .syncMoment:
            return "Both \(Int(e.myBPM)) & \(Int(e.partnerBPM)) bpm"
        case .tap:
            let direction = e.isSent ? "Sent" : "Received"
            return "\(direction) · \(Int(e.myBPM)) & \(Int(e.partnerBPM)) bpm"
        }
    }

    private func senderName(_ e: HeartEvent) -> String? {
        guard e.type == .tap else { return nil }
        if e.isSent {
            return myName.isEmpty ? nil : myName
        } else {
            return partnerName.isEmpty ? nil : partnerName
        }
    }

    private func shortTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }
}

// MARK: - Event detail sheet

private struct EventDetailSheet: View {
    let event: HeartEvent
    let partnerName: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 32) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 36, height: 4)
                    .padding(.top, 12)

                // Icon
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.12))
                        .frame(width: 80, height: 80)
                    Image(systemName: iconName)
                        .font(.system(size: 34, weight: .thin))
                        .foregroundColor(accentColor)
                }

                // Title
                VStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                    Text(timestamp)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.45))
                }

                // BPM cards
                HStack(spacing: 16) {
                    bpmCard(label: "You", bpm: event.myBPM, color: Theme.myHeart)
                    bpmCard(label: partnerName, bpm: event.partnerBPM, color: Theme.partnerHeart)
                }
                .padding(.horizontal, 40)

                Spacer()
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(.black)
    }

    private var accentColor: Color {
        event.type == .syncMoment ? Theme.myHeart :
            (event.isSent ? Theme.partnerHeart : Theme.myHeart)
    }

    private var iconName: String {
        switch event.type {
        case .syncMoment: return "heart.fill"
        case .tap:
            guard let raw = event.tapPattern, let p = TapPattern(rawValue: raw) else {
                return "hand.tap.fill"
            }
            return p.icon
        }
    }

    private var title: String {
        switch event.type {
        case .syncMoment: return "Sync Moment"
        case .tap:
            guard let raw = event.tapPattern, let p = TapPattern(rawValue: raw) else {
                return "Tap"
            }
            return p.label
        }
    }

    private var timestamp: String {
        let f = DateFormatter()
        f.dateStyle = .long
        f.timeStyle = .short
        return f.string(from: event.timestamp)
    }

    private func bpmCard(label: String, bpm: Double, color: Color) -> some View {
        VStack(spacing: 6) {
            Text("\(Int(bpm))")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .tracking(3)
                .foregroundColor(color)
                .textCase(.uppercase)
            Text("bpm")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.35))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(color.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(color.opacity(0.18), lineWidth: 1)
                )
        )
    }
}

// MARK: - Notification settings sheet

private struct NotificationSettingsSheet: View {
    @AppStorage("notif_taps_enabled")      private var tapsEnabled     = true
    @AppStorage("notif_spikes_enabled")    private var spikesEnabled   = true
    @AppStorage("notif_goodnight_enabled") private var goodnightEnabled = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 36, height: 4)
                    .padding(.top, 12)
                    .padding(.bottom, 24)

                Text("notifications")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .tracking(6)
                    .textCase(.uppercase)
                    .padding(.bottom, 32)

                VStack(spacing: 1) {
                    settingRow(
                        icon: "hand.tap.fill",
                        title: "Tap received",
                        subtitle: "Always notify when she sends a tap",
                        isOn: $tapsEnabled
                    )
                    settingRow(
                        icon: "waveform.path.ecg",
                        title: "Heart rate spike",
                        subtitle: "Notify when either of you exceeds 120 bpm",
                        isOn: $spikesEnabled
                    )
                    settingRow(
                        icon: "moon.stars.fill",
                        title: "Goodnight tap",
                        subtitle: "Remind to send a tap between 9–11 PM",
                        isOn: $goodnightEnabled
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 20)

                Spacer()
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(.black)
    }

    private func settingRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundColor(isOn.wrappedValue ? Theme.myHeart : .white.opacity(0.4))
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
            }

            Spacer()

            Toggle("", isOn: isOn)
                .tint(Theme.myHeart)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.05))
    }
}
