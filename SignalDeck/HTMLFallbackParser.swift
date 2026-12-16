//
//  HTMLFallbackParser.swift
//  SignalDeck
//
//  HTML list fallback parser (robust + safe):
//  - Strips scripts/styles
//  - Extracts <a href> anchors + cleans text
//  - Resolves relative links against baseURL
//  - Same-site lock (prevents random outbound links)
//  - Dedupe by URLTools.canonicalKey
//
//  Swift 6 • iOS 17+
//

import Foundation

enum HTMLFallbackParser {

    /// Parse an HTML list/index page into ParsedHeadline items.
    /// Used when a source is configured as `.html` or when feed parsing fails.
    static func parseListPage(
        data: Data,
        baseURL: URL,
        source: FeedSourceRef
    ) -> [ParsedHeadline] {

        let baseHost = cleanHost(baseURL.host)
        guard !baseHost.isEmpty else { return [] }

        let html = decodeHTML(data)
        guard !html.isEmpty else { return [] }

        let stripped = stripScriptsAndStyles(from: html)
        let anchors = extractAnchors(from: stripped)

        var seen = Set<String>()
        seen.reserveCapacity(256)

        var out: [ParsedHeadline] = []
        out.reserveCapacity(60)

        for a in anchors {
            let rawTitle = a.title
            let href = a.href

            let title = TextSanitizer.cleanTitle(rawTitle)
            if title.count < 18 { continue }
            if isBadHref(href) { continue }

            guard let resolved = resolve(href: href, baseURL: baseURL) else { continue }

            // allow only http/https
            let scheme = (resolved.scheme ?? "").lowercased()
            guard scheme == "http" || scheme == "https" else { continue }

            // same-site lock
            let host = cleanHost(resolved.host)
            guard isSameSite(host: host, baseHost: baseHost) else { continue }

            let abs = resolved.absoluteString
            let normalized = URLTools.normalize(abs) ?? abs
            let key = URLTools.canonicalKey(normalized) ?? normalized
            if seen.contains(key) { continue }
            seen.insert(key)

            out.append(
                ParsedHeadline(
                    title: title,
                    url: normalized,
                    domain: host,
                    publishedAt: nil,
                    sourceID: source.id,
                    sourceName: source.name,
                    sourceDefaultRegion: source.defaultRegion,
                    summary: nil,
                    imageURL: nil
                )
            )

            if out.count >= 80 { break }
        }

        return out
    }

    // MARK: - HTML decode + cleaning

    private static func decodeHTML(_ data: Data) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .isoLatin1) { return s }
        return ""
    }

    private static func stripScriptsAndStyles(from html: String) -> String {
        var s = html
        s = s.replacingOccurrences(of: #"(?is)<script[^>]*>.*?</script>"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?is)<style[^>]*>.*?</style>"#, with: " ", options: .regularExpression)
        return s
    }

    private static func extractAnchors(from html: String) -> [(href: String, title: String)] {
        // Matches: <a ... href="..."> ... </a>
        let pattern = #"(?is)<a[^>]*\shref\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }

        let ns = html as NSString
        let matches = re.matches(in: html, range: NSRange(location: 0, length: ns.length))

        var anchors: [(String, String)] = []
        anchors.reserveCapacity(min(250, matches.count))

        for m in matches {
            guard m.numberOfRanges >= 3 else { continue }
            let href = ns.substring(with: m.range(at: 1))
            let inner = ns.substring(with: m.range(at: 2))

            // Strip nested tags inside anchor content
            let title = inner.replacingOccurrences(of: #"(?is)<[^>]+>"#, with: " ", options: .regularExpression)
            anchors.append((href, title))
        }

        return anchors
    }

    private static func isBadHref(_ href: String) -> Bool {
        let h = href.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if h.isEmpty { return true }
        if h.hasPrefix("#") { return true }
        if h.hasPrefix("javascript:") { return true }
        if h.hasPrefix("mailto:") { return true }
        if h.hasPrefix("tel:") { return true }
        return false
    }

    private static func resolve(href: String, baseURL: URL) -> URL? {
        let h = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return nil }

        // Absolute URL
        if let u = URL(string: h), u.scheme != nil { return u }

        // Relative URL
        return URL(string: h, relativeTo: baseURL)?.absoluteURL
    }

    // MARK: - Same-site

    private static func cleanHost(_ host: String?) -> String {
        guard let host else { return "" }
        return host.lowercased().replacingOccurrences(of: "www.", with: "")
    }

    private static func isSameSite(host: String, baseHost: String) -> Bool {
        guard !host.isEmpty, !baseHost.isEmpty else { return false }
        if host == baseHost { return true }
        if host.hasSuffix("." + baseHost) { return true }
        if baseHost.hasSuffix("." + host) { return true }
        return false
    }
}
