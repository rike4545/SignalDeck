//
//  TextSanitizer.swift
//  SignalDeck
//
//  Turns feed-supplied markup into plain text for titles and summaries.
//  Foundation only: no WebKit or NSAttributedString HTML import, so it is
//  fast and safe to run during refresh.
//
//  Swift 6 • iOS 17+
//

import Foundation

enum TextSanitizer {

    /// Longest summary kept for display and search. Many feeds ship the whole article body.
    static let maxSummaryLength = 500

    /// Block-level tags become a word break. Inline tags are removed without a space,
    /// so "<b>Hart</b>ford" reads as "Hartford".
    private static let blockTags: Set<String> = [
        "p", "br", "div", "li", "ul", "ol", "tr", "td", "th", "table", "blockquote",
        "h1", "h2", "h3", "h4", "h5", "h6", "figure", "figcaption", "section", "article", "hr"
    ]

    /// Elements whose contents are never text.
    private static let skippedContentTags: Set<String> = ["script", "style"]

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "ndash": "\u{2013}", "mdash": "\u{2014}", "hellip": "\u{2026}",
        "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
        "laquo": "\u{00AB}", "raquo": "\u{00BB}", "middot": "\u{00B7}", "bull": "\u{2022}",
        "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}"
    ]

    /// Footers that feed platforms append to every item.
    private static let boilerplatePatterns: [String] = [
        #"\s*The post .+? appeared first on .+$"#,
        #"\s*Continue reading\b.{0,60}$"#,
        #"\s*\[(?:…|\.\.\.)\]\s*$"#,
        #"\s*Read more\s*(?:»|→|>>|\.\.\.)?\s*$"#
    ]

    private static let imageRegex = try? NSRegularExpression(
        pattern: #"(?i)<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']"#
    )

    // MARK: Public

    /// A headline title: plain text, one line.
    static func cleanTitle(_ raw: String) -> String {
        collapseWhitespace(decodeHTML(raw))
    }

    /// Plain text with markup removed. Not truncated.
    static func cleanBody(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let s = collapseWhitespace(decodeHTML(raw))
        return s.isEmpty ? nil : s
    }

    /// A display summary: plain text, feed footers removed, dropped when it only repeats
    /// the title, and truncated at a word boundary.
    static func summary(from raw: String?, title: String) -> String? {
        guard let text = cleanBody(raw) else { return nil }
        let body = removeBoilerplate(text)
        guard !body.isEmpty else { return nil }
        if body.caseInsensitiveCompare(title) == .orderedSame { return nil }
        return truncate(body, to: maxSummaryLength)
    }

    /// The first image referenced by an HTML fragment, skipping data URIs and tracking pixels.
    static func firstImageURL(inHTML raw: String?) -> String? {
        guard let raw, let regex = imageRegex, raw.range(of: "<img", options: .caseInsensitive) != nil else {
            return nil
        }
        let ns = raw as NSString
        for match in regex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) where match.numberOfRanges > 1 {
            let src = decodeEntities(ns.substring(with: match.range(at: 1)))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = src.lowercased()
            if lower.isEmpty || lower.hasPrefix("data:") { continue }
            if lower.contains("pixel") || lower.contains("1x1") || lower.contains("spacer") { continue }
            return src
        }
        return nil
    }

    /// Shortens text to `limit` characters, ending on a word where possible.
    static func truncate(_ s: String, to limit: Int) -> String {
        guard s.count > limit else { return s }
        let head = s.prefix(limit)
        if let space = head.lastIndex(of: " "), head.distance(from: head.startIndex, to: space) >= limit / 2 {
            return head[..<space].trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return String(head) + "…"
    }

    // MARK: Steps

    static func decodeHTML(_ html: String) -> String {
        decodeEntities(stripTags(html))
    }

    static func removeBoilerplate(_ text: String) -> String {
        var out = text
        for pattern in boilerplatePatterns {
            out = out.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Removes tags. Scripts and styles are dropped with their contents. A "<" that does not
    /// start a tag (as in "5 < 6") is kept.
    static func stripTags(_ s: String) -> String {
        guard s.contains("<") else { return s }

        var out = ""
        out.reserveCapacity(s.count)
        var i = s.startIndex

        while i < s.endIndex {
            let c = s[i]
            guard c == "<",
                  let next = s.index(i, offsetBy: 1, limitedBy: s.endIndex),
                  next < s.endIndex,
                  isTagOpener(s[next])
            else {
                out.append(c)
                i = s.index(after: i)
                continue
            }

            // An unterminated tag swallows the rest of the text.
            guard let close = s[next...].firstIndex(of: ">") else { break }

            let body = s[next..<close]
            let name = tagName(in: body)
            let isClosingTag = body.hasPrefix("/")
            i = s.index(after: close)

            if skippedContentTags.contains(name), !isClosingTag {
                if let end = s.range(of: "</\(name)", options: .caseInsensitive, range: i..<s.endIndex),
                   let endClose = s[end.upperBound...].firstIndex(of: ">") {
                    i = s.index(after: endClose)
                } else {
                    i = s.endIndex
                }
                out.append(" ")
            } else if blockTags.contains(name) {
                out.append(" ")
            }
        }
        return out
    }

    /// Decodes named and numeric character references in one pass, so "&amp;lt;" becomes "&lt;".
    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }

        var out = ""
        out.reserveCapacity(s.count)
        var i = s.startIndex

        while i < s.endIndex {
            if s[i] == "&",
               let semi = s[i...].prefix(12).firstIndex(of: ";"),
               let decoded = decodeEntity(String(s[s.index(after: i)..<semi])) {
                out += decoded
                i = s.index(after: semi)
                continue
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }

    static func collapseWhitespace(_ s: String) -> String {
        s
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Private helpers

    private static func isTagOpener(_ c: Character) -> Bool {
        c.isLetter || c == "/" || c == "!" || c == "?"
    }

    /// Lowercased element name from the text after "<", ignoring a leading "/".
    private static func tagName(in body: Substring) -> String {
        var name = ""
        for ch in body {
            if ch == "/" && name.isEmpty { continue }
            guard ch.isLetter || ch.isNumber else { break }
            name.append(ch)
        }
        return name.lowercased()
    }

    private static func decodeEntity(_ name: String) -> String? {
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            guard let value = UInt32(name.dropFirst(2), radix: 16),
                  let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        if name.hasPrefix("#") {
            guard let value = UInt32(name.dropFirst()),
                  let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        return namedEntities[name]
    }
}
