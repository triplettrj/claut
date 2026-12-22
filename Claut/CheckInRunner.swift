import BackgroundTasks
import Foundation

/// Asks the daily check-in questions. iOS decides exactly when background work runs, so times are approximate.
@MainActor
enum CheckInRunner {
    nonisolated static let taskID = (Bundle.main.bundleIdentifier ?? "") + ".checkins"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: .main) { task in
            MainActor.assumeIsolated {
                runDue()
                schedule()
            }
            // The question itself continues in the background URLSession.
            task.setTaskCompleted(success: true)
        }
    }

    static func runDue(now: Date = Date()) {
        let settings = Settings.shared
        guard settings.isSetUp else { return }
        for index in settings.checkIns.indices where settings.checkIns[index].isDue(at: now) {
            settings.checkIns[index].lastRun = now
            ChatStore.shared.send(settings.checkIns[index].prompt, origin: .checkIn)
        }
    }

    static func schedule(now: Date = Date()) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        guard let next = Settings.shared.checkIns.compactMap({ $0.next(after: now) }).min() else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = next
        try? BGTaskScheduler.shared.submit(request)
    }
}
