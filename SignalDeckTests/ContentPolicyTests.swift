//
//  ContentPolicyTests.swift
//  SignalDeckTests
//
//  Guards the publisher-respect rules (see docs/CONTENT_POLICY.md) and the accessibility plumbing.
//

import Foundation
import Testing
@testable import SignalDeck

@MainActor
struct ContentPolicyTests {

    @Test func policyFlagsStayHeadlineOnly() {
        #expect(ContentPolicy.storesExcerpts == false)
        #expect(ContentPolicy.storesImages == false)
        #expect(ContentPolicy.allowsHTMLScraping == false)
    }

    @Test func blockedHostsMatchSubdomainsButNotLookalikes() {
        let blocked = ["eastendlocal.com"]
        #expect(ContentPolicy.isBlocked("https://eastendlocal.com/story", blocked: blocked))
        #expect(ContentPolicy.isBlocked("https://www.eastendlocal.com/story", blocked: blocked))
        #expect(ContentPolicy.isBlocked("https://news.eastendlocal.com/story", blocked: blocked))
        #expect(!ContentPolicy.isBlocked("https://noteastendlocal.com/story", blocked: blocked))
        #expect(!ContentPolicy.isBlocked("https://riverheadlocal.com/story", blocked: blocked))
    }

    @Test func normalizedHostsStripWWWAndWhitespace() {
        let hosts = ContentPolicy.normalizedHosts(from: " WWW.Example.com,\nnewsday.com , ")
        #expect(hosts == ["example.com", "newsday.com"])
    }

    @Test func requiredBlockedHostsAlwaysApply() throws {
        let suite = "SignalDeckTests.policy.blocked"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set("example.org", forKey: ContentPolicy.blockedHostsKey)

        let blocked = ContentPolicy.blockedHosts(defaults: defaults)
        #expect(blocked.contains("example.org"))
        #expect(blocked.contains("eastendlocal.com"))
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func freshnessDelayReadsTheSharedSetting() throws {
        let suite = "SignalDeckTests.policy.delay"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)

        #expect(ContentPolicy.freshnessDelayInterval(defaults: defaults) == 0)
        for option in FreshnessDelayOption.allCases {
            defaults.set(option.rawValue, forKey: ContentPolicy.freshnessDelayKey)
            #expect(ContentPolicy.freshnessDelayInterval(defaults: defaults) == option.delayInterval)
        }
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func rssParserDropsExcerptsAndImages() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0"><channel><title>Test</title>
          <item>
            <title>Town board approves budget</title>
            <link>https://riverheadlocal.com/2026/budget</link>
            <description>The first paragraph of the story, which belongs to the publisher.</description>
            <pubDate>Mon, 02 Mar 2026 10:00:00 +0000</pubDate>
          </item>
        </channel></rss>
        """
        let source = FeedSource(
            name: "Test",
            homepageURL: "https://riverheadlocal.com",
            feedURL: "https://riverheadlocal.com/feed/",
            type: .rss,
            defaultRegion: .longIsland
        )
        let items = RSSAtomParsers.parseRSS(data: Data(xml.utf8), source: source)

        #expect(items.count == 1)
        #expect(items.first?.title == "Town board approves budget")
        #expect(items.first?.url.hasPrefix("https://riverheadlocal.com") == true)
        #expect(items.first?.summary == nil)
        #expect(items.first?.imageURL == nil)
    }

    @Test func defaultSourcesAreRSSOnly() {
        #expect(SourceType.selectable == [.rss, .atom])
    }
}

@MainActor
struct AccessibilityPlumbingTests {

    @Test func systemSettingsAreCombinedWithInAppToggles() throws {
        let suite = "SignalDeckTests.a11y"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)

        let settings = AppSettingsStore(defaults: defaults)
        #expect(settings.effectiveHighContrast == false)
        #expect(settings.effectiveReduceMotion == false)
        #expect(settings.needsNonColorCues == false)

        settings.systemIncreasedContrast = true
        settings.systemReduceMotion = true
        #expect(settings.effectiveHighContrast)
        #expect(settings.effectiveReduceMotion)
        #expect(settings.needsNonColorCues)

        settings.systemIncreasedContrast = false
        settings.systemReduceMotion = false
        settings.systemDifferentiateWithoutColor = true
        #expect(settings.needsNonColorCues)

        settings.systemDifferentiateWithoutColor = false
        settings.highContrastEnabled = true
        #expect(settings.effectiveHighContrast)

        defaults.removePersistentDomain(forName: suite)
    }

    @Test func toastsStayLongEnoughToRead() {
        #expect(A11y.dwellTime(for: "Saved.") >= 4)
        let long = String(repeating: "word ", count: 40)
        #expect(A11y.dwellTime(for: long) > A11y.dwellTime(for: "Saved."))
    }

    @Test func statusColorsMeetTextContrastOnWhite() {
        // WCAG AA for normal text is 4.5:1 against the light surface (#FFFFFF).
        func luminance(_ hex: UInt32) -> Double {
            func channel(_ v: UInt32) -> Double {
                let c = Double(v) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel((hex >> 16) & 0xFF) + 0.7152 * channel((hex >> 8) & 0xFF) + 0.0722 * channel(hex & 0xFF)
        }
        for hex: UInt32 in [0x9A4A00, 0xB3261E, 0x1B6E3A] {
            let ratio = 1.05 / (luminance(hex) + 0.05)
            #expect(ratio >= 4.5)
        }
    }
}
