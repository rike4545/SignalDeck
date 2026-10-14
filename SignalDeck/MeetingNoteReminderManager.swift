// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation
import UserNotifications

protocol MeetingNoteReminderScheduling: Sendable {
    func syncReminder(for note: MeetingNote) async
    func removeReminder(for note: MeetingNote) async
}

actor MeetingNoteReminderManager {
    static let shared = MeetingNoteReminderManager()

    private let center = UNUserNotificationCenter.current()

    func syncReminder(for note: MeetingNote) async {
        await removeReminder(for: note)

        guard note.reminderEnabled,
              let reminderDate = note.reminderDate,
              reminderDate > .now,
              !note.followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        let granted = await requestAuthorizationIfNeeded()
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = note.title.isEmpty ? note.meetingType.rawValue : note.title
        content.body = note.followUp
        content.sound = .default

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: reminderDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: note.id.uuidString,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
        } catch {
            // Ignore local scheduling failures; the note still persists.
        }
    }

    func removeReminder(for note: MeetingNote) async {
        center.removePendingNotificationRequests(withIdentifiers: [note.id.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [note.id.uuidString])
    }

    private func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }
}

extension MeetingNoteReminderManager: MeetingNoteReminderScheduling {}
