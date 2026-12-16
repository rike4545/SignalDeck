import Foundation
import Testing
@testable import SignalDeck

@MainActor
struct FeedParsingTests {

    private let source = FeedSourceRef(id: UUID(), name: "Test Feed", defaultRegion: .longIsland)

    private func rss(_ items: String) -> Data {
        Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0"><channel><title>Test</title>\(items)</channel></rss>
        """.utf8)
    }

    // MARK: - RSS

    @Test func cdataTitleAndDescriptionAreKept() {
        let items = RSSAtomParsers.parseRSS(data: rss("""
        <item>
          <title><![CDATA[Storm &amp; surge hits <b>Suffolk</b>]]></title>
          <link>https://example.com/story-1</link>
          <pubDate>Tue, 16 Dec 2026 10:00:00 GMT</pubDate>
          <description><![CDATA[<p>Coastal flooding is expected tonight.</p><img src="https://example.com/a.jpg"/>]]></description>
        </item>
        """), source: source)

        #expect(items.count == 1)
        #expect(items.first?.title == "Storm & surge hits Suffolk")
        #expect(items.first?.summary == "Coastal flooding is expected tonight.")
        #expect(items.first?.imageURL == "https://example.com/a.jpg")
        #expect(items.first?.publishedAt == FeedDateParser.parse("2026-12-16T10:00:00Z"))
    }

    @Test func guidStandsInWhenLinkIsMissing() {
        let items = RSSAtomParsers.parseRSS(data: rss("""
        <item>
          <title>No link here</title>
          <guid isPermaLink="true">https://example.com/guid-story</guid>
        </item>
        """), source: source)

        #expect(items.first?.url == "https://example.com/guid-story")
    }

    @Test func itemsWithoutAUsableLinkAreSkipped() {
        let items = RSSAtomParsers.parseRSS(data: rss("""
        <item><title>Only a mailto</title><link>mailto:editor@example.com</link></item>
        """), source: source)

        #expect(items.isEmpty)
    }

    @Test func relativeImagesResolveAgainstTheStoryLink() {
        let items = RSSAtomParsers.parseRSS(data: rss("""
        <item>
          <title>Relative image</title>
          <link>https://example.com/news/story</link>
          <description><![CDATA[<img src="/images/photo.jpg">Text]]></description>
        </item>
        """), source: source)

        #expect(items.first?.imageURL == "https://example.com/images/photo.jpg")
    }

    // MARK: - Atom

    @Test func atomXHTMLContentKeepsItsText() {
        let data = Data("""
        <?xml version="1.0" encoding="utf-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry>
            <title>Budget vote set</title>
            <link rel="alternate" href="https://example.com/budget"/>
            <link rel="enclosure" type="image/jpeg" href="https://example.com/budget.jpg"/>
            <published>2026-12-16T10:00:00Z</published>
            <content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml"><p>Lawmakers</p><p>vote Thursday.</p></div></content>
          </entry>
        </feed>
        """.utf8)

        let items = RSSAtomParsers.parseAtom(data: data, source: source)

        #expect(items.count == 1)
        #expect(items.first?.url == "https://example.com/budget")
        #expect(items.first?.summary == "Lawmakers vote Thursday.")
        #expect(items.first?.imageURL == "https://example.com/budget.jpg")
    }

    // MARK: - JSON Feed

    @Test func jsonFeedItemsParse() {
        let data = Data("""
        {"version":"https://jsonfeed.org/version/1.1","title":"Test","items":[
          {"id":"1","url":"https://example.com/a","title":"Council approves plan",
           "summary":"Short summary.","date_published":"2026-12-16T09:30:00-05:00","image":"/img/a.jpg"},
          {"id":"2","url":"https://example.com/b","title":""},
          {"id":"tag:example.com,2026:3","external_url":"https://example.com/c","title":"Link post"}
        ]}
        """.utf8)

        let items = JSONFeedParser.parse(data: data, source: source)

        #expect(items.map(\.url) == ["https://example.com/a", "https://example.com/c"])
        #expect(items.first?.summary == "Short summary.")
        #expect(items.first?.imageURL == "https://example.com/img/a.jpg")
        #expect(items.first?.publishedAt == FeedDateParser.parse("2026-12-16T14:30:00Z"))
    }

    // MARK: - Format detection

    @Test func detectsFormatFromContentNotFromTheConfiguredType() {
        #expect(FeedFormatDetector.detect(rss("")) == .rss)
        #expect(FeedFormatDetector.detect(Data("<feed xmlns=\"http://www.w3.org/2005/Atom\"></feed>".utf8)) == .atom)
        #expect(FeedFormatDetector.detect(Data("{\"version\":\"https://jsonfeed.org/version/1\",\"items\":[]}".utf8)) == .json)
        #expect(FeedFormatDetector.detect(Data("<!DOCTYPE html><html><body><feedback>x</feedback></body></html>".utf8)) == .html)
        #expect(FeedFormatDetector.detect(Data("plain text".utf8)) == nil)
    }

    // MARK: - Dates

    @Test func rfc822DatesWithZoneNamesAndMissingWeekdayParse() {
        #expect(FeedDateParser.parse("Tue, 16 Dec 2026 10:00:00 GMT") == FeedDateParser.parse("16 Dec 2026 10:00:00 +0000"))
        #expect(FeedDateParser.parse("16 Dec 2026 10:00:00 EST") == FeedDateParser.parse("16 Dec 2026 15:00:00 +0000"))
        #expect(FeedDateParser.parse("6 Dec 2026 10:00 +0000") != nil)
        #expect(FeedDateParser.parse("not a date") == nil)
    }

    @Test func iso8601DatesWithOffsetsAndFractionsParse() {
        #expect(FeedDateParser.parse("2026-12-16T10:00:00Z") == FeedDateParser.parse("2026-12-16T05:00:00-05:00"))
        #expect(FeedDateParser.parse("2026-12-16T10:00:00.250Z") != nil)
    }

    // MARK: - Text

    @Test func htmlIsStrippedAndEntitiesDecodedOnce() {
        #expect(TextSanitizer.cleanBody("<p>Rock &amp; roll &#8217;n&#x27; &lt;b&gt;</p>") == "Rock & roll \u{2019}n' <b>")
        #expect(TextSanitizer.cleanBody("<b>Hart</b>ford") == "Hartford")
        #expect(TextSanitizer.cleanBody("Stocks <script>alert(1)</script>rose 5 < 6") == "Stocks rose 5 < 6")
    }

    @Test func summaryDropsFeedFootersAndRepeatedTitles() {
        let body = "<p>The council voted 5-2 to approve the plan on Tuesday night.</p><p>The post Council approves plan appeared first on Example News.</p>"
        #expect(TextSanitizer.summary(from: body, title: "Council approves plan")
            == "The council voted 5-2 to approve the plan on Tuesday night.")
        #expect(TextSanitizer.summary(from: "<p>Council approves plan</p>", title: "Council approves plan") == nil)
    }

    @Test func longSummariesTruncateAtAWordBoundary() {
        let long = String(repeating: "word ", count: 200)
        let summary = TextSanitizer.summary(from: long, title: "Headline")

        #expect(summary != nil)
        #expect((summary?.count ?? 0) <= TextSanitizer.maxSummaryLength + 1)
        #expect(summary?.hasSuffix("…") == true)
    }
}
