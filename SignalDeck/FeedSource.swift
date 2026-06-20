//
//  FeedSource.swift
//  SignalDeck
//
//  Canonical SwiftData models.
//  + Source health/backoff fields (performance + diagnostics)
//  + Canonical behavior helpers (success/failure/backoff) — NO schema changes
//

import Foundation
import SwiftData

@Model
final class FeedSource {
    @Attribute(.unique) var id: UUID

    var name: String
    var homepageURL: String
    var feedURL: String
    var type: SourceType
    var enabled: Bool
    var defaultRegion: Region

    // Caching / health
    var etag: String?
    var lastModified: String?
    var lastFetchedAt: Date?

    // richer health
    var lastFetchSuccess: Bool?
    var lastHTTPStatus: Int?
    var lastErrorMessage: String?
    var lastSuccessAt: Date?

    // backoff
    var consecutiveFailures: Int
    var cooldownUntil: Date?

    init(
        id: UUID = UUID(),
        name: String,
        homepageURL: String,
        feedURL: String,
        type: SourceType,
        enabled: Bool = true,
        defaultRegion: Region
    ) {
        self.id = id
        self.name = name
        self.homepageURL = homepageURL
        self.feedURL = feedURL
        self.type = type
        self.enabled = enabled
        self.defaultRegion = defaultRegion

        self.etag = nil
        self.lastModified = nil
        self.lastFetchedAt = nil

        self.lastFetchSuccess = nil
        self.lastHTTPStatus = nil
        self.lastErrorMessage = nil
        self.lastSuccessAt = nil

        self.consecutiveFailures = 0
        self.cooldownUntil = nil
    }
}

// MARK: - Canonical “expected behavior” helpers

extension FeedSource {

    /// Whether we should attempt a fetch right now.
    /// - minimumInterval: small throttle to prevent hammering (manual refresh can bypass in your caller by passing 0).
    func shouldAttemptFetch(now: Date = Date(), minimumInterval: TimeInterval = 60 * 3) -> Bool {
        guard enabled else { return false }
        if let cooldownUntil, cooldownUntil > now { return false }
        if let lastFetchedAt, minimumInterval > 0, now.timeIntervalSince(lastFetchedAt) < minimumInterval { return false }
        return true
    }

    /// Call this when you start a fetch (even before you know if it succeeds).
    func markFetchAttempt(at date: Date = Date()) {
        lastFetchedAt = date
    }

    /// Call this on successful fetch + parse.
    func registerFetchSuccess(
        httpStatus: Int? = nil,
        etag: String? = nil,
        lastModified: String? = nil,
        at date: Date = Date()
    ) {
        lastFetchSuccess = true
        lastHTTPStatus = httpStatus
        lastErrorMessage = nil
        lastSuccessAt = date

        // Update cache validators if provided
        if let etag { self.etag = etag }
        if let lastModified { self.lastModified = lastModified }

        consecutiveFailures = 0
        cooldownUntil = nil
    }

    /// Call this on fetch OR parse failure.
    func registerFetchFailure(
        httpStatus: Int? = nil,
        message: String? = nil,
        at date: Date = Date()
    ) {
        lastFetchSuccess = false
        lastHTTPStatus = httpStatus
        lastErrorMessage = message

        consecutiveFailures = max(0, consecutiveFailures) + 1

        // Exponential backoff with a cap + small jitter.
        let cooldown = BackoffPolicy.cooldownSeconds(failures: consecutiveFailures)
        let jitter = cooldown * Double.random(in: 0.0...0.18)
        cooldownUntil = date.addingTimeInterval(cooldown + jitter)
    }

    /// Convenience: a short string you can show in UI/diagnostics.
    var statusSummary: String {
        if !enabled { return "Disabled" }
        if let cooldownUntil, cooldownUntil > Date() {
            return "Cooling down"
        }
        if lastFetchSuccess == true {
            return "OK"
        }
        if lastFetchSuccess == false {
            return "Error"
        }
        return "Unknown"
    }

    private enum BackoffPolicy {
        /// Tuned to “news feeds”: short initial cooloffs, aggressive cap.
        static func cooldownSeconds(failures: Int) -> TimeInterval {
            // failures: 1 -> 2m, 2 -> 4m, 3 -> 8m, ... cap at 6h
            let base: TimeInterval = 120
            let cappedFailures = min(max(failures, 1), 12)
            let seconds = base * pow(2.0, Double(cappedFailures - 1))
            return min(seconds, 6 * 60 * 60)
        }
    }
}

@Model
final class Headline {
    @Attribute(.unique) var id: UUID

    var title: String
    var url: String
    var domain: String

    var summary: String?
    var imageURL: String?

    // User note used by BriefingView
    var note: String?

    // Denormalized source fields for fast UI
    var sourceID: UUID
    var sourceName: String
    var sourceRegion: Region

    var publishedAt: Date?
    var fetchedAt: Date

    var isRead: Bool
    var isSaved: Bool

    init(
        id: UUID = UUID(),
        title: String,
        url: String,
        domain: String,
        summary: String? = nil,
        imageURL: String? = nil,
        note: String? = nil,
        sourceID: UUID,
        sourceName: String,
        sourceRegion: Region,
        publishedAt: Date? = nil,
        fetchedAt: Date = Date(),
        isRead: Bool = false,
        isSaved: Bool = false
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.domain = domain
        self.summary = summary
        self.imageURL = imageURL
        self.note = note
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.sourceRegion = sourceRegion
        self.publishedAt = publishedAt
        self.fetchedAt = fetchedAt
        self.isRead = isRead
        self.isSaved = isSaved
    }
}

extension Headline {
    /// Canonical sort time: use publish date if present, otherwise when we fetched it.
    var sortTimestamp: Date { publishedAt ?? fetchedAt }
}
