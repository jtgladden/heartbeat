import Foundation
import HealthKit

class WatchHealthManager: NSObject, ObservableObject {

    let healthStore = HKHealthStore()

    @Published var heartRate: Double = 0
    @Published var isBeat: Bool = false
    @Published var isSessionRunning = false

    var onHeartRateUpdate: ((Double) -> Void)?

    private var observerQuery: HKObserverQuery?
    private var beatTimer: Timer?

    // MARK: - Authorization + Start

    func requestAuthorizationAndStart() {
        let heartRateType = HKQuantityType(.heartRate)
        // Read-only — no workout session, so no need to share anything
        healthStore.requestAuthorization(toShare: [], read: [heartRateType]) { success, _ in
            guard success else { return }
            DispatchQueue.main.async {
                self.startObserving()
                self.isSessionRunning = true
            }
        }
    }

    private func startObserving() {
        let heartRateType = HKQuantityType(.heartRate)

        // Deliver updates as soon as new samples arrive, even in background
        healthStore.enableBackgroundDelivery(for: heartRateType, frequency: .immediate) { _, _ in }

        observerQuery = HKObserverQuery(sampleType: heartRateType, predicate: nil) { [weak self] _, _, error in
            guard error == nil else { return }
            self?.fetchLatestHeartRate()
        }
        healthStore.execute(observerQuery!)

        // Fetch immediately so the display isn't blank on first launch
        fetchLatestHeartRate()
    }

    private func fetchLatestHeartRate() {
        let heartRateType = HKQuantityType(.heartRate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
        let query = HKSampleQuery(sampleType: heartRateType, predicate: nil, limit: 1, sortDescriptors: [sort]) { [weak self] _, samples, _ in
            guard let sample = samples?.first as? HKQuantitySample else { return }
            let bpm = sample.quantity.doubleValue(for: HKUnit(from: "count/min"))
            guard bpm > 0 else { return }
            DispatchQueue.main.async {
                self?.heartRate = bpm
                self?.restartBeatTimer()
                self?.onHeartRateUpdate?(bpm)
            }
        }
        healthStore.execute(query)
    }

    func stopWorkout() {
        if let q = observerQuery { healthStore.stop(q) }
        beatTimer?.invalidate()
        DispatchQueue.main.async { self.isSessionRunning = false }
    }

    // MARK: - Beat timer (drives heart animation for MY heart)

    private func restartBeatTimer() {
        beatTimer?.invalidate()
        guard heartRate > 0 else { return }
        let interval = 60.0 / heartRate
        beatTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.isBeat = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.isBeat = false }
        }
    }

    deinit { beatTimer?.invalidate() }
}
