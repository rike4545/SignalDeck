//
//  SourceType.swift
//  SignalDeck
//
//  Canonical core types + utilities.
//  Keep ONLY ONE definition of these in the entire project.
//
//  Swift 6 • iOS 17+
//

import Foundation

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Region

enum Region: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case longIsland
    case ct
    case ma
    case ri
    case nh
    case vt
    case me
    case national

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .longIsland: return "Long Island"
        case .ct: return "Connecticut"
        case .ma: return "Massachusetts"
        case .ri: return "Rhode Island"
        case .nh: return "New Hampshire"
        case .vt: return "Vermont"
        case .me: return "Maine"
        case .national: return "National"
        }
    }

    var isNewEngland: Bool {
        switch self {
        case .ct, .ma, .ri, .nh, .vt, .me: return true
        default: return false
        }
    }
}

// MARK: - RegionScope

/// UI scope used to filter what regions appear on Home.
enum RegionScope: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case longIsland
    case newEngland
    case nationalSlice
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .longIsland: return "Long Island"
        case .newEngland: return "New England"
        case .nationalSlice: return "National"
        case .all: return "All"
        }
    }

    func includes(_ region: Region) -> Bool {
        switch self {
        case .longIsland:
            return region == .longIsland
        case .newEngland:
            return region.isNewEngland
        case .nationalSlice:
            return region == .national
        case .all:
            return true
        }
    }
}

// MARK: - SourceType

enum SourceType: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case html
    case rss
    case atom
    case json

    var id: String { rawValue }

    /// Types offered when adding or editing a source (scraping is intentionally excluded).
    static var selectable: [SourceType] { [.rss, .atom] }

    var displayName: String {
        switch self {
        case .html: return "Web page (not supported)"
        case .rss: return "RSS"
        case .atom: return "Atom"
        case .json: return "JSON"
        }
    }

    var helpText: String {
        switch self {
        case .html:
            return "Not supported. SignalDeck only reads RSS/Atom feeds that publishers syndicate and does not scrape web pages."
        case .rss:
            return "Standard RSS feed."
        case .atom:
            return "Standard Atom feed."
        case .json:
            return "Reserved for future JSON feed support."
        }
    }
}

// MARK: - URLTools

enum URLTools {

    /// Normalizes user-entered URLs into an absolute URL string where possible.
    static func normalize(_ urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate: String
        if trimmed.hasPrefix("//") {
            candidate = "https:" + trimmed
        } else if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            candidate = trimmed
        } else if trimmed.hasPrefix("www.") {
            candidate = "https://" + trimmed
        } else {
            candidate = trimmed
        }

        guard var comps = URLComponents(string: candidate) else { return nil }
        if comps.scheme == nil { comps.scheme = "https" }
        comps.fragment = nil
        if let host = comps.host { comps.host = host.lowercased() }

        // Trim trailing slash (except root)
        if comps.path.count > 1, comps.path.hasSuffix("/") {
            comps.path.removeLast()
        }

        return comps.url?.absoluteString
    }

    /// A stable dedupe key for headlines. Removes fragments + common tracking params and sorts remaining query items.
    static func canonicalKey(_ urlString: String) -> String? {
        guard let normalized = normalize(urlString),
              var comps = URLComponents(string: normalized)
        else { return nil }

        comps.fragment = nil
        if let host = comps.host { comps.host = host.lowercased() }

        let dropExact: Set<String> = [
            "fbclid","gclid","igshid","mkt_tok","ref","ref_src","s","smid","mc_cid","mc_eid"
        ]
        let dropPrefixes = ["utm_","pk_","mc_"]

        if let items = comps.queryItems, !items.isEmpty {
            let kept = items.filter { item in
                let k = item.name.lowercased()
                if dropExact.contains(k) { return false }
                if dropPrefixes.contains(where: { k.hasPrefix($0) }) { return false }
                return true
            }
            if kept.isEmpty {
                comps.queryItems = nil
            } else {
                comps.queryItems = kept.sorted { $0.name.lowercased() < $1.name.lowercased() }
            }
        }

        if comps.path.count > 1, comps.path.hasSuffix("/") {
            comps.path.removeLast()
        }

        let host = comps.host ?? ""
        var key = host + comps.path
        if let q = comps.percentEncodedQuery, !q.isEmpty {
            key += "?\(q)"
        }
        return key
    }

    static func domain(from urlString: String) -> String {
        guard let normalized = normalize(urlString),
              let u = URL(string: normalized),
              let host = u.host
        else { return "" }
        return host.replacingOccurrences(of: "www.", with: "").lowercased()
    }
}

// MARK: - TextSanitizer

enum TextSanitizer {

    static func cleanTitle(_ raw: String) -> String {
        collapseWhitespace(decodeHTML(raw))
    }

    static func cleanBody(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let s = collapseWhitespace(decodeHTML(raw))
        return s.isEmpty ? nil : s
    }

    /// Plain text from an HTML fragment: tags removed, entities decoded.
    ///
    /// This used to build an `NSAttributedString` from HTML for every title, which starts a WebKit
    /// HTML importer, must run on the main thread, and dominated refresh time. This version is a
    /// single pass over the string and has a fast path for text that has no markup at all.
    static func decodeHTML(_ html: String) -> String {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard trimmed.contains("<") || trimmed.contains("&") else { return trimmed }
        return decodeEntities(stripHTML(trimmed))
    }

    /// Removes `<...>` tags in one pass. Block-level tags (br, p, div, li, headings...) become a space so
    /// words on either side stay separate. An unterminated `<` is kept as text.
    static func stripHTML(_ s: String) -> String {
        var out = String()
        out.reserveCapacity(s.utf8.count)
        var index = s.startIndex

        while index < s.endIndex {
            let ch = s[index]
            if ch == "<", let close = s[index...].firstIndex(of: ">") {
                let tag = s[s.index(after: index)..<close]
                if isBlockTag(tag) { out.append(" ") }
                index = s.index(after: close)
            } else {
                out.append(ch)
                index = s.index(after: index)
            }
        }
        return out
    }

    private static let blockTags: Set<String> = [
        "br", "p", "div", "li", "ul", "ol", "tr", "td", "th", "table", "blockquote",
        "h1", "h2", "h3", "h4", "h5", "h6", "section", "article", "hr"
    ]

    private static func isBlockTag(_ tag: Substring) -> Bool {
        var name = tag.drop(while: { $0 == "/" })
        if let end = name.firstIndex(where: { $0 == " " || $0 == "/" || $0 == "\n" || $0 == "\t" }) {
            name = name[..<end]
        }
        return blockTags.contains(name.lowercased())
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "ndash": "\u{2013}", "mdash": "\u{2014}", "lsquo": "\u{2018}", "rsquo": "\u{2019}",
        "ldquo": "\u{201C}", "rdquo": "\u{201D}", "hellip": "\u{2026}", "bull": "\u{2022}",
        "middot": "\u{00B7}", "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}",
        "eacute": "\u{00E9}", "egrave": "\u{00E8}", "aacute": "\u{00E1}", "iacute": "\u{00ED}",
        "oacute": "\u{00F3}", "uacute": "\u{00FA}", "ntilde": "\u{00F1}", "uuml": "\u{00FC}",
        "ouml": "\u{00F6}", "auml": "\u{00E4}", "ccedil": "\u{00E7}"
    ]

    /// Decodes `&amp;`-style named entities and `&#39;` / `&#x27;` numeric entities. Unknown entities are left as-is.
    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }

        var out = String()
        out.reserveCapacity(s.utf8.count)
        var index = s.startIndex

        while index < s.endIndex {
            let ch = s[index]
            guard ch == "&" else {
                out.append(ch)
                index = s.index(after: index)
                continue
            }

            // Look for ';' within a short window so a stray '&' never swallows text.
            let windowEnd = s.index(index, offsetBy: 12, limitedBy: s.endIndex) ?? s.endIndex
            if let semi = s[index..<windowEnd].firstIndex(of: ";") {
                let body = s[s.index(after: index)..<semi]
                if let decoded = decodeEntityBody(body) {
                    out.append(decoded)
                    index = s.index(after: semi)
                    continue
                }
            }
            out.append(ch)
            index = s.index(after: index)
        }
        return out
    }

    private static func decodeEntityBody(_ body: Substring) -> String? {
        guard !body.isEmpty else { return nil }

        if body.hasPrefix("#") {
            let digits = body.dropFirst()
            let value: UInt32?
            if digits.hasPrefix("x") || digits.hasPrefix("X") {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits, radix: 10)
            }
            guard let value, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }

        return namedEntities[String(body)]
    }

    /// Collapses any run of whitespace (including non-breaking spaces) to one space and trims the ends.
    static func collapseWhitespace(_ s: String) -> String {
        var out = String()
        out.reserveCapacity(s.utf8.count)
        var pendingSpace = false

        for scalar in s.unicodeScalars {
            if scalar.properties.isWhitespace || scalar == "\u{00A0}" {
                pendingSpace = !out.isEmpty
            } else {
                if pendingSpace { out.append(" ") }
                pendingSpace = false
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
