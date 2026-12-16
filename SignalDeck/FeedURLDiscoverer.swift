//
//  FeedURLDiscoverer.swift
//  SignalDeck
//
//  Discovers RSS/Atom/JSON Feed candidates from a homepage or feed URL.
//
//  - A URL that is already a feed is returned as the only candidate.
//  - Feeds linked from the page's <link rel="alternate"> tags are kept as declared.
//  - Guessed paths (/feed, /rss.xml, ...) are kept only when they verify as a feed.
//  - HTTPS-first: http links are upgraded before any request.
//
//  Swift 6 • iOS 17+
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum FeedURLDiscoverer {

    /// How many candidates are fetched to verify them. Keeps discovery quick.
    private static let maxVerifications = 10

    static func discoverBestCandidate(homepageURL: String) async -> DiscoveredFeedCandidate? {
        let candidates = await discoverCandidates(homepageURL: homepageURL)
        return candidates.first
    }

    static func discoverCandidates(homepageURL: String) async -> [DiscoveredFeedCandidate] {
        guard let normalized = URLTools.normalize(homepageURL),
              let rawHome = URL(string: normalized) else {
            return []
        }

        let home = secureURL(rawHome)
        let baseHost = (home.host ?? "").replacingOccurrences(of: "www.", with: "")

        // 1) The URL may already be a feed. If so, that is the answer.
        let page = await fetchData(url: home)
        if let page, let detected = FeedFormatDetector.detect(page), detected != .html {
            return [
                DiscoveredFeedCandidate(
                    feedURL: home.absoluteString,
                    type: detected,
                    confidence: 0.99,
                    title: baseHost,
                    notes: "Entered URL is a feed (\(detected.displayName))"
                )
            ]
        }

        // 2) Feeds the page declares in its <head>.
        var candidates: [DiscoveredFeedCandidate] = []
        if let page, let html = decodeText(page) {
            candidates.append(contentsOf: parseLinkAlternates(html: html, baseURL: home))
        }

        // 3) Guessed common paths.
        candidates.append(contentsOf: commonGuesses(for: home))

        // 4) Deduplicate and sort best-first.
        candidates = dedupe(candidates).sorted { $0.confidence > $1.confidence }

        // 5) Verify. Keep candidates that parse as a feed, plus links the site declares.
        var kept: [DiscoveredFeedCandidate] = []
        for (index, candidate) in candidates.enumerated() {
            if index < maxVerifications, let verified = await validateCandidate(candidate) {
                kept.append(verified)
            } else if candidate.isDeclaredBySite {
                kept.append(candidate)
            }
        }
        return kept.sorted { $0.confidence > $1.confidence }
    }

    // MARK: - Validation

    /// Fetches a candidate and returns it with its real type, or nil if it is not a feed.
    private static func validateCandidate(_ c: DiscoveredFeedCandidate) async -> DiscoveredFeedCandidate? {
        guard let feedURL = URLTools.normalize(c.feedURL),
              let raw = URL(string: feedURL) else { return nil }

        guard let data = await fetchData(url: secureURL(raw)),
              let detected = FeedFormatDetector.detect(data),
              detected != .html
        else { return nil }

        var updated = c
        updated.feedURL = secureURL(raw).absoluteString
        updated.type = detected
        updated.confidence = max(c.confidence, 0.95)
        updated.notes = joinNotes(c.notes, "Verified \(detected.displayName)")
        return updated
    }

    private static func joinNotes(_ a: String?, _ b: String) -> String {
        guard let a, !a.isEmpty else { return b }
        return a + " • " + b
    }

    // MARK: - HTML parsing

    private static func parseLinkAlternates(html: String, baseURL: URL) -> [DiscoveredFeedCandidate] {
        let baseHost = (baseURL.host ?? "").replacingOccurrences(of: "www.", with: "")
        let pattern = #"(?is)<link\b[^>]*rel\s*=\s*["']alternate["'][^>]*>"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }

        let ns = html as NSString
        let matches = re.matches(in: html, range: NSRange(location: 0, length: ns.length))

        var out: [DiscoveredFeedCandidate] = []
        out.reserveCapacity(matches.count)

        for m in matches {
            let tag = ns.substring(with: m.range)
            let typeAttr = (extractAttr("type", fromTag: tag) ?? "").lowercased()

            // Only feed-ish link tags; skip alternate language or stylesheet links.
            guard typeAttr.contains("rss") || typeAttr.contains("atom") || typeAttr.contains("json") else { continue }

            guard let href = extractAttr("href", fromTag: tag),
                  let abs = resolve(href: href, baseURL: baseURL) else { continue }

            let inferred: SourceType = {
                if typeAttr.contains("json") { return .json }
                if typeAttr.contains("atom") { return .atom }
                if typeAttr.contains("rss") { return .rss }
                return guessType(from: abs) ?? .rss
            }()

            let title = extractAttr("title", fromTag: tag) ?? baseHost

            out.append(
                DiscoveredFeedCandidate(
                    feedURL: abs,
                    type: inferred,
                    confidence: 0.92,
                    title: title.isEmpty ? baseHost : title,
                    notes: "HTML link rel=alternate",
                    isDeclaredBySite: true
                )
            )
        }

        return out
    }

    private static func extractAttr(_ name: String, fromTag tag: String) -> String? {
        let p = #"(?is)\b\#(name)\s*=\s*["']([^"']+)["']"#
        guard let re = try? NSRegularExpression(pattern: p) else { return nil }
        let ns = tag as NSString
        guard let m = re.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    // MARK: - Network

    private static func fetchData(url: URL) async -> Data? {
        do {
            var req = URLRequest(url: secureURL(url))
            req.timeoutInterval = 15
            req.cachePolicy = .reloadIgnoringLocalCacheData

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode < 400 else { return nil }
            return data
        } catch {
            return nil
        }
    }

    private static func decodeText(_ data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    // MARK: - Helpers

    private static func dedupe(_ candidates: [DiscoveredFeedCandidate]) -> [DiscoveredFeedCandidate] {
        var seen = Set<String>()
        var out: [DiscoveredFeedCandidate] = []
        out.reserveCapacity(candidates.count)

        for c in candidates {
            let norm = (URLTools.normalize(c.feedURL) ?? c.feedURL).trimmedLower
            guard !norm.isEmpty else { continue }
            if seen.contains(norm) { continue }
            seen.insert(norm)
            out.append(c)
        }

        return out
    }

    private static func resolve(href: String, baseURL: URL) -> String? {
        let h = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return nil }

        if let u = URL(string: h), u.scheme != nil {
            return secureURL(u).absoluteString
        }
        if let rel = URL(string: h, relativeTo: baseURL)?.absoluteURL {
            return secureURL(rel).absoluteString
        }
        return nil
    }

    private static func secureURL(_ url: URL) -> URL {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" else { return url }
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        comps?.scheme = "https"
        return comps?.url ?? url
    }

    private static func guessType(from urlString: String) -> SourceType? {
        let s = urlString.lowercased()
        if s.contains("atom") { return .atom }
        if s.contains("rss") { return .rss }
        if s.hasSuffix(".json") { return .json }
        return nil
    }

    // MARK: - Common guesses

    private static func commonGuesses(for base: URL) -> [DiscoveredFeedCandidate] {
        let baseHost = (base.host ?? "").replacingOccurrences(of: "www.", with: "")

        let guesses: [(String, SourceType, Double, String)] = [
            ("/feed", .rss, 0.80, "Common /feed"),
            ("/rss", .rss, 0.78, "Common /rss"),
            ("/rss.xml", .rss, 0.78, "Common /rss.xml"),
            ("/atom.xml", .atom, 0.78, "Common /atom.xml"),
            ("/index.xml", .rss, 0.75, "Common /index.xml"),
            ("/feed.xml", .rss, 0.75, "Common /feed.xml"),
            ("/feed.json", .json, 0.74, "Common /feed.json"),
            ("/feeds/posts/default?alt=rss", .rss, 0.76, "Blogger RSS"),
            ("/feeds/posts/default?alt=atom", .atom, 0.76, "Blogger Atom")
        ]

        var out: [DiscoveredFeedCandidate] = []
        out.reserveCapacity(guesses.count)

        for (path, t, conf, note) in guesses {
            if let u = URL(string: path, relativeTo: base)?.absoluteURL {
                let secured = secureURL(u).absoluteString
                out.append(
                    DiscoveredFeedCandidate(
                        feedURL: secured,
                        type: t,
                        confidence: conf,
                        title: baseHost,
                        notes: note
                    )
                )
            }
        }

        return out
    }
}

private extension String {
    var trimmedLower: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
