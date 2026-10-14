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

    static func decodeHTML(_ html: String) -> String {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        #if canImport(UIKit)
        if let data = trimmed.data(using: .utf8) {
            let opts: [NSAttributedString.DocumentReadingOptionKey: Any] = [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ]
            if let att = try? NSAttributedString(data: data, options: opts, documentAttributes: nil) {
                return att.string
            }
        }
        #endif

        return stripHTML(trimmed)
    }

    static func stripHTML(_ s: String) -> String {
        var out = s
        while let start = out.range(of: "<"),
              let end = out.range(of: ">", range: start.lowerBound..<out.endIndex) {
            out.removeSubrange(start.lowerBound..<out.index(after: end.lowerBound))
        }
        return out
    }

    static func collapseWhitespace(_ s: String) -> String {
        s
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
