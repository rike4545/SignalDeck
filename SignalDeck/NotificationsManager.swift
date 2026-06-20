//
//  NotificationsManager.swift
//  SignalDeck
//
//  Local notifications (opt-in) for high-signal headlines.
//
//  Swift 6 • iOS 17+
//

import Foundation
import Combine
import UserNotifications

@MainActor
final class NotificationsManager: ObservableObject {

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                let ok = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                await refreshAuthorizationStatus()
                return ok
            } catch {
                await refreshAuthorizationStatus()
                return false
            }
        @unknown default:
            return false
        }
    }

    /// Fire-and-forget convenience. Will no-op if permission is denied.
    func notify(headlineTitle: String, sourceName: String?, urlString: String?) async {
        guard await requestAuthorizationIfNeeded() else { return }

        let content = UNMutableNotificationContent()
        content.title = headlineTitle
        if let s = sourceName, !s.isEmpty { content.subtitle = s }
        if let u = urlString, !u.isEmpty { content.userInfo["url"] = u }
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)

        do { try await UNUserNotificationCenter.current().add(req) } catch { }
    }
}
