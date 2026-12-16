//
//  DiscoveredFeedCandidate.swift
//  SignalDeck
//

import Foundation

struct DiscoveredFeedCandidate: Identifiable, Hashable {
    var id: UUID = UUID()

    /// The discovered feed/list URL
    var feedURL: String

    /// RSS / Atom / HTML list
    var type: SourceType

    /// 0...1 heuristic confidence
    var confidence: Double

    /// Human-friendly label
    var title: String

    /// Optional details for UI/debug
    var notes: String?

    /// True when the site's own HTML links to this feed. Such links are kept even if
    /// they could not be re-fetched during discovery. Guessed paths are not.
    var isDeclaredBySite: Bool = false

    // Compatibility helpers (in case older UI expects these names)
    var url: String { feedURL }
}
