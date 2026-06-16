import UIKit

enum TapPattern: String, CaseIterable {
    case single = "single"
    case double = "double"
    case love   = "love"
    case custom = "custom"

    var label: String {
        switch self {
        case .single: return "Thinking of you"
        case .double: return "Missing you"
        case .love:   return "I love you"
        case .custom: return "Custom"
        }
    }

    var icon: String {
        switch self {
        case .single: return "hand.tap.fill"
        case .double: return "hand.tap.fill"
        case .love:   return "heart.fill"
        case .custom: return "square.and.pencil"
        }
    }

    var receivedLabel: String {
        switch self {
        case .single: return "Thinking of you"
        case .double: return "Missing you"
        case .love:   return "I love you"
        case .custom: return "Custom tap"
        }
    }

    func playOnPhone() {
        for (delay, style) in hapticSequence {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: 1.0)
            }
        }
    }

    static func playCustomOnPhone(_ intervals: [Double]) {
        for t in intervals {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1.0)
            }
        }
    }

    var duration: Double {
        switch self {
        case .single: return 0.00
        case .double: return 0.18
        case .love:   return 0.96
        case .custom: return 0.00
        }
    }

    func centeredDelay(in window: Double) -> Double {
        max(0, (window - duration) / 2)
    }

    private var hapticSequence: [(Double, UIImpactFeedbackGenerator.FeedbackStyle)] {
        switch self {
        case .single:
            return [(0.00, .heavy)]
        case .double:
            return [(0.00, .heavy), (0.18, .heavy)]
        case .love:
            return [(0.00, .heavy), (0.60, .heavy), (0.78, .medium), (0.96, .medium)]
        case .custom:
            return [(0.00, .heavy)]
        }
    }
}
