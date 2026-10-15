//
//  FeedURLDiscoverer.swift
//  SignalDeck
//
//  Discovers RSS/Atom/HTML feed candidates from a homepage.
//
//  Improvements:
//  - HTTPS-first normalization (ATS-safe)
//  - resolve() upgrades absolute http links to https
//  - validate/fetch helpers always try https variants
//
//  Swift 6 • iOS 17+
//

import Foundation

enum FeedURLDiscoverer {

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

        var candidates: [DiscoveredFeedCandidate] = []

        // 1) HTML <link rel="alternate"...> discovery
        if let html = await fetchText(url: home) {
            candidates.append(contentsOf: parseLinkAlternates(html: html, baseURL: home))
        }

        // 2) Heuristic: common feed paths
        candidates.append(contentsOf: commonGuesses(for: home))

        // 3) Deduplicate
        candidates = dedupe(candidates)

        // 4) Sort best-first
        candidates.sort { $0.confidence > $1.confidence }

        // 5) Light validation pass (promotes true XML feeds)
        if !candidates.isEmpty {
            var validated: [DiscoveredFeedCandidate] = []
            validated.reserveCapacity(candidates.count)

            for c in candidates.prefix(10) { // keep it light
                if let v = await validateCandidate(c) {
                    validated.append(v)
                } else {
                    validated.append(c)
                }
            }

            validated.sort { $0.confidence > $1.confidence }
            return validated
        }

        return candidates
    }

    // MARK: - Validation

    private static func validateCandidate(_ c: DiscoveredFeedCandidate) async -> DiscoveredFeedCandidate? {
        guard let feedURL = URLTools.normalize(c.feedURL),
              let raw = URL(string: feedURL) else { return nil }

        let url = secureURL(raw)

        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            req.cachePolicy = .reloadIgnoringLocalCacheData

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode < 400 else { return nil }

            let sniff = String(data: data.prefix(4096), encoding: .utf8)?.lowercased() ?? ""
            var updated = c
            updated.feedURL = url.absoluteString

            if sniff.contains("<rss") {
                updated.type = .rss
                updated.confidence = max(updated.confidence, 0.95)
                updated.notes = joinNotes(updated.notes, "Validated as RSS")
                return updated
            }

            if sniff.contains("<feed") && sniff.contains("atom") {
                updated.type = .atom
                updated.confidence = max(updated.confidence, 0.95)
                updated.notes = joinNotes(updated.notes, "Validated as Atom")
                return updated
            }

            // Some feeds start with xml declaration only; if it looks like XML, keep candidate but mildly bump.
            if sniff.contains("<?xml") {
                updated.confidence = max(updated.confidence, 0.90)
                updated.notes = joinNotes(updated.notes, "Looks like XML")
                return updated
            }

            return nil
        } catch {
            return nil
        }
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
            guard let href = extractAttr("href", fromTag: tag),
                  let abs = resolve(href: href, baseURL: baseURL) else { continue }

            let typeAttr = (extractAttr("type", fromTag: tag) ?? "").lowercased()
            let inferred: SourceType = {
                if let guessed = guessType(from: abs) { return guessed }
                if typeAttr.contains("atom") { return .atom }
                if typeAttr.contains("rss") { return .rss }
                return .rss
            }()

            let title = extractAttr("title", fromTag: tag) ?? baseHost

            out.append(
                DiscoveredFeedCandidate(
                    feedURL: abs,
                    type: inferred,
                    confidence: 0.92,
                    title: title.isEmpty ? baseHost : title,
                    notes: "HTML link rel=alternate"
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

    private static func fetchText(url: URL) async -> String? {
        let secure = secureURL(url)

        do {
            var req = URLRequest(url: secure)
            req.timeoutInterval = 15
            req.cachePolicy = .reloadIgnoringLocalCacheData

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode < 400 else { return nil }
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        } catch {
            return nil
        }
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
