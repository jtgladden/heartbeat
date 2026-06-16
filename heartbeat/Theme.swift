// Theme.swift — central color palette and reusable style helpers.
// All views pull from here so changing a color updates everywhere.

import SwiftUI

enum Theme {
    // ── Backgrounds ─────────────────────────────────────────────────────────
    static let bgTop    = Color(red: 0.07, green: 0.06, blue: 0.13)  // deep indigo-black
    static let bgBottom = Color(red: 0.03, green: 0.02, blue: 0.06)  // near black

    // ── Heart colors — soft pastels that pop on dark backgrounds ────────────
    static let myHeart      = Color(red: 1.00, green: 0.43, blue: 0.57)  // rose
    static let partnerHeart = Color(red: 0.76, green: 0.52, blue: 0.98)  // lavender

    // ── Text hierarchy ───────────────────────────────────────────────────────
    static let textPrimary   = Color(white: 0.93)   // numbers, headlines
    static let textSecondary = Color(white: 0.45)   // labels, sub-headings
    static let textDim       = Color(white: 0.22)   // timestamps, hints

    // ── Button gradients ─────────────────────────────────────────────────────
    static let createGradient = LinearGradient(
        colors: [myHeart, Color(red: 0.95, green: 0.30, blue: 0.65)],
        startPoint: .leading, endPoint: .trailing
    )
    static let joinGradient = LinearGradient(
        colors: [partnerHeart, Color(red: 0.55, green: 0.35, blue: 0.90)],
        startPoint: .leading, endPoint: .trailing
    )
}

// ── Reusable background gradient ────────────────────────────────────────────
struct AppBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Theme.bgTop, Theme.bgBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
