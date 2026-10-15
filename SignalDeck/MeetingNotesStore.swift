// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import Observation

enum MeetingNoteStatus: String, CaseIterable, Codable, Identifiable {
    case planned = "Planned"
    case inProgress = "Active"
    case filed = "Filed"

    var id: String { rawValue }

    var localizedTitle: String {
        L10n.tr(rawValue)
    }

    var icon: String {
        switch self {
        case .planned:
            return "calendar"
        case .inProgress:
            return "square.and.pencil"
        case .filed:
            return "checkmark.seal"
        }
    }
}

enum MeetingType: String, CaseIterable, Codable, Identifiable {
    case townBoard = "Town Board"
    case publicHearing = "Public Hearing"
    case planningBoard = "Planning Board"
    case zoningBoard = "Zoning Board"
    case workSession = "Work Session"
    case other = "Other"

    var id: String { rawValue }

    var localizedTitle: String {
        L10n.tr(rawValue)
    }

    var icon: String {
        switch self {
        case .townBoard:
            return "building.columns"
        case .publicHearing:
            return "person.3"
        case .planningBoard:
            return "map"
        case .zoningBoard:
            return "square.3.layers.3d"
        case .workSession:
            return "briefcase"
        case .other:
            return "note.text"
        }
    }

    var template: String {
        switch self {
        case .townBoard:
            return L10n.tr(
                """
                Agenda:

                Attendance:

                Key motions:

                Votes:

                Public comment:

                Follow-up:
                """
            )
        case .publicHearing:
            return L10n.tr(
                """
                Hearing topic:

                Start time:

                Speakers:

                Key statements:

                Questions from the board:

                Outcome / next step:
                """
            )
        case .planningBoard:
            return L10n.tr(
                """
                Project / application:

                Applicant remarks:

                Board questions:

                Public comment:

                Determination / next meeting:
                """
            )
        case .zoningBoard:
            return L10n.tr(
                """
                Variance / appeal:

                Property:

                Applicant remarks:

                Board questions:

                Public comment:

                Determination / next step:
                """
            )
        case .workSession:
            return L10n.tr(
                """
                Topics discussed:

                Open questions:

                Direction given:

                Follow-up items:
                """
            )
        case .other:
            return L10n.tr(
                """
                Subject:

                Notes:

                Follow-up:
                """
            )
        }
    }
}

struct MeetingNote: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var meetingType: MeetingType
    var status: MeetingNoteStatus
    var location: String
    var date: Date
    var takeaway: String
    var followUp: String
    var reminderEnabled: Bool
    var reminderDate: Date?
    var body: String
    var isPinned: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "",
        meetingType: MeetingType = .publicHearing,
        status: MeetingNoteStatus = .planned,
        location: String = "",
        date: Date = .now,
        takeaway: String = "",
        followUp: String = "",
        reminderEnabled: Bool = false,
        reminderDate: Date? = nil,
        body: String = MeetingType.publicHearing.template,
        isPinned: Bool = false,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.meetingType = meetingType
        self.status = status
        self.location = location
        self.date = date
        self.takeaway = takeaway
        self.followUp = followUp
        self.reminderEnabled = reminderEnabled
        self.reminderDate = reminderDate
        self.body = body
        self.isPinned = isPinned
        self.updatedAt = updatedAt
    }

    var shareText: String {
        """
        \(title.isEmpty ? meetingType.localizedTitle : title)
        \(meetingType.localizedTitle)
        \(status.localizedTitle)
        \(date.formatted(date: .abbreviated, time: .shortened))
        \(location.isEmpty ? "" : location)
        \(takeaway.isEmpty ? "" : "\n\(L10n.tr("Key takeaway:")) \(takeaway)")
        \(followUp.isEmpty ? "" : "\n\(L10n.tr("Follow-up:")) \(followUp)")

        \(body)
        """
    }

    var bodyPreview: String {
        body
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasMeaningfulContent: Bool {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !takeaway.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if reminderEnabled { return true }
        if isPinned { return true }
        if status != .planned { return true }

        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTemplate = meetingType.template.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmedBody.isEmpty && trimmedBody != trimmedTemplate
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case meetingType
        case status
        case location
        case date
        case takeaway
        case followUp
        case reminderEnabled
        case reminderDate
        case body
        case isPinned
        case updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        meetingType = try container.decodeIfPresent(MeetingType.self, forKey: .meetingType) ?? .publicHearing
        status = try container.decodeIfPresent(MeetingNoteStatus.self, forKey: .status) ?? .planned
        location = try container.decodeIfPresent(String.self, forKey: .location) ?? ""
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? .now
        takeaway = try container.decodeIfPresent(String.self, forKey: .takeaway) ?? ""
        followUp = try container.decodeIfPresent(String.self, forKey: .followUp) ?? ""
        reminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderDate = try container.decodeIfPresent(Date.self, forKey: .reminderDate)
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? meetingType.template
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

@MainActor
@Observable
final class MeetingNotesStore {
    private(set) var notes: [MeetingNote] = []

    private let defaults: UserDefaults
    private let storageKey: String
    private let reminderManager: any MeetingNoteReminderScheduling

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "meeting_notes_store",
        reminderManager: any MeetingNoteReminderScheduling = MeetingNoteReminderManager.shared
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.reminderManager = reminderManager
        load()
    }

    var liveCount: Int {
        notes.filter { $0.status == .inProgress }.count
    }

    var pinnedCount: Int {
        notes.filter(\.isPinned).count
    }

    var followUpCount: Int {
        notes.filter { !$0.followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    var reminderCount: Int {
        notes.filter { $0.reminderEnabled && $0.reminderDate != nil }.count
    }

    func makeDraftNote(meetingType: MeetingType = .publicHearing) -> MeetingNote {
        MeetingNote(
            title: "",
            meetingType: meetingType,
            date: .now,
            body: meetingType.template
        )
    }

    func update(_ note: MeetingNote) {
        var updated = note
        updated.updatedAt = .now

        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = updated
        } else {
            guard updated.hasMeaningfulContent else { return }
            notes.insert(updated, at: 0)
        }

        sortNotes()
        persist()
        Task {
            await reminderManager.syncReminder(for: updated)
        }
    }

    func saveDraftIfNeeded(_ note: MeetingNote) {
        guard note.hasMeaningfulContent else { return }
        update(note)
    }

    func delete(_ note: MeetingNote) {
        notes.removeAll { $0.id == note.id }
        persist()
        Task {
            await reminderManager.removeReminder(for: note)
        }
    }

    func togglePin(_ note: MeetingNote) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index].isPinned.toggle()
        notes[index].updatedAt = .now
        sortNotes()
        persist()
    }

    private func sortNotes() {
        notes.sort {
            if $0.isPinned != $1.isPinned {
                return $0.isPinned && !$1.isPinned
            }
            return $0.updatedAt > $1.updatedAt
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([MeetingNote].self, from: data) else {
            notes = []
            return
        }

        notes = Self.uniqueNotes(from: decoded)
        sortNotes()
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(notes) else { return }
        defaults.set(encoded, forKey: storageKey)
    }

    private static func uniqueNotes(from notes: [MeetingNote]) -> [MeetingNote] {
        var seen = Set<UUID>()
        return notes.filter { seen.insert($0.id).inserted }
    }
}
