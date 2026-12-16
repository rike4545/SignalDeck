//
//  ParsedHeadline.swift
//  SignalDeck
//
//  Plain values produced by the feed parsers. Nothing here depends on SwiftData,
//  so parsers can run and be tested without a store. Fetching lives in FeedIngestor.swift.
//
//  Swift 6 • iOS 17+
//

import Foundation

/// The parts of a source that parsers need.
struct FeedSourceRef: Sendable, Hashable {
    let id: UUID
    let name: String
    let defaultRegion: Region
}

struct ParsedHeadline: Sendable {
    let title: String
    let url: String
    let domain: String
    let publishedAt: Date?

    let sourceID: UUID
    let sourceName: String
    let sourceDefaultRegion: Region

    let summary: String?
    let imageURL: String?
}

// Health update emitted for every fetch attempt.
struct SourceHealthUpdate: Sendable {
    let sourceID: UUID
    let fetchedAt: Date
    let success: Bool
    let statusCode: Int?
    let etag: String?
    let lastModified: String?
    let usedHTMLFallback: Bool
    let errorMessage: String?
}

struct SourceFetchResult: Sendable {
    let items: [ParsedHeadline]
    let healthUpdate: SourceHealthUpdate
    /// What the response contained, when it could be told. May differ from the configured type.
    var detectedType: SourceType? = nil
}

enum FeedItemBuilder {

    /// Builds one story from parsed fields. Returns nil when there is no usable title or web link.
    static func make(
        source: FeedSourceRef,
        title rawTitle: String,
        link rawLink: String,
        publishedAt: Date?,
        summaryHTML: String?,
        bodyHTML: String? = nil,
        imageURL rawImage: String? = nil
    ) -> ParsedHeadline? {
        let title = TextSanitizer.cleanTitle(rawTitle)
        guard !title.isEmpty, let link = URLTools.httpURL(rawLink) else { return nil }

        // Explicit media first, then the first image inside the item's markup.
        let imageCandidates: [String?] = [
            rawImage,
            TextSanitizer.firstImageURL(inHTML: summaryHTML),
            TextSanitizer.firstImageURL(inHTML: bodyHTML)
        ]
        let image = imageCandidates
            .compactMap { $0 }
            .compactMap { URLTools.absolute($0, relativeTo: link) }
            .first

        return ParsedHeadline(
            title: title,
            url: link,
            domain: URLTools.domain(from: link),
            publishedAt: publishedAt,
            sourceID: source.id,
            sourceName: source.name,
            sourceDefaultRegion: source.defaultRegion,
            summary: TextSanitizer.summary(from: summaryHTML, title: title),
            imageURL: image
        )
    }
}
