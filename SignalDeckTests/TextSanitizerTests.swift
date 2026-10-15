//
//  TextSanitizerTests.swift
//  SignalDeckTests
//
//  Feed titles go through TextSanitizer for every item on every refresh, so it must be both fast
//  (no HTML importer) and correct for the markup real feeds send.
//

import Foundation
import Testing
@testable import SignalDeck

@MainActor
struct TextSanitizerTests {

    @Test func plainTextPassesThrough() {
        #expect(TextSanitizer.cleanTitle("Town board approves budget") == "Town board approves budget")
    }

    @Test func decodesNamedAndNumericEntities() {
        #expect(TextSanitizer.cleanTitle("  Fish &amp; Chips &#8211; Riverhead  ") == "Fish & Chips \u{2013} Riverhead")
        #expect(TextSanitizer.cleanTitle("It&#8217;s &quot;open&quot;") == "It\u{2019}s \"open\"")
        #expect(TextSanitizer.cleanTitle("Caf&#xE9; night") == "Caf\u{E9} night")
    }

    @Test func stripsTagsAndKeepsWordsSeparate() {
        #expect(TextSanitizer.cleanTitle("<b>Breaking</b>: storm<br>warning") == "Breaking: storm warning")
        #expect(TextSanitizer.cleanTitle("Hello<p>World</p>") == "Hello World")
    }

    @Test func escapedTagsStayText() {
        #expect(TextSanitizer.cleanTitle("&lt;b&gt;not a tag&lt;/b&gt;") == "<b>not a tag</b>")
    }

    @Test func leavesStrayMarkupCharactersAlone() {
        #expect(TextSanitizer.cleanTitle("Tom & Jerry") == "Tom & Jerry")
        #expect(TextSanitizer.cleanTitle("5 < 6 and more") == "5 < 6 and more")
        #expect(TextSanitizer.cleanTitle("Tom &unknown; Jerry") == "Tom &unknown; Jerry")
        #expect(TextSanitizer.cleanTitle("&#99999999999;") == "&#99999999999;")
        #expect(TextSanitizer.cleanTitle("&#xD800;") == "&#xD800;")
    }

    @Test func collapsesWhitespace() {
        #expect(TextSanitizer.cleanTitle("a\u{00A0}\u{00A0}b\n\n c") == "a b c")
        #expect(TextSanitizer.cleanBody("   ") == nil)
        #expect(TextSanitizer.cleanBody(nil) == nil)
    }

    @Test func keepsEmoji() {
        #expect(TextSanitizer.cleanTitle("\u{1F600} emoji &amp; text") == "\u{1F600} emoji & text")
    }
}
