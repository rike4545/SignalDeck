//
//  FeedDateParser.swift
//  SignalDeck
//
//  Dates in feeds are inconsistent: RFC 822 with "GMT" or a US zone name,
//  missing weekdays, one-digit days, and ISO 8601 with or without fractions.
//  Each item's date drives freshness ordering, so an unparsed date is a real loss.
//
//  Swift 6 • iOS 17+
//

import Foundation

enum FeedDateParser {

    static func parse(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return parseISO8601(text) ?? parseRFC822(text)
    }

    // MARK: - ISO 8601 (Atom, JSON Feed, dc:date)

    private static func parseISO8601(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    // MARK: - RFC 822 (RSS pubDate)

    /// US and UT zone names that show up in real feeds, mapped to numeric offsets.
    private static let zoneAliases: [String: String] = [
        "GMT": "+0000", "UT": "+0000", "UTC": "+0000", "Z": "+0000",
        "EST": "-0500", "EDT": "-0400", "CST": "-0600", "CDT": "-0500",
        "MST": "-0700", "MDT": "-0600", "PST": "-0800", "PDT": "-0700"
    ]

    /// Formats tried in order, after the weekday and zone have been normalized.
    private static let formats = [
        "d MMM yyyy HH:mm:ss Z",
        "d MMM yyyy HH:mm Z",
        "d MMM yy HH:mm:ss Z",
        "d MMM yy HH:mm Z",
        "yyyy-MM-dd'T'HH:mm:ss Z",
        "yyyy-MM-dd HH:mm:ss Z",
        "yyyy-MM-dd'T'HH:mm Z"
    ]

    private static let formatters: [DateFormatter] = formats.map { format in
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = format
        return f
    }

    private static func parseRFC822(_ text: String) -> Date? {
        var s = text
        // Drop a leading weekday such as "Tue,".
        if let comma = s.firstIndex(of: ","), s.distance(from: s.startIndex, to: comma) <= 4 {
            s = String(s[s.index(after: comma)...])
        }

        var tokens = s.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return nil }

        if let last = tokens.last, let alias = zoneAliases[last.uppercased()] {
            tokens[tokens.count - 1] = alias
        } else if let last = tokens.last, !isNumericZone(last) {
            // No zone given: treat as UTC.
            tokens.append("+0000")
        }

        let normalized = tokens.joined(separator: " ")
        for formatter in formatters {
            if let date = formatter.date(from: normalized) { return date }
        }
        return nil
    }

    private static func isNumericZone(_ s: String) -> Bool {
        guard s.count == 5, let sign = s.first, sign == "+" || sign == "-" else { return false }
        return s.dropFirst().allSatisfy { $0.isNumber }
    }
}
