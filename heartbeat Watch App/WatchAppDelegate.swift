import WatchKit

class WatchAppDelegate: NSObject, WKApplicationDelegate {

    // Held open while WatchConnectivityManager processes the message,
    // then completed so watchOS knows background work is done.
    private var connectivityTask: WKWatchConnectivityRefreshBackgroundTask?

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let task as WKWatchConnectivityRefreshBackgroundTask:
                // Keep alive — WatchConnectivityManager will call completeConnectivityTask()
                // after scheduling the haptic pattern.
                connectivityTask = task
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }

    func completeConnectivityTask() {
        connectivityTask?.setTaskCompletedWithSnapshot(false)
        connectivityTask = nil
    }
}
