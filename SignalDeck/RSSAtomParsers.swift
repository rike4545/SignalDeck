//
//  RSSAtomParsers.swift
//  SignalDeck
//
//  RSS and Atom parsers. Both read CDATA sections (many publishers wrap titles and
//  descriptions in them), tolerate XHTML content, and fall back to the guid when a
//  link is missing.
//
//  Swift 6 • iOS 17+
//

import Foundation
#if os(Linux)
import FoundationXML
#endif

enum RSSAtomParsers {

    static func parseRSS(data: Data, source: FeedSourceRef) -> [ParsedHeadline] {
        let p = RSSParser(source: source)
        p.parse(data: data)
        return p.items
    }

    static func parseAtom(data: Data, source: FeedSourceRef) -> [ParsedHeadline] {
        let p = AtomParser(source: source)
        p.parse(data: data)
        return p.items
    }
}

// MARK: - RSS

private final class RSSParser: NSObject, XMLParserDelegate {
    private let source: FeedSourceRef
    fileprivate private(set) var items: [ParsedHeadline] = []

    private var buffer: String = ""

    private var inItem = false
    private var title = ""
    private var link = ""
    private var guid = ""
    private var pubDate = ""
    private var desc = ""
    private var encoded = ""
    private var imageURL = ""

    init(source: FeedSourceRef) {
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
            title = ""; link = ""; guid = ""; pubDate = ""; desc = ""; encoded = ""; imageURL = ""
        }

        guard inItem else { return }

        if name == "media:content" || name == "media:thumbnail" {
            if imageURL.isEmpty, let url = attributeDict["url"] { imageURL = url }
        }
        if name == "enclosure", attributeDict["type"]?.lowercased().hasPrefix("image/") == true {
            if imageURL.isEmpty, let url = attributeDict["url"] { imageURL = url }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    /// XMLParser delivers CDATA here, not in foundCharacters. Missing this drops every CDATA title.
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) {
            buffer += text
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {

        let name = elementName.lowercased()
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""

        guard inItem else { return }

        switch name {
        case "title":
            if title.isEmpty { title = text }
        case "link":
            if link.isEmpty { link = text }
        case "guid":
            if guid.isEmpty { guid = text }
        case "pubdate", "dc:date", "published", "updated":
            if pubDate.isEmpty { pubDate = text }
        case "description":
            if desc.isEmpty { desc = text }
        case "content:encoded":
            if encoded.isEmpty { encoded = text }
        case "item":
            inItem = false
            emitItem()
        default:
            break
        }
    }

    private func emitItem() {
        let item = FeedItemBuilder.make(
            source: source,
            title: title,
            link: link.isEmpty ? guid : link,
            publishedAt: FeedDateParser.parse(pubDate),
            summaryHTML: desc.isEmpty ? encoded : desc,
            bodyHTML: encoded,
            imageURL: imageURL
        )
        if let item { items.append(item) }
    }
}

// MARK: - Atom

private final class AtomParser: NSObject, XMLParserDelegate {
    private let source: FeedSourceRef
    fileprivate private(set) var items: [ParsedHeadline] = []

    private var buffer: String = ""

    private var inEntry = false
    /// "summary" or "content" while its text is being collected. XHTML content has child
    /// elements, so their text is gathered into the same buffer instead of being reset.
    private var openField: String?

    private var title = ""
    private var link = ""
    private var updated = ""
    private var summary = ""
    private var content = ""
    private var imageURL = ""

    init(source: FeedSourceRef) {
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

        let name = elementName.lowercased()
        if openField == nil { buffer = "" }

        if name == "entry" {
            inEntry = true
            title = ""; link = ""; updated = ""; summary = ""; content = ""; imageURL = ""
            openField = nil
            return
        }
        guard inEntry else { return }

        if openField == nil, name == "summary" || name == "content" {
            openField = name
            buffer = ""
            return
        }

        if name == "link", let href = attributeDict["href"] {
            let rel = (attributeDict["rel"] ?? "alternate").lowercased()
            let type = (attributeDict["type"] ?? "").lowercased()
            if rel == "enclosure" {
                if imageURL.isEmpty, type.hasPrefix("image/") { imageURL = href }
            } else if rel == "alternate", link.isEmpty {
                link = href
            }
        }

        if name == "media:content" || name == "media:thumbnail" {
            let type = (attributeDict["type"] ?? "").lowercased()
            if imageURL.isEmpty, type.isEmpty || type.hasPrefix("image/"), let url = attributeDict["url"] {
                imageURL = url
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) {
            buffer += text
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {

        let name = elementName.lowercased()
        guard inEntry else { buffer = ""; return }

        if let field = openField {
            if name == field {
                let value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if field == "summary" {
                    if summary.isEmpty { summary = value }
                } else {
                    if content.isEmpty { content = value }
                }
                openField = nil
                buffer = ""
            } else {
                // Keep words from separate XHTML elements apart.
                buffer += " "
            }
            return
        }

        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""

        switch name {
        case "title":
            if title.isEmpty { title = text }
        case "updated", "published":
            if updated.isEmpty { updated = text }
        case "entry":
            inEntry = false
            emitEntry()
        default:
            break
        }
    }

    private func emitEntry() {
        let item = FeedItemBuilder.make(
            source: source,
            title: title,
            link: link,
            publishedAt: FeedDateParser.parse(updated),
            summaryHTML: summary.isEmpty ? content : summary,
            bodyHTML: content,
            imageURL: imageURL
        )
        if let item { items.append(item) }
    }
}
