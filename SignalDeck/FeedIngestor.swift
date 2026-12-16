//
//  FeedIngestor.swift
//  SignalDeck
//
//  Fetches one source and parses it. The parser is chosen from what the response
//  contains (RSS, Atom, JSON Feed, or a web page), with the configured type as the
//  fallback when the content does not say.
//
//  Swift 6 • iOS 17+
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension FeedSource {
    var ref: FeedSourceRef {
        FeedSourceRef(id: id, name: name, defaultRegion: defaultRegion)
    }
}

enum FeedIngestor {
    /// Newest items kept from one feed on each refresh.
    static let maxItemsPerFeed = 150


    static func fetch(source: FeedSource) async -> SourceFetchResult {
        let now = Date()

        guard let urlString = URLTools.normalize(source.feedURL),
              let url = URL(string: urlString) else {
            return failure(source: source, at: now, statusCode: nil, message: "Bad feed URL")
        }

        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 25
            req.cachePolicy = .reloadIgnoringLocalCacheData

            if let etag = source.etag { req.setValue(etag, forHTTPHeaderField: "If-None-Match") }
            if let lm = source.lastModified { req.setValue(lm, forHTTPHeaderField: "If-Modified-Since") }

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }

            // 304: Not modified (still a "success")
            if http.statusCode == 304 {
                return SourceFetchResult(
                    items: [],
                    healthUpdate: .init(
                        sourceID: source.id,
                        fetchedAt: now,
                        success: true,
                        statusCode: 304,
                        etag: source.etag,
                        lastModified: source.lastModified,
                        usedHTMLFallback: false,
                        errorMessage: nil
                    )
                )
            }

            guard http.statusCode < 400 else {
                return failure(
                    source: source,
                    at: now,
                    statusCode: http.statusCode,
                    message: httpErrorMessage(statusCode: http.statusCode)
                )
            }

            let detected = FeedFormatDetector.detect(data)
            let format: SourceType

            switch (source.type, detected) {
            case (.html, nil), (.html, .html?):
                format = .html
            case (.html, let found?):
                // A feed served where a web page was configured.
                format = found
            case (_, .html?):
                return failure(
                    source: source,
                    at: now,
                    statusCode: http.statusCode,
                    message: "This URL returned a web page, not a feed. Check the feed URL, or set the type to HTML (Scrape)."
                )
            case (_, let found?):
                // The content wins over a configured type that no longer matches it.
                format = found
            case (_, nil):
                format = source.type
            }

            let ref = source.ref
            let items: [ParsedHeadline]
            switch format {
            case .rss:
                items = RSSAtomParsers.parseRSS(data: data, source: ref)
            case .atom:
                items = RSSAtomParsers.parseAtom(data: data, source: ref)
            case .json:
                items = JSONFeedParser.parse(data: data, source: ref)
            case .html:
                let base = URL(string: URLTools.normalize(source.homepageURL) ?? source.homepageURL) ?? url
                items = HTMLFallbackParser.parseListPage(data: data, baseURL: base, source: ref)
            }

            let newETag = http.value(forHTTPHeaderField: "ETag")
            let newLM = http.value(forHTTPHeaderField: "Last-Modified")

            // Large publisher feeds (Newsday's runs past 1,400 items) would flood
            // the store on every refresh. Feeds list newest first, so keep the top.
            let capped = Array(items.prefix(FeedIngestor.maxItemsPerFeed))

            return SourceFetchResult(
                items: capped,
                healthUpdate: .init(
                    sourceID: source.id,
                    fetchedAt: now,
                    success: true,
                    statusCode: http.statusCode,
                    etag: newETag ?? source.etag,
                    lastModified: newLM ?? source.lastModified,
                    usedHTMLFallback: format == .html,
                    errorMessage: nil
                ),
                detectedType: detected
            )

        } catch {
            return failure(source: source, at: now, statusCode: nil, message: error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private static func failure(
        source: FeedSource,
        at now: Date,
        statusCode: Int?,
        message: String
    ) -> SourceFetchResult {
        SourceFetchResult(
            items: [],
            healthUpdate: .init(
                sourceID: source.id,
                fetchedAt: now,
                success: false,
                statusCode: statusCode,
                etag: source.etag,
                lastModified: source.lastModified,
                usedHTMLFallback: false,
                errorMessage: message
            )
        )
    }

    private static func httpErrorMessage(statusCode: Int) -> String {
        switch statusCode {
        case 403:
            return "HTTP 403 Forbidden: Access blocked by source (bot protection/auth/paywall)."
        case 404:
            return "HTTP 404 Not Found: Feed URL is missing or moved."
        case 410:
            return "HTTP 410 Gone: Feed was removed by publisher."
        default:
            return "HTTP \(statusCode)"
        }
    }
}
