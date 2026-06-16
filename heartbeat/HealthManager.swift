// HealthManager.swift
// The brain of the app. Handles all HealthKit communication and drives
// the beat timer that syncs animations + haptics to the real heart rate.

import Foundation
import HealthKit

// ObservableObject lets SwiftUI views subscribe to this class.
// Any @Published property change automatically triggers a UI redraw.
class HealthManager: ObservableObject {

    // The gateway to all health data on the device
    let healthStore = HKHealthStore()

    // @Published = "tell all watching views to redraw when this changes"
    @Published var heartRate: Double = 0       // Current BPM from Apple Watch
    @Published var lastUpdated: Date?          // Timestamp of most recent reading
    @Published var isAuthorized = false        // Did the user grant HealthKit access?

    // These two drive the animated heart and haptic feedback in views.
    // isBeat pulses true for 200ms on every heartbeat.
    // beatCount increments each beat — views use it to trigger .sensoryFeedback.
    @Published var isBeat: Bool = false
    @Published var beatCount: Int = 0
    @Published var isRefreshing: Bool = false    // True while a fetch is in-flight

    // Set by heartbeatApp after both managers are created.
    // HealthManager calls uploadMyHeartRate() on this whenever a new reading arrives.
    var firebaseManager: FirebaseManager?

    private var observerQuery: HKObserverQuery?  // Persistent live-data listener
    private var beatTimer: Timer?                // Fires once per simulated beat

    init() {
        if UserDefaults.standard.bool(forKey: "onboarding_complete") {
            Task { await requestHealthAccess() }
        }
    }

    // Called from onboarding and from init(). Async so callers can await the
    // dialog dismissal before advancing UI (prevents page-transition race).
    func requestHealthAccess() async {
        let heartRateType = HKQuantityType(.heartRate)
        do {
            try await healthStore.requestAuthorization(toShare: [], read: [heartRateType])
            await MainActor.run { isAuthorized = true }
            fetchLatestHeartRate()
            startHeartRateObserver()
        } catch {
            print("HealthKit authorization failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Heart Rate Fetching

    // Grabs the single most recent heart rate sample from HealthKit.
    // Called on launch and every time the observer detects new data.
    func fetchLatestHeartRate() {
        DispatchQueue.main.async { self.isRefreshing = true }

        let heartRateType = HKQuantityType(.heartRate)

        // Sort newest-first so limit:1 gives us the latest reading
        let sortByDate = NSSortDescriptor(
            key: HKSampleSortIdentifierStartDate,
            ascending: false
        )

        let query = HKSampleQuery(
            sampleType: heartRateType,
            predicate: nil,    // nil = no date filter, search all time
            limit: 1,
            sortDescriptors: [sortByDate]
        ) { [weak self] _, samples, error in
            guard let self else { return }

            guard let sample = samples?.first as? HKQuantitySample, error == nil else {
                print("No heart rate data yet — wear your Apple Watch and check that it has taken a reading.")
                DispatchQueue.main.async { self.isRefreshing = false }
                return
            }

            // Heart rate is stored as beats per minute in HealthKit
            let bpm = sample.quantity.doubleValue(for: HKUnit(from: "count/min"))

            // HealthKit callbacks run on background threads — switch to main before UI updates
            DispatchQueue.main.async {
                self.heartRate = bpm
                self.lastUpdated = sample.endDate
                self.isRefreshing = false
                self.restartBeatTimer()
                self.firebaseManager?.uploadMyHeartRate(bpm)  // Sync to partner's device
            }
        }

        healthStore.execute(query)
    }

    // MARK: - Live Observer

    // HKObserverQuery stays active and calls our handler whenever new
    // heart rate data is written to HealthKit (e.g., when Apple Watch syncs).
    private func startHeartRateObserver() {
        let heartRateType = HKQuantityType(.heartRate)

        observerQuery = HKObserverQuery(
            sampleType: heartRateType,
            predicate: nil
        ) { [weak self] _, completionHandler, error in
            guard error == nil else { return }
            self?.fetchLatestHeartRate()
            // Must call completionHandler() to acknowledge the update
            completionHandler()
        }

        if let query = observerQuery {
            healthStore.execute(query)
        }

        // Wake the app in the background whenever the Watch writes a new HR sample.
        // Requires com.apple.developer.healthkit.background-delivery entitlement.
        healthStore.enableBackgroundDelivery(for: heartRateType, frequency: .immediate) { _, _ in }
    }

    // MARK: - Beat Timer

    // Creates a repeating timer that fires at the current heart rate's interval.
    // This drives the animated heart pulse and haptic feedback in sync with BPM.
    private func restartBeatTimer() {
        beatTimer?.invalidate()
        guard heartRate > 0 else { return }

        // 60 seconds ÷ BPM = seconds between beats
        // Example: 72 BPM → 60 / 72 = 0.833 seconds per beat
        let beatInterval = 60.0 / heartRate

        // scheduledTimer runs on the main run loop, which is correct for UI
        beatTimer = Timer.scheduledTimer(withTimeInterval: beatInterval, repeats: true) { [weak self] _ in
            guard let self else { return }

            self.isBeat = true       // Start the pulse animation
            self.beatCount += 1      // Incrementing this fires .sensoryFeedback in views

            // Reset the beat flag after 200ms (shorter than the beat interval)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
                self.isBeat = false
            }
        }
    }

    // MARK: - Cleanup

    deinit {
        if let query = observerQuery {
            healthStore.stop(query)
        }
        beatTimer?.invalidate()
    }
}
