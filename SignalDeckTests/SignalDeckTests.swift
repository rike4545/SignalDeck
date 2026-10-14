//
//  SignalDeckTests.swift
//  SignalDeckTests
//
//  Created by Bryan on 2/19/26.
//  File Created and Coded by Bryan Carroll, Riverhead, NY.
//  All rights reserved. Copyright 2026.
//

import Foundation
import Testing
@testable import SignalDeck

private struct ReminderManagerStub: MeetingNoteReminderScheduling {
    func syncReminder(for note: MeetingNote) async {}
    func removeReminder(for note: MeetingNote) async {}
}

@MainActor
struct SignalDeckTests {

    @Test func sectionDefinitionsHaveValidHTTPSURLs() async throws {
        #expect(!NewsSection.all.isEmpty)

        for section in NewsSection.all {
            #expect(section.url.scheme == "https")
            #expect(section.url.host != nil)
        }
    }

    @Test func sectionIDsAreUnique() async throws {
        let ids = NewsSection.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func publisherFeedURLsAreHTTPS() async throws {
        #expect(!NewsSection.feedSources.isEmpty)

        for source in NewsSection.feedSources {
            #expect(source.feedURL.scheme == "https")
            #expect(source.feedURL.host != nil)
        }
    }

    @Test func articleNormalizesDuplicateTopics() async throws {
        let article = Article(
            title: "Test",
            url: URL(string: "https://example.com/story")!,
            publishedAt: .now,
            summary: "Summary",
            topics: [" Town ", "town", "", "Public Safety"]
        )

        #expect(article.topics == ["Town", "Public Safety"])
        #expect(article.primaryTopic == "Town")
    }

    @Test func rssParserStripsMarkupAndSortsNewestFirst() async throws {
        let feed = """
        <rss><channel>
        <item>
        <title>Older story</title>
        <link>https://example.com/older</link>
        <pubDate>Mon, 10 Feb 2025 10:00:00 +0000</pubDate>
        <description><![CDATA[<p>Older &amp; archived</p>]]></description>
        <category>News</category>
        </item>
        <item>
        <title>Newer story</title>
        <link>https://example.com/newer</link>
        <pubDate>Mon, 10 Feb 2025 12:00:00 +0000</pubDate>
        <description><![CDATA[<p>Fresh &#8217; update</p>]]></description>
        <category>Alerts</category>
        </item>
        </channel></rss>
        """

        let parsed = RSSFeedParser.parse(data: Data(feed.utf8))

        #expect(parsed.count == 2)
        #expect(parsed.first?.title == "Newer story")
        #expect(parsed.first?.summary == "Fresh ' update")
        #expect(parsed.last?.summary == "Older & archived")
    }

    @Test func headlinesBrowsePreferencesRoundTrip() async throws {
        let suiteName = "SignalDeckTests.browsePreferences"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        let preferences = HeadlinesBrowsePreferences(
            query: "board",
            filterRawValue: HeadlinesFilter.unread.rawValue,
            selectedTopic: "Weather",
            sortOrderRawValue: HeadlinesSortOrder.topic.rawValue
        )
        preferences.persist(defaults: defaults)

        let reloaded = HeadlinesBrowsePreferences.load(defaults: defaults)

        #expect(reloaded.query == "board")
        #expect(reloaded.filter == .unread)
        #expect(reloaded.selectedTopic == "Weather")
        #expect(reloaded.sortOrder == .topic)
        #expect(reloaded.hasActiveFilters)

        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func appLinksParseWidgetRoutes() async throws {
        let headlinesRoute = try #require(AppLinks.route(for: AppLinks.widgetHeadlinesURL))
        #expect(headlinesRoute == .headlines)

        let articleURL = URL(string: "https://example.com/story")!
        let widgetURL = AppLinks.widgetArticleURL(for: articleURL)
        let parsed = try #require(AppLinks.route(for: widgetURL))

        #expect(parsed == .article(articleURL))
    }

    @Test func meetingNotePolishResultSupportsPreviewIdentity() async throws {
        let result = MeetingNotePolishResult(
            titleSuggestion: "Town Board Budget Review",
            takeaway: "Board members delayed a final vote.",
            followUp: "Confirm the rescheduled hearing date.",
            polishedBody: "Budget discussion continued with several unresolved questions."
        )

        #expect(!result.id.isEmpty)
        #expect(result.polishedBody.contains("Budget discussion"))
    }

    @Test func savedArticlesStoreDeduplicatesPersistedEntries() async throws {
        let suiteName = "SignalDeckTests.saved"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        let article = Article(
            title: "Saved",
            url: URL(string: "https://example.com/saved")!,
            publishedAt: .now,
            summary: "Summary"
        )
        let data = try JSONEncoder().encode([article, article])
        defaults.set(data, forKey: "saved_articles")

        let store = SavedArticlesStore(defaults: defaults)

        #expect(store.savedArticles.count == 1)

        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func meetingNotesStoreIgnoresBlankDraftsAndPersistsRealNotes() async throws {
        let suiteName = "SignalDeckTests.notes"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        let store = MeetingNotesStore(defaults: defaults, reminderManager: ReminderManagerStub())
        let blankDraft = store.makeDraftNote()
        store.saveDraftIfNeeded(blankDraft)
        #expect(store.notes.isEmpty)

        var note = store.makeDraftNote(meetingType: .townBoard)
        note.title = "Town Board March 9"
        note.takeaway = "Budget vote moved forward"
        store.update(note)

        let reloaded = MeetingNotesStore(defaults: defaults, reminderManager: ReminderManagerStub())
        #expect(reloaded.notes.count == 1)
        #expect(reloaded.notes.first?.title == "Town Board March 9")

        defaults.removePersistentDomain(forName: suiteName)
    }

}
