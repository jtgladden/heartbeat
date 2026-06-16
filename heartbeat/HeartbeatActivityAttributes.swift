import ActivityKit
import Foundation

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
