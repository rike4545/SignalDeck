//
//  BackgroundRefresh.swift
//  SignalDeck
//
//  BGAppRefreshTask integration.
//  Make sure to add the task identifier to Info.plist (BGTaskSchedulerPermittedIdentifiers)
//  and enable "Background fetch".
//
//  Swift 6 • iOS 17+
//

import Foundation
import BackgroundTasks
import SwiftData

enum BackgroundRefresh {
    static let taskID = "com.bryan.SignalDeck.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(task: refreshTask)
        }
    }

    static func schedule(afterMinutes minutes: Int = 30) {
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = Calendar.current.date(byAdding: .minute, value: minutes, to: Date())
        do { try BGTaskScheduler.shared.submit(req) } catch { }
    }

    private static func handle(task: BGAppRefreshTask) {
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            let success = await runRefreshPipeline()
            task.setTaskCompleted(success: success)
            schedule(afterMinutes: 45)
        }
    }

    private static func runRefreshPipeline() async -> Bool {
        // The same store file the app uses. openStore() never quarantines, so a
        // background launch cannot move files out from under the app.
        guard let container = try? SignalDeckStorage.openStore() else { return false }
        let context = ModelContext(container)
        let store = SignalDeckStore()
        await store.refreshAll(context: context)
        return true
    }
}
