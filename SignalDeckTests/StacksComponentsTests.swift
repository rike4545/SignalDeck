//
//  StacksComponentsTests.swift
//  SignalDeckTests
//
//  The source dots on every stack card derive from outlet names, so the mapping must be stable
//  (same outlet, same dot, every launch) and readable for odd names.
//

import Foundation
import SwiftUI
import Testing
@testable import SignalDeck

@MainActor
struct StacksComponentsTests {

    @Test func initialSkipsLeadingArticleAndWhitespace() {
        #expect(SourceDots.initial(of: "The Suffolk Times") == "S")
        #expect(SourceDots.initial(of: "  riverheadLOCAL ") == "R")
        #expect(SourceDots.initial(of: "the northforker sun") == "N")
    }

    @Test func initialHandlesDigitsAndSymbols() {
        #expect(SourceDots.initial(of: "9News") == "9")
        #expect(SourceDots.initial(of: "!!!") == "•")
        #expect(SourceDots.initial(of: "") == "•")
    }

    @Test func outletsInOneStackGetDistinctColors() {
        // RiverheadLOCAL and The Suffolk Times share a hash bucket; they must still look different together.
        let names = ["RiverheadLOCAL", "The Suffolk Times", "The Northforker Sun", "Newsday"]
        let colors = SourceDots.colors(for: names)
        #expect(colors.count == names.count)
        #expect(Set(colors).count == names.count)
        #expect(colors == SourceDots.colors(for: names))
    }

    @Test func colorIsStableAndCaseInsensitive() {
        #expect(SourceDots.color(for: "Newsday") == SourceDots.color(for: "newsday"))
        #expect(SourceDots.color(for: "Newsday") == SourceDots.color(for: "Newsday"))
    }
}
