//
//  RSSAtomParsers.swift
//  SignalDeck
//
//  Minimal RSS + Atom parsers matching FeedIngestor signatures.
//
//  Swift 6 • iOS 17+
//

import Foundation

enum RSSAtomParsers {

    static func parseRSS(data: Data, source: FeedSource) -> [ParsedHeadline] {
        let p = RSSParser(source: source)
        p.parse(data: data)
        return p.items
    }

    static func parseAtom(data: Data, source: FeedSource) -> [ParsedHeadline] {
        let p = AtomParser(source: source)
        p.parse(data: data)
        return p.items
    }
}

// MARK: - RSS

private final class RSSParser: NSObject, XMLParserDelegate {
    private let source: FeedSource
    fileprivate private(set) var items: [ParsedHeadline] = []

    private var buffer: String = ""

    private var inItem = false
    private var title = ""
    private var link = ""
    private var pubDate = ""
    private var desc = ""
    private var imageURL = ""

    init(source: FeedSource) {
        self.source = source
        super.init()
    }

    func parse(data: Data) {
        let p = XMLParser(data: data)
        p.delegate = self
        p.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String : String] = [:]) {
        buffer = ""
        let name = elementName.lowercased()

        if name == "item" {
            inItem = true
            title = ""; link = ""; pubDate = ""; desc = ""; imageURL = ""
        }

        if inItem, (name == "media:content" || name == "media:thumbnail") {
            if let url = attributeDict["url"] { imageURL = url }
        }
        if inItem, name == "enclosure", attributeDict["type"]?.lowercased().hasPrefix("image/") == true {
            if let url = attributeDict["url"] { imageURL = url }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {

        let name = elementName.lowercased()
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)

        guard inItem else { buffer = ""; return }

        switch name {
        case "title":
            if title.isEmpty { title = text }
        case "link":
            if link.isEmpty { link = text }
        case "pubdate":
            if pubDate.isEmpty { pubDate = text }
        case "description":
            if desc.isEmpty { desc = text } else { desc += " " + text }
        case "content:encoded":
            if desc.isEmpty { desc = text }
        case "item":
            inItem = false
            emitItem()
        default:
            break
        }

        buffer = ""
    }

    private func emitItem() {
        let cleanedTitle = TextSanitizer.cleanTitle(title)
        guard !cleanedTitle.isEmpty else { return }

        guard let cleanedLink = URLTools.normalize(link) else { return }
        let domain = URLTools.domain(from: cleanedLink)
        let published = parseRFC822(pubDate)

        // ContentPolicy never stores excerpts/images, so don't spend time cleaning them.
        let summary = ContentPolicy.storesExcerpts ? TextSanitizer.cleanBody(desc) : nil
        let img = ContentPolicy.storesImages ? URLTools.normalize(imageURL) : nil

        items.append(
            ParsedHeadline(
                title: cleanedTitle,
                url: cleanedLink,
                domain: domain,
                publishedAt: published,
                sourceID: source.id,
                sourceName: source.name,
                sourceDefaultRegion: source.defaultRegion,
                summary: summary,
                imageURL: img
            )
        )
    }

    private func parseRFC822(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }

        if let d = DateParsing.rfc822.date(from: t) { return d }
        return DateParsing.rfc822NoWeekday.date(from: t)
    }
}

// MARK: - Atom

private final class AtomParser: NSObject, XMLParserDelegate {
    private let source: FeedSource
    fileprivate private(set) var items: [ParsedHeadline] = []

    private var buffer: String = ""

    private var inEntry = false
    private var title = ""
    private var link = ""
    private var updated = ""
    private var summary = ""
    private var content = ""
    private var imageURL = ""

    init(source: FeedSource) {
        self.source = source
        super.init()
    }

    func parse(data: Data) {
        let p = XMLParser(data: data)
        p.delegate = self
        p.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String : String] = [:]) {

        buffer = ""
        let name = elementName.lowercased()

        if name == "entry" {
            inEntry = true
            title = ""; link = ""; updated = ""; summary = ""; content = ""; imageURL = ""
        }

        if inEntry, name == "link" {
            let rel = (attributeDict["rel"] ?? "alternate").lowercased()
            if rel == "alternate", let href = attributeDict["href"] {
                if link.isEmpty { link = href }
            } else if link.isEmpty, let href = attributeDict["href"] {
                link = href
            }
        }

        if inEntry, name == "media:content" || name == "media:thumbnail" {
            if let url = attributeDict["url"] { imageURL = url }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {

        let name = elementName.lowercased()
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)

        guard inEntry else { buffer = ""; return }

        switch name {
        case "title":
            if title.isEmpty { title = text }
        case "updated", "published":
            if updated.isEmpty { updated = text }
        case "summary":
            if summary.isEmpty { summary = text } else { summary += " " + text }
        case "content":
            if content.isEmpty { content = text } else { content += " " + text }
        case "entry":
            inEntry = false
            emitEntry()
        default:
            break
        }

        buffer = ""
    }

    private func emitEntry() {
        let cleanedTitle = TextSanitizer.cleanTitle(title)
        guard !cleanedTitle.isEmpty else { return }

        guard let cleanedLink = URLTools.normalize(link) else { return }
        let domain = URLTools.domain(from: cleanedLink)

        let published = parseISO8601(updated)
        let merged = content.isEmpty ? summary : content
        let cleanedSummary = ContentPolicy.storesExcerpts ? TextSanitizer.cleanBody(merged) : nil
        let img = ContentPolicy.storesImages ? URLTools.normalize(imageURL) : nil

        items.append(
            ParsedHeadline(
                title: cleanedTitle,
                url: cleanedLink,
                domain: domain,
                publishedAt: published,
                sourceID: source.id,
                sourceName: source.name,
                sourceDefaultRegion: source.defaultRegion,
                summary: cleanedSummary,
                imageURL: img
            )
        )
    }

    private func parseISO8601(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }

        if let d = DateParsing.iso.date(from: t) { return d }
        return DateParsing.isoFractional.date(from: t)
    }
}

// MARK: - Shared date parsers
//
// DateFormatter / ISO8601DateFormatter are expensive to create; building one per feed item made
// refresh noticeably slower. These are created once and reused (parsing runs on one actor at a time).

private enum DateParsing {
    static let rfc822: DateFormatter = make("EEE, dd MMM yyyy HH:mm:ss Z")
    static let rfc822NoWeekday: DateFormatter = make("dd MMM yyyy HH:mm:ss Z")

    static let iso = ISO8601DateFormatter()
    static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = format
        return f
    }
}
