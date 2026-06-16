// ActivityCard.swift
// A compact card for displaying a heart rate reading.
// Designed to sit side-by-side in Phase 2 (your BPM next to your partner's BPM).

import SwiftUI

struct ActivityCard: View {
    var title: String = "Heart Rate"
    var subtitle: String = "Live"
    var bpm: Double = 0
    var isBeating: Bool = false
    var accentColor: Color = .red

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(uiColor: .systemGray6))

            VStack(alignment: .leading, spacing: 14) {

                // Header row
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 14, weight: .medium))
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "heart.fill")
                        .foregroundColor(accentColor)
                        .scaleEffect(isBeating ? 1.2 : 1.0)
                        .animation(.spring(response: 0.2, dampingFraction: 0.5), value: isBeating)
                }

                // BPM
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(bpm > 0 ? "\(Int(bpm))" : "—")
                        .font(.system(size: 34, weight: .light))
                        .monospacedDigit()
                    Text("BPM")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            .padding()
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        ActivityCard(title: "You", subtitle: "Live", bpm: 72, isBeating: false, accentColor: .red)
        ActivityCard(title: "Partner", subtitle: "Live", bpm: 68, isBeating: false, accentColor: .pink)
    }
    .padding()
}
