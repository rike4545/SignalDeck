//
//  JSONFeedParser.swift
//  SignalDeck
//
//  JSON Feed 1.0 and 1.1 (jsonfeed.org). Items are read into the same
//  ParsedHeadline shape as RSS and Atom.
//
//  Swift 6 • iOS 17+
//

import Foundation

enum JSONFeedParser {

    private struct Feed: Decodable {
        let items: [Item]?
    }

    private struct Item: Decodable {
        let id: String?
        let url: String?
        let externalURL: String?
        let title: String?
        let summary: String?
        let contentHTML: String?
        let contentText: String?
        let image: String?
        let bannerImage: String?
        let datePublished: String?

        enum CodingKeys: String, CodingKey {
            case id, url, title, summary, image
            case externalURL = "external_url"
            case contentHTML = "content_html"
            case contentText = "content_text"
            case bannerImage = "banner_image"
            case datePublished = "date_published"
        }
    }

    static func parse(data: Data, source: FeedSourceRef) -> [ParsedHeadline] {
        guard let feed = try? JSONDecoder().decode(Feed.self, from: data) else { return [] }

        return (feed.items ?? []).compactMap { item -> ParsedHeadline? in
            // Link posts carry external_url; a plain id is used only when it is itself a web URL.
            let candidates: [String?] = [item.url, item.externalURL, item.id]
            guard let link = candidates
                .compactMap({ $0 })
                .first(where: { URLTools.httpURL($0) != nil })
            else { return nil }

            // Title is optional in JSON Feed. Without one, the start of the text stands in.
            let title: String
            if let explicit = item.title {
                title = TextSanitizer.cleanTitle(explicit)
            } else {
                let body = TextSanitizer.cleanBody(item.contentText ?? item.contentHTML) ?? ""
                title = TextSanitizer.truncate(body, to: 140)
            }

            return FeedItemBuilder.make(
                source: source,
                title: title,
                link: link,
                publishedAt: FeedDateParser.parse(item.datePublished),
                summaryHTML: item.summary ?? item.contentText ?? item.contentHTML,
                bodyHTML: item.contentHTML,
                imageURL: item.image ?? item.bannerImage
            )
        }
    }
}
