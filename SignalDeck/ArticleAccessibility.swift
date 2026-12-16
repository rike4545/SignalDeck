//
//  ArticleAccessibility.swift
//  SignalDeck
//
//  Spoken descriptions for story rows. VoiceOver reads the article title,
//  source, age, summary and state, and skips the decorative icons, chips
//  and separators in each row.
//

import Foundation

enum ArticleAccessibility {
    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    /// Title, source, age, and summary, in the order a listener needs them.
    static func label(title: String, source: String, date: Date, summary: String?) -> String {
        var parts = [title, source, relative.localizedString(for: date, relativeTo: Date())]
        if let summary, !summary.isEmpty {
            parts.append(summary)
        }
        return parts.joined(separator: ". ")
    }

    /// Read or unread, and saved if it is saved.
    static func state(isRead: Bool, isSaved: Bool) -> String {
        var parts = [isRead ? "Read" : "Unread"]
        if isSaved {
            parts.append("Saved")
        }
        return parts.joined(separator: ", ")
    }
}
