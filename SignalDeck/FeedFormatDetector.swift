//
//  FeedFormatDetector.swift
//  SignalDeck
//
//  Reads what a response actually is. A source configured as RSS still parses when
//  the publisher moved it to Atom, and a web page where a feed was expected is
//  reported as such instead of silently producing zero headlines.
//
//  Swift 6 • iOS 17+
//

import Foundation

enum FeedFormatDetector {

    /// The format of `data`, or nil when it is not recognizably a feed or a page.
    static func detect(_ data: Data) -> SourceType? {
        let head = String(decoding: data.prefix(4096), as: UTF8.self).lowercased()
        let body = head.drop(while: { $0.isWhitespace || $0 == "\u{FEFF}" })

        if body.hasPrefix("{") {
            return head.contains("\"items\"") || head.contains("jsonfeed.org") ? .json : nil
        }
        if hasTag("rss", in: head) || hasTag("rdf:rdf", in: head) {
            return .rss
        }
        if hasTag("feed", in: head), head.contains("atom") {
            return .atom
        }
        if hasTag("html", in: head) || head.contains("<!doctype html") {
            return .html
        }
        return nil
    }

    /// True when `<name` is followed by whitespace, `>` or `/`, so "<feedback" is not "<feed".
    private static func hasTag(_ name: String, in text: String) -> Bool {
        var searchStart = text.startIndex
        while let found = text.range(of: "<" + name, range: searchStart..<text.endIndex) {
            guard found.upperBound < text.endIndex else { return false }
            switch text[found.upperBound] {
            case " ", ">", "/", "\n", "\r", "\t":
                return true
            default:
                searchStart = found.upperBound
            }
        }
        return false
    }
}
