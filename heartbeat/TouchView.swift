import SwiftUI

struct TouchView: View {

    @EnvironmentObject var firebaseManager: FirebaseManager
    @AppStorage("heartbeat_haptics_enabled") private var isHeartbeatHapticsEnabled = true
    @AppStorage("touch_haptics_enabled")    private var isTouchHapticsEnabled    = true
    @State private var activePattern: TapPattern = .single
    @State private var isSending = false
    @State private var isTestMode = false  // kept for send logic, not exposed in UI
    @State private var showCustomSheet = false
    @State private var testReceivedLabel: String? = nil

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                Text("touch")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(8)
                    .textCase(.uppercase)
                    .padding(.top, 64)

                Spacer()

                mainButton


                Spacer()

                presetRow

                settingsRow
                    .padding(.bottom, 52)
            }
        }
        .sheet(isPresented: $showCustomSheet) {
            CustomTapSheet { message, intervals in
                sendCustom(message: message, intervals: intervals)
            }
        }
    }

    // MARK: - Big send button

    var mainButton: some View {
        Button {
            if activePattern == .custom {
                showCustomSheet = true
            } else {
                send(activePattern)
            }
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.partnerHeart.opacity(isSending ? 0.18 : 0.07))
                    .frame(width: 230, height: 230)
                    .scaleEffect(isSending ? 1.08 : 1.0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: isSending)

                Circle()
                    .fill(Theme.partnerHeart.opacity(isSending ? 0.26 : 0.13))
                    .frame(width: 170, height: 170)
                    .scaleEffect(isSending ? 1.06 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.5), value: isSending)

                VStack(spacing: 10) {
                    Image(systemName: activePattern.icon)
                        .font(.system(size: 38, weight: .thin))
                        .foregroundColor(Theme.partnerHeart)
                    Text(activePattern.label)
                        .font(.system(size: 14, weight: .light))
                        .foregroundColor(Theme.partnerHeart.opacity(0.85))
                        .tracking(4)
                        .textCase(.uppercase)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 160)
                }
                .scaleEffect(isSending ? 1.07 : 1.0)
                .animation(.spring(response: 0.15, dampingFraction: 0.4), value: isSending)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Preset buttons

    var presetRow: some View {
        HStack(spacing: 10) {
            ForEach(TapPattern.allCases, id: \.rawValue) { pattern in
                Button {
                    activePattern = pattern
                    if pattern == .custom {
                        showCustomSheet = true
                    } else {
                        send(pattern)
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: pattern.icon)
                            .font(.system(size: 18))
                        Text(pattern == .custom ? "Custom" : pattern.label.components(separatedBy: " ").first ?? pattern.label)
                            .font(.system(size: 9, weight: .medium))
                            .tracking(2)
                            .textCase(.uppercase)
                            .lineLimit(1)
                    }
                    .foregroundColor(activePattern == pattern ? Theme.partnerHeart : Theme.textDim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(activePattern == pattern
                                  ? Theme.partnerHeart.opacity(0.10)
                                  : Color.white.opacity(0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(
                                        activePattern == pattern
                                            ? Theme.partnerHeart.opacity(0.30)
                                            : Color.white.opacity(0.06),
                                        lineWidth: 1
                                    )
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Settings row

    var settingsRow: some View {
        HStack(spacing: 8) {
            settingsChip(
                label: "Heartbeat",
                icon:  "waveform.path.ecg",
                isOn:  isHeartbeatHapticsEnabled
            ) { isHeartbeatHapticsEnabled.toggle() }

            settingsChip(
                label: "Taps",
                icon:  "hand.tap.fill",
                isOn:  isTouchHapticsEnabled
            ) { isTouchHapticsEnabled.toggle() }

        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    func settingsChip(label: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12))
                Text(label).font(.system(size: 11, weight: .medium)).tracking(1)
            }
            .foregroundColor(isOn ? Theme.partnerHeart : Theme.textDim)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isOn ? Theme.partnerHeart.opacity(0.10) : Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isOn ? Theme.partnerHeart.opacity(0.30) : Color.white.opacity(0.06), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func send(_ pattern: TapPattern) {
        guard firebaseManager.isPaired else { return }
        isSending = true
        firebaseManager.sendTap(pattern: pattern)
        if isTestMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                firebaseManager.simulateReceivedTap(pattern)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    testReceivedLabel = pattern.label
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation { testReceivedLabel = nil }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isSending = false }
    }

    private func sendCustom(message: String, intervals: [Double]) {
        guard firebaseManager.isPaired else { return }
        isSending = true
        firebaseManager.sendTap(
            pattern: .custom,
            customMessage: message.isEmpty ? nil : message,
            customIntervals: intervals.isEmpty ? nil : intervals
        )
        if isTestMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                firebaseManager.simulateReceivedTap(
                    .custom,
                    message: message.isEmpty ? nil : message,
                    intervals: intervals.isEmpty ? nil : intervals
                )
                let label = message.isEmpty ? "Custom tap" : message
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    testReceivedLabel = label
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation { testReceivedLabel = nil }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isSending = false }
    }
}

// MARK: - Custom Tap Sheet

struct CustomTapSheet: View {
    let onSend: (String, [Double]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var recordedTimes: [Date] = []
    @State private var recordingWork: DispatchWorkItem?
    @State private var isRecordButtonPressed = false

    private var absoluteIntervals: [Double] {
        guard let first = recordedTimes.first else { return [] }
        return recordedTimes.map { $0.timeIntervalSince(first) }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 36, height: 4)
                    .padding(.top, 12)

                Text("Custom Tap")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(6)
                    .textCase(.uppercase)
                    .padding(.top, 20)

                // Message field
                VStack(alignment: .leading, spacing: 8) {
                    Text("Message")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(3)
                        .textCase(.uppercase)
                        .foregroundColor(Theme.textDim)

                    TextField("Type something...", text: $message)
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.white.opacity(0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                                )
                        )
                        .submitLabel(.done)
                        .onChange(of: message) { _, new in
                            if new.count > 40 { message = String(new.prefix(40)) }
                        }
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)

                // Record area
                VStack(spacing: 16) {
                    Text("Pattern")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(3)
                        .textCase(.uppercase)
                        .foregroundColor(Theme.textDim)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Record button
                    Button {
                        recordTap()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Theme.partnerHeart.opacity(isRecordButtonPressed ? 0.22 : 0.08))
                                .frame(width: 100, height: 100)
                                .animation(.spring(response: 0.15, dampingFraction: 0.5), value: isRecordButtonPressed)

                            Circle()
                                .fill(Theme.partnerHeart.opacity(isRecordButtonPressed ? 0.30 : 0.14))
                                .frame(width: 70, height: 70)
                                .animation(.spring(response: 0.1, dampingFraction: 0.4), value: isRecordButtonPressed)

                            Image(systemName: "hand.tap.fill")
                                .font(.system(size: 26, weight: .thin))
                                .foregroundColor(Theme.partnerHeart)
                        }
                    }
                    .buttonStyle(.plain)

                    // Pattern visualization
                    patternVisualization
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)

                Spacer()

                // Bottom buttons
                HStack(spacing: 12) {
                    Button {
                        recordedTimes = []
                        recordingWork?.cancel()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Theme.textDim)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.white.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(recordedTimes.isEmpty)
                    .opacity(recordedTimes.isEmpty ? 0.4 : 1)

                    Button {
                        dismiss()
                        onSend(message, absoluteIntervals)
                    } label: {
                        HStack(spacing: 6) {
                            Text("Send")
                            Image(systemName: "arrow.up")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Theme.partnerHeart.opacity(canSend ? 0.85 : 0.3))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }

    private var canSend: Bool {
        !message.isEmpty || !recordedTimes.isEmpty
    }

    // MARK: - Pattern dots visualization

    private var patternVisualization: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.04))
                .frame(height: 44)

            if recordedTimes.isEmpty {
                Text("tap the button to record a pattern")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textDim)
            } else {
                patternDots
            }
        }
    }

    private var patternDots: some View {
        GeometryReader { geo in
            let intervals = absoluteIntervals
            let total = intervals.last ?? 0
            let width = geo.size.width - 32

            ZStack(alignment: .leading) {
                // Baseline
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: width, height: 2)
                    .offset(x: 16, y: geo.size.height / 2)

                ForEach(Array(intervals.enumerated()), id: \.offset) { _, t in
                    let x: CGFloat = total > 0
                        ? 16 + CGFloat(t / total) * width
                        : 16 + CGFloat(intervals.firstIndex(of: t) ?? 0) * 20
                    Circle()
                        .fill(Theme.partnerHeart)
                        .frame(width: 12, height: 12)
                        .offset(x: x - 6, y: geo.size.height / 2 - 6)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 0)
    }

    // MARK: - Recording logic

    private func recordTap() {
        guard recordedTimes.count < 8 else { return }

        recordedTimes.append(Date())

        // Flash the button
        isRecordButtonPressed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            isRecordButtonPressed = false
        }

        // Auto-finish after 1.5s of no new taps
        recordingWork?.cancel()
        let work = DispatchWorkItem { /* recording naturally finished */ }
        recordingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }
}

#Preview {
    TouchView().environmentObject(FirebaseManager())
}
