//
//  ParsedHeadline.swift
//  SignalDeck
//
//  Parsed payload from RSS/Atom/HTML fallback + ingest pipeline.
//
//  Swift 6 • iOS 17+
//

import Foundation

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
}

enum FeedIngestor {

    static func fetch(source: FeedSource) async -> SourceFetchResult {
        let now = Date()

        guard let urlString = URLTools.normalize(source.feedURL),
              let url = URL(string: urlString) else {
            return SourceFetchResult(
                items: [],
                healthUpdate: .init(
                    sourceID: source.id,
                    fetchedAt: now,
                    success: false,
                    statusCode: nil,
                    etag: nil,
                    lastModified: nil,
                    usedHTMLFallback: false,
                    errorMessage: "Bad feed URL"
                )
            )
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
                return SourceFetchResult(
                    items: [],
                    healthUpdate: .init(
                        sourceID: source.id,
                        fetchedAt: now,
                        success: false,
                        statusCode: http.statusCode,
                        etag: source.etag,
                        lastModified: source.lastModified,
                        usedHTMLFallback: false,
                        errorMessage: httpErrorMessage(statusCode: http.statusCode)
                    )
                )
            }

            let newETag = http.value(forHTTPHeaderField: "ETag")
            let newLM = http.value(forHTTPHeaderField: "Last-Modified")

            var parsed: [ParsedHeadline] = []
            var usedHTMLFallback = false

            switch source.type {
            case .rss:
                parsed = RSSAtomParsers.parseRSS(data: data, source: source)
            case .atom:
                parsed = RSSAtomParsers.parseAtom(data: data, source: source)
            case .html:
                usedHTMLFallback = true
                parsed = HTMLFallbackParser.parseListPage(
                    data: data,
                    baseURL: URL(string: URLTools.normalize(source.homepageURL) ?? source.homepageURL) ?? url,
                    source: source
                )
            case .json:
                parsed = []
            }

            // Sniff upgrade: html feeds that are really rss/atom
            if parsed.isEmpty, source.type == .html {
                let sniff = String(data: data.prefix(4096), encoding: .utf8)?.lowercased() ?? ""
                if sniff.contains("<rss") {
                    usedHTMLFallback = false
                    parsed = RSSAtomParsers.parseRSS(data: data, source: source)
                } else if sniff.contains("<feed") && sniff.contains("atom") {
                    usedHTMLFallback = false
                    parsed = RSSAtomParsers.parseAtom(data: data, source: source)
                }
            }

            return SourceFetchResult(
                items: parsed,
                healthUpdate: .init(
                    sourceID: source.id,
                    fetchedAt: now,
                    success: true,
                    statusCode: http.statusCode,
                    etag: newETag ?? source.etag,
                    lastModified: newLM ?? source.lastModified,
                    usedHTMLFallback: usedHTMLFallback,
                    errorMessage: nil
                )
            )

        } catch {
            return SourceFetchResult(
                items: [],
                healthUpdate: .init(
                    sourceID: source.id,
                    fetchedAt: now,
                    success: false,
                    statusCode: nil,
                    etag: source.etag,
                    lastModified: source.lastModified,
                    usedHTMLFallback: false,
                    errorMessage: error.localizedDescription
                )
            )
        }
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
