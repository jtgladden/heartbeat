import SwiftData
import Foundation

enum HeartEventType: String, Codable {
    case tap
    case syncMoment
}

@Model
final class HeartEvent {
    var timestamp: Date
    var type: HeartEventType
    var tapPattern: String?      // TapPattern.rawValue, nil for syncMoment
    var tapMessage: String?      // custom message text if pattern == .custom
    var myBPM: Double
    var partnerBPM: Double
    var isSent: Bool             // true = I sent it, false = partner sent it
    var roomCode: String = ""    // which room this event belongs to — scopes history per partner

    init(
        timestamp: Date = .now,
        type: HeartEventType,
        tapPattern: String? = nil,
        tapMessage: String? = nil,
        myBPM: Double,
        partnerBPM: Double,
        isSent: Bool,
        roomCode: String = ""
    ) {
        self.timestamp = timestamp
        self.type = type
        self.tapPattern = tapPattern
        self.tapMessage = tapMessage
        self.myBPM = myBPM
        self.partnerBPM = partnerBPM
        self.isSent = isSent
        self.roomCode = roomCode
    }
}
