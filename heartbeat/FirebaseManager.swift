// FirebaseManager.swift
// Handles all real-time syncing with Firebase Realtime Database.
// Uploads YOUR heart rate to the cloud and listens for your PARTNER's.
//
// Data shape in Firebase:
//   rooms/{roomCode}/created          — timestamp, proves the room exists
//   rooms/{roomCode}/slots/A/bpm      — slot A's heart rate (room creator)
//   rooms/{roomCode}/slots/A/updatedAt
//   rooms/{roomCode}/slots/B/bpm      — slot B's heart rate (person who joined)
//   rooms/{roomCode}/slots/B/updatedAt
//   rooms/{roomCode}/taps/A/pattern   — most recent tap pattern sent by slot A
//   rooms/{roomCode}/taps/A/sentAt
//   rooms/{roomCode}/taps/B/pattern
//   rooms/{roomCode}/taps/B/sentAt

import Foundation
import SwiftUI
import FirebaseDatabase
import ActivityKit
import SwiftData

class FirebaseManager: ObservableObject {

    // db is a reference to the root of your Firebase Realtime Database
    private let db = Database.database().reference()

    // "A" = you created the room. "B" = you joined with a code.
    // This determines which slot you write to and which you read from.
    private(set) var mySlot: String = ""
    var partnerSlot: String { mySlot == "A" ? "B" : "A" }

    // Debug observability
    @Published var lastBPMWritten: Double = 0

    // True once the partner's slot exists in Firebase (they've joined), even if no BPM yet
    @Published var partnerConnected: Bool = false

    // The 6-char code shared between you and your partner
    @Published var roomCode: String = ""
    @Published var isPaired: Bool = false

    // Your partner's live data — views observe these to update the UI
    @Published var partnerBPM: Double = 0
    @Published var partnerLastUpdated: Date?

    // Beat triggers for the partner's heart animation and haptic feedback.
    @Published var partnerIsBeat: Bool = false
    @Published var partnerBeatCount: Int = 0

    // Set briefly when partner sends a manual tap; cleared after 3 seconds
    @Published var receivedTap: TapPattern?
    // Custom tap payload — persists after receivedTap clears so forwarding still works
    @Published var receivedTapMessage: String?
    @Published var receivedCustomIntervals: [Double]?

    private var partnerBeatTimer: Timer?
    private var partnerObserverHandle: DatabaseHandle?
    private var tapObserverHandle: DatabaseHandle?
    private var tapClearTimer: Timer?

    // Called directly from the Firebase listener (fires even when app is backgrounded)
    // so Watch haptics don't depend on SwiftUI's onReceive being active.
    var onTapReceived: ((TapPattern, String?, [Double]?) -> Void)?
    var currentMyBPM: Double = 0   // Updated by HealthManager → heartbeatApp → here

    // Live Activity
    private var liveActivity: Activity<HeartbeatActivityAttributes>?
    @Published var liveActivityState: String = "not started"
    private var recentTaps: [TapEntry] = []

    init() {
        // Re-connect to the previous room if the app was killed and relaunched
        loadPairingFromStorage()

        // Whenever a push token (FCM / Live Activity) arrives or refreshes,
        // re-upload it to our slot so Cloud Functions can reach this device.
        NotificationCenter.default.addObserver(
            forName: PushTokenStore.didUpdate, object: nil, queue: .main
        ) { [weak self] _ in
            self?.uploadPushInfo()
        }

        // Stream the push-to-start token (iOS 17.2+). This is a TYPE-level token,
        // independent of any running activity, that lets the server START a Live
        // Activity via APNs even when the app is fully closed. We observe it for
        // the app's whole lifetime so the server always has a fresh one.
        Task {
            for await tokenData in Activity<HeartbeatActivityAttributes>.pushToStartTokenUpdates {
                PushTokenStore.shared.updateLiveActivityStartToken(tokenData.hexString)
            }
        }
    }

    // MARK: - Room Management

    // Called during account setup — writes the permanent room node to Firebase.
    func setupPermanentRoom(code: String, completion: @escaping (Bool) -> Void) {
        db.child("rooms").child(code).child("created").setValue(ServerValue.timestamp()) { error, _ in
            completion(error == nil)
        }
    }

    // Wipes all local + persisted state about the *partner* so a stale name or BPM
    // from a previous room never bleeds into a new connection. The partner's real
    // name re-populates from their slot's displayName once they're present (and
    // falls back to "Her" until then).
    private func resetPartnerState() {
        UserDefaults.standard.removeObject(forKey: "partner_name")
        partnerBeatTimer?.invalidate()
        partnerBPM = 0
        partnerConnected = false
        partnerLastUpdated = nil
        receivedTap = nil
        receivedTapMessage = nil
        receivedCustomIntervals = nil
    }

    // Activates the user's own permanent room as host (slot A).
    // The room already exists in Firebase — this just wires up local state and listeners.
    func activateMyRoom(code: String) {
        guard !isPaired else { return }
        resetPartnerState()
        mySlot = "A"
        roomCode = code
        isPaired = true
        savePairing()
        print("[Heartbeat] activateMyRoom — mySlot: A, partnerSlot: B, roomCode: \(code)")
        db.child("rooms").child(code).child("slots").child("A").updateChildValues(slotPresenceData())
        startListeningForPartner()
        startLiveActivity()
    }

    // Looks up a room in Firebase by code and joins it as slot B.
    // completion(true) = found and joined, completion(false) = code not found.
    func joinRoom(code: String, completion: @escaping (Bool) -> Void) {
        let upper = code.uppercased().trimmingCharacters(in: .whitespaces)

        db.child("rooms").child(upper).observeSingleEvent(of: .value) { [weak self] snapshot in
            guard let self else { return }

            guard snapshot.exists() else {
                DispatchQueue.main.async { completion(false) }
                return
            }

            self.resetPartnerState()
            self.mySlot = "B"
            self.roomCode = upper
            self.isPaired = true
            self.savePairing()
            print("[Heartbeat] joinRoom — mySlot: B, partnerSlot: A, roomCode: \(upper)")
            self.db.child("rooms").child(upper).child("slots").child("B").updateChildValues(self.slotPresenceData())
            self.startListeningForPartner()
            self.startLiveActivity()
            DispatchQueue.main.async { completion(true) }
        }
    }

    // Deletes the old permanent room, creates a new one with a fresh code,
    // and clears any active session. The caller is responsible for updating
    // the user's profile with the new code via AuthManager.updateRoomCode(_:).
    func regenerateRoomCode(oldCode: String, completion: @escaping (String?) -> Void) {
        // If currently using this room as host, disconnect first
        if isPaired, mySlot == "A", roomCode == oldCode { unpair() }

        db.child("rooms").child(oldCode).removeValue()
        let newCode = generateCode()
        db.child("rooms").child(newCode).child("created").setValue(ServerValue.timestamp()) { error, _ in
            completion(error == nil ? newCode : nil)
        }
    }

    // Disconnects from the session without deleting the permanent room.
    // Clears the partner's slot data so they know the session ended.
    func unpair() {
        if let handle = partnerObserverHandle, !roomCode.isEmpty {
            db.child("rooms").child(roomCode).child("slots").child(partnerSlot)
                .removeObserver(withHandle: handle)
        }
        if let handle = tapObserverHandle, !roomCode.isEmpty {
            db.child("rooms").child(roomCode).child("taps").child(partnerSlot)
                .removeObserver(withHandle: handle)
        }
        partnerBeatTimer?.invalidate()
        tapClearTimer?.invalidate()
        partnerObserverHandle = nil
        tapObserverHandle = nil

        // Clear the partner's slot so the room is ready for a new connection.
        // The room node itself is permanent — only regenerateRoomCode deletes it.
        if !roomCode.isEmpty {
            db.child("rooms").child(roomCode).child("slots").child(partnerSlot).removeValue()
            db.child("rooms").child(roomCode).child("taps").child(partnerSlot).removeValue()
            // Also clear my own slot data so stale BPM doesn't linger
            db.child("rooms").child(roomCode).child("slots").child(mySlot).removeValue()
            db.child("rooms").child(roomCode).child("taps").child(mySlot).removeValue()
        }

        resetPartnerState()
        roomCode = ""
        mySlot = ""
        isPaired = false
        UserDefaults.standard.removeObject(forKey: "heartbeat_roomCode")
        UserDefaults.standard.removeObject(forKey: "heartbeat_mySlot")
        endLiveActivity()
    }

    // MARK: - Tap Send / Receive

    func sendTap(pattern: TapPattern, customMessage: String? = nil, customIntervals: [Double]? = nil) {
        guard isPaired, !roomCode.isEmpty else { return }
        var data: [String: Any] = ["pattern": pattern.rawValue, "sentAt": ServerValue.timestamp()]
        if let msg = customMessage, !msg.isEmpty { data["message"] = msg }
        if let intervals = customIntervals, !intervals.isEmpty { data["intervals"] = intervals }
        db.child("rooms").child(roomCode).child("taps").child(mySlot).setValue(data)

        let myName = UserDefaults.standard.string(forKey: "my_name") ?? ""
        let senderName = myName.isEmpty ? "You" : myName
        let tapLabel = pattern == .custom ? (customMessage?.isEmpty == false ? customMessage! : "Custom") : pattern.label
        recordTap(sender: senderName, label: tapLabel)
        updateLiveActivity()

        persist(HeartEvent(
            type: .tap,
            tapPattern: pattern.rawValue,
            tapMessage: customMessage,
            myBPM: currentMyBPM,
            partnerBPM: partnerBPM,
            isSent: true
        ))
    }

    // Loops a sent tap back to yourself — used to test Touch mode solo.
    // Setting receivedTap triggers the existing phone haptic + Watch forwarding pipeline.
    func simulateReceivedTap(_ pattern: TapPattern, message: String? = nil, intervals: [Double]? = nil) {
        receivedTapMessage = message
        receivedCustomIntervals = intervals
        tapClearTimer?.invalidate()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { receivedTap = pattern }
        tapClearTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { self?.receivedTap = nil }
        }
    }

    // The newest partner-tap timestamp this device has already handled, persisted
    // per room+slot so it survives relaunch. Used to decide what counts as "new".
    private var lastProcessedTapAt: Double {
        get { UserDefaults.standard.double(forKey: "lastTapAt_\(roomCode)_\(partnerSlot)") }
        set { UserDefaults.standard.set(newValue, forKey: "lastTapAt_\(roomCode)_\(partnerSlot)") }
    }

    private func startListeningForTaps() {
        guard !roomCode.isEmpty else { return }
        let tapPath = db.child("rooms").child(roomCode).child("taps").child(partnerSlot)
        tapObserverHandle = tapPath.observe(.value) { [weak self] (snapshot: DataSnapshot) in
            guard let self,
                  let dict     = snapshot.value as? [String: Any],
                  let rawValue = dict["pattern"] as? String,
                  let pattern  = TapPattern(rawValue: rawValue),
                  let sentAt   = dict["sentAt"] as? Double else { return }

            // Only act on taps we haven't processed before. This replaces the old
            // "age < 30s" guard, which dropped any tap that arrived while this device
            // wasn't actively listening (app backgrounded/closed) — that's why
            // received taps never made it into the recipient's history.
            guard sentAt > self.lastProcessedTapAt else { return }
            self.lastProcessedTapAt = sentAt

            let message   = dict["message"]   as? String
            let intervals = dict["intervals"] as? [Double]

            // Fresh taps (last 30s) also trigger real-time effects: banner, haptics,
            // notification, Watch. Older "catch-up" taps are still recorded into
            // history below, but don't buzz when you finally open the app.
            let age = Date().timeIntervalSince(Date(timeIntervalSince1970: sentAt / 1000))
            let isFresh = age < 30

            DispatchQueue.main.async {
                // Always record the tap into history, fresh or not.
                let partnerName = UserDefaults.standard.string(forKey: "partner_name") ?? ""
                let senderName = partnerName.isEmpty ? "Her" : partnerName
                let tapLabel = pattern == .custom
                    ? (message?.isEmpty == false ? message! : "Custom")
                    : pattern.label
                self.recordTap(sender: senderName, label: tapLabel)
                self.updateLiveActivity()

                self.persist(HeartEvent(
                    type: .tap,
                    tapPattern: pattern.rawValue,
                    tapMessage: message,
                    myBPM: self.currentMyBPM,
                    partnerBPM: self.partnerBPM,
                    isSent: false
                ))

                guard isFresh else { return }

                self.receivedTapMessage      = message
                self.receivedCustomIntervals = intervals
                self.tapClearTimer?.invalidate()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    self.receivedTap = pattern
                }
                self.tapClearTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        self?.receivedTap = nil
                    }
                }

                // Fire Watch haptics directly — works even when app is backgrounded
                // because this runs from the Firebase listener, not SwiftUI's onReceive.
                self.onTapReceived?(pattern, message, intervals)

                NotificationManager.shared.notifyTapReceived(pattern, message: message)
            }
        }
    }

    // MARK: - Uploading My Heart Rate

    // Called automatically by HealthManager every time a new reading arrives.
    // Writes {bpm, updatedAt} to your slot in Firebase.
    func uploadMyHeartRate(_ bpm: Double) {
        guard isPaired, !roomCode.isEmpty else { return }

        let data: [String: Any] = [
            "bpm": bpm,
            "updatedAt": ServerValue.timestamp()
        ]

        print("[Heartbeat] Writing \(Int(bpm)) BPM → room \(roomCode) slot \(mySlot)")
        lastBPMWritten = bpm
        // updateChildValues (not setValue) so the BPM write merges into the slot
        // instead of overwriting it — preserves push tokens, prefs, displayName.
        db.child("rooms").child(roomCode).child("slots").child(mySlot).updateChildValues(data)
    }

    // MARK: - Listening for Partner's Heart Rate

    // Subscribes to your partner's slot. Firebase calls the handler immediately with
    // the current value, then again every time they upload a new reading.
    private func startListeningForPartner() {
        guard !roomCode.isEmpty else { return }
        // Bail out if already listening — prevents duplicate observers if called twice
        guard partnerObserverHandle == nil else { return }

        let partnerPath = db.child("rooms").child(roomCode).child("slots").child(partnerSlot)

        print("[Heartbeat] Started listening → room \(roomCode) slot \(partnerSlot) (my slot: \(mySlot))")
        startListeningForTaps()

        partnerObserverHandle = partnerPath.observe(.value) { [weak self] snapshot in
            guard let self else { return }
            DispatchQueue.main.async {
                self.partnerConnected = snapshot.exists()
                if !snapshot.exists() {
                    self.partnerBPM = 0
                    self.partnerLastUpdated = nil
                    self.partnerBeatTimer?.invalidate()
                }
            }
            guard let dict = snapshot.value as? [String: Any] else {
                print("[Heartbeat] Listener fired — room \(self.roomCode) slot \(self.partnerSlot) — no BPM data")
                return
            }

            // Auto-populate partner name from their slot
            if let name = dict["displayName"] as? String, !name.isEmpty {
                DispatchQueue.main.async {
                    UserDefaults.standard.set(name, forKey: "partner_name")
                }
            }

            guard let bpm = dict["bpm"] as? Double else { return }
            print("[Heartbeat] Received \(Int(bpm)) BPM ← room \(self.roomCode) slot \(self.partnerSlot)")

            let serverTs = dict["updatedAt"] as? Double

            DispatchQueue.main.async {
                self.partnerBPM = bpm
                if let ts = serverTs {
                    self.partnerLastUpdated = Date(timeIntervalSince1970: ts / 1000)
                }
                self.restartPartnerBeatTimer()
                self.updateLiveActivity()
                if bpm > 120 {
                    let name = UserDefaults.standard.string(forKey: "partner_name")?.isEmpty == false
                        ? UserDefaults.standard.string(forKey: "partner_name")! : "Her"
                    NotificationManager.shared.notifyHeartRateSpike(who: name, bpm: bpm)
                }
            }
        }
    }

    // MARK: - Partner Beat Timer

    // Same concept as HealthManager's beat timer — fires once per heartbeat interval
    // and drives the partner's heart animation + your haptic feedback.
    private func restartPartnerBeatTimer() {
        partnerBeatTimer?.invalidate()
        guard partnerBPM > 0 else { return }

        let interval = 60.0 / partnerBPM

        partnerBeatTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.partnerIsBeat = true
            self.partnerBeatCount += 1    // Incrementing this fires .sensoryFeedback in views

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
                self.partnerIsBeat = false
            }
        }
    }

    // MARK: - Persistence

    // Random 6-char code, avoiding visually ambiguous characters (0/O, 1/I)
    func generateCode() -> String {
        let chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        return String((0..<6).map { _ in chars.randomElement()! })
    }

    private func slotPresenceData() -> [String: Any] {
        var data: [String: Any] = ["joinedAt": ServerValue.timestamp()]
        if let name = UserDefaults.standard.string(forKey: "my_name"), !name.isEmpty {
            data["displayName"] = name
        }
        data["push"] = pushInfoData()
        return data
    }

    // Push tokens + notification preferences written to our slot. Cloud
    // Functions read the PARTNER slot's `push.fcmToken` (and `push.prefs`) to
    // decide whether and where to send a remote notification.
    private func pushInfoData() -> [String: Any] {
        var data: [String: Any] = [
            "prefs": [
                "taps":   UserDefaults.standard.bool(forKey: "notif_taps_enabled"),
                "spikes": UserDefaults.standard.bool(forKey: "notif_spikes_enabled"),
            ]
        ]
        if let token = PushTokenStore.shared.fcmToken { data["fcmToken"] = token }
        if let la = PushTokenStore.shared.liveActivityUpdateToken { data["laUpdateToken"] = la }
        if let start = PushTokenStore.shared.liveActivityStartToken { data["laStartToken"] = start }
        // Which APNs environment this build's tokens belong to, so Cloud
        // Functions send Live Activity pushes to the matching APNs host.
        // Debug builds (run from Xcode) use the sandbox; TestFlight/App Store
        // builds use production.
        #if DEBUG
        data["apnsEnv"] = "sandbox"
        #else
        data["apnsEnv"] = "production"
        #endif
        return data
    }

    // Re-writes just the push subtree of our slot. Safe to call any time a
    // token refreshes or notification settings change; no-ops if not paired.
    func uploadPushInfo() {
        guard isPaired, !roomCode.isEmpty, !mySlot.isEmpty else { return }
        db.child("rooms").child(roomCode).child("slots").child(mySlot)
            .child("push").setValue(pushInfoData())
    }

    private func savePairing() {
        UserDefaults.standard.set(roomCode, forKey: "heartbeat_roomCode")
        UserDefaults.standard.set(mySlot,   forKey: "heartbeat_mySlot")
    }

    private func loadPairingFromStorage() {
        guard let code = UserDefaults.standard.string(forKey: "heartbeat_roomCode"),
              let slot = UserDefaults.standard.string(forKey: "heartbeat_mySlot"),
              !code.isEmpty else { return }

        // Verify the room still exists before restoring — it may have been deleted
        // if the partner regenerated their code or the room was cleaned up.
        print("[Heartbeat] loadPairingFromStorage — saved code: \(code), saved slot: \(slot)")
        db.child("rooms").child(code).child("created").observeSingleEvent(of: .value) { [weak self] snapshot in
            guard let self else { return }
            DispatchQueue.main.async {
                // If the user already paired via the UI while this async check was in-flight,
                // do NOT overwrite their slot/roomCode — that's the race condition that causes
                // each person to see their own heart rate as "them".
                guard !self.isPaired else {
                    print("[Heartbeat] loadPairingFromStorage — ignoring result, already paired via UI (mySlot: \(self.mySlot), roomCode: \(self.roomCode))")
                    return
                }
                if snapshot.exists() {
                    self.roomCode = code
                    self.mySlot = slot
                    self.isPaired = true
                    print("[Heartbeat] Restored pairing — mySlot: \(slot), partnerSlot: \(slot == "A" ? "B" : "A"), roomCode: \(code)")
                    self.db.child("rooms").child(code).child("slots").child(slot).updateChildValues(self.slotPresenceData())
                    self.startListeningForPartner()
                    self.startLiveActivity()
                } else {
                    print("[Heartbeat] Room \(code) no longer exists — clearing saved pairing")
                    UserDefaults.standard.removeObject(forKey: "heartbeat_roomCode")
                    UserDefaults.standard.removeObject(forKey: "heartbeat_mySlot")
                }
            }
        }
    }

    // MARK: - Live Activity

    func startLiveActivity() {
        let authInfo = ActivityAuthorizationInfo()
        let enabled = authInfo.areActivitiesEnabled
        print("[LiveActivity] areActivitiesEnabled: \(enabled)")
        liveActivityState = enabled ? "enabled, attempting..." : "DISABLED in Settings"
        guard enabled else { return }

        // Guard BEFORE stale cleanup so a second call (e.g. from setup()) doesn't
        // accidentally end the activity we just created on the first call.
        guard liveActivity == nil else {
            liveActivityState = "already running (\(liveActivity!.id.prefix(8)))"
            return
        }

        // End any stale activities from a previous session / schema change.
        let stale = Activity<HeartbeatActivityAttributes>.activities
        if !stale.isEmpty {
            print("[LiveActivity] Ending \(stale.count) stale activity/activities")
            for a in stale { Task { await a.end(dismissalPolicy: .immediate) } }
        }
        let myName      = UserDefaults.standard.string(forKey: "my_name")      ?? ""
        let partnerName = UserDefaults.standard.string(forKey: "partner_name") ?? ""
        let attrs = HeartbeatActivityAttributes(roomCode: roomCode, myName: myName, partnerName: partnerName)
        let state = HeartbeatActivityAttributes.ContentState(
            myBPM: currentMyBPM, partnerBPM: partnerBPM,
            isPaired: true,
            recentTaps: recentTaps
        )
        do {
            // pushType: .token lets the server UPDATE this activity via APNs even
            // when the app isn't running. Local update()/end() still work too.
            let activity = try Activity.request(
                attributes: attrs,
                content: .init(state: state, staleDate: nil),
                pushType: .token
            )
            liveActivity = activity
            liveActivityState = "running (\(activity.id.prefix(8)))"
            print("[LiveActivity] Started: \(activity.id) state=\(activity.activityState)")
            Task {
                for await s in activity.activityStateUpdates {
                    print("[LiveActivity] State → \(s)")
                    await MainActor.run { self.liveActivityState = "state: \(s)" }
                }
            }
            // Stream this activity's push-update token to the server.
            Task {
                for await tokenData in activity.pushTokenUpdates {
                    PushTokenStore.shared.updateLiveActivityUpdateToken(tokenData.hexString)
                }
            }
        } catch {
            liveActivityState = "FAILED: \(error.localizedDescription)"
            print("[LiveActivity] request failed: \(error)")
        }
    }

    // MARK: - History persistence

    // Writes a HeartEvent straight into the shared SwiftData store, then trims
    // anything older than 7 days. Going direct (rather than through a UI-set
    // callback) means taps still record when the app is woken in the background
    // by HealthKit — when no view, and therefore no onAppear, ever runs.
    // Must be called on the main thread (all current callers already are);
    // assumeIsolated asserts that so we can touch the main-actor mainContext.
    func persist(_ event: HeartEvent) {
        MainActor.assumeIsolated {
            let ctx = sharedModelContainer.mainContext
            event.roomCode = roomCode
            ctx.insert(event)
            try? ctx.save()

            let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: .now)!
            let descriptor = FetchDescriptor<HeartEvent>(predicate: #Predicate { $0.timestamp < cutoff })
            if let old = try? ctx.fetch(descriptor) {
                old.forEach { ctx.delete($0) }
                try? ctx.save()
            }
        }
    }

    private func recordTap(sender: String, label: String) {
        let entry = TapEntry(sender: sender, label: label, time: Date().timeIntervalSince1970)
        recentTaps.insert(entry, at: 0)
        if recentTaps.count > 3 { recentTaps = Array(recentTaps.prefix(3)) }
    }

    func updateLiveActivity() {
        guard let activity = liveActivity else { return }
        let state = HeartbeatActivityAttributes.ContentState(
            myBPM: currentMyBPM,
            partnerBPM: partnerBPM,
            isPaired: isPaired,
            recentTaps: recentTaps
        )
        let content = ActivityContent(state: state, staleDate: nil)
        Task { await activity.update(content) }
    }

    func endLiveActivity() {
        for activity in Activity<HeartbeatActivityAttributes>.activities {
            Task { await activity.end(dismissalPolicy: .immediate) }
        }
        liveActivity = nil
        recentTaps = []
        // The per-activity update token is now invalid; drop it so the server
        // doesn't push to a dead activity. (The push-to-start token persists.)
        PushTokenStore.shared.updateLiveActivityUpdateToken(nil)
    }

    // MARK: - Spike detection (called from heartbeatApp on BPM updates)

    func checkForSpike(myBPM: Double) {
        currentMyBPM = myBPM
        updateLiveActivity()
        if myBPM > 120 {
            let myLabel = UserDefaults.standard.string(forKey: "my_name")?.isEmpty == false
                ? UserDefaults.standard.string(forKey: "my_name")! : "Your"
            NotificationManager.shared.notifyHeartRateSpike(who: myLabel, bpm: myBPM)
        }
    }

    // MARK: - Stale partner check (call periodically from heartbeatApp)

    func checkPartnerStaleness() {
        guard isPaired, let last = partnerLastUpdated else { return }
        if Date().timeIntervalSince(last) > 300 {   // 5 min
            NotificationManager.shared.notifyConnectionLost()
        }
    }

    deinit {
        partnerBeatTimer?.invalidate()
        tapClearTimer?.invalidate()
    }
}
