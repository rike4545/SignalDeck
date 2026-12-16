//
//  HomeFilters.swift
//  SignalDeck
//
//  Filter options for the Home feed.
//
//  Swift 6 • iOS 17+
//

import Foundation

/// How far back Home looks, measured from each story's publish time (or fetch time when unknown).
enum TimeWindow: String, CaseIterable, Identifiable, Hashable, Sendable {
    case anyTime
    case last24Hours
    case last3Days
    case lastWeek

    var id: String { rawValue }

    var title: String {
        switch self {
        case .anyTime: return "Any time"
        case .last24Hours: return "Last 24 hours"
        case .last3Days: return "Last 3 days"
        case .lastWeek: return "Last 7 days"
        }
    }

    /// Stories older than this are hidden. nil means no limit.
    var maxAge: TimeInterval? {
        switch self {
        case .anyTime: return nil
        case .last24Hours: return 24 * 60 * 60
        case .last3Days: return 3 * 24 * 60 * 60
        case .lastWeek: return 7 * 24 * 60 * 60
        }
    }

    func cutoff(relativeTo now: Date) -> Date? {
        maxAge.map { now.addingTimeInterval(-$0) }
    }
}
