//
//  PresetSourceSeeder.swift
//  SignalDeck
//
//  Created by Bryan on 12/14/25.
//


//
//  PresetSourceSeeder.swift
//  SignalDeck
//
//  Seeds the default local sources.
//  Also supports “Restore Presets” (adds missing presets without deleting user sources).
//

import Foundation
import SwiftData

@MainActor
enum PresetSourceSeeder {

    struct Preset: Hashable {
        let name: String
        let homepageURL: String
        let feedURL: String
        let type: SourceType
        let defaultRegion: Region
        let enabled: Bool
    }

    /// Call at launch. Seeds presets ONLY if there are no sources yet.
    static func seedIfEmpty(_ context: ModelContext) {
        do {
            let count = try context.fetchCount(FetchDescriptor<FeedSource>())
            guard count == 0 else { return }

            for p in presets {
                context.insert(
                    FeedSource(
                        name: p.name,
                        homepageURL: p.homepageURL,
                        feedURL: p.feedURL,
                        type: p.type,
                        enabled: p.enabled,
                        defaultRegion: p.defaultRegion
                    )
                )
            }

            try context.save()
        } catch {
            // If you have a toast system, you can surface this.
            // Otherwise, fail silently to avoid blocking app launch.
            print("PresetSourceSeeder.seedIfEmpty error:", error.localizedDescription)
        }
    }

    /// Adds any missing presets (does NOT delete existing sources).
    static func restorePresets(_ context: ModelContext) {
        do {
            let existing = try context.fetch(FetchDescriptor<FeedSource>())
            let existingKeys = Set(existing.compactMap { key(for: $0) })

            var didInsert = false
            for p in presets {
                let k = key(homepageURL: p.homepageURL, feedURL: p.feedURL)
                if !existingKeys.contains(k) {
                    context.insert(
                        FeedSource(
                            name: p.name,
                            homepageURL: p.homepageURL,
                            feedURL: p.feedURL,
                            type: p.type,
                            enabled: p.enabled,
                            defaultRegion: p.defaultRegion
                        )
                    )
                    didInsert = true
                }
            }

            if didInsert { try context.save() }
        } catch {
            print("PresetSourceSeeder.restorePresets error:", error.localizedDescription)
        }
    }

    // MARK: - Presets (THE ONLY DEFAULTS)

    /// Adjust Region assignments if your enum uses different naming.
    private static let presets: [Preset] = [
        // Local publishers whose RSS feeds the original Riverhead Local app already read.
        // National / third-party publishers are intentionally NOT bundled: add them yourself
        // once you have confirmed their feed terms allow use in a commercial app.
        .init(
            name: "RiverheadLOCAL",
            homepageURL: "https://riverheadlocal.com",
            feedURL: "https://riverheadlocal.com/feed/",
            type: .rss,
            defaultRegion: .longIsland,
            enabled: true
        ),
        .init(
            name: "The Suffolk Times",
            homepageURL: "https://suffolktimes.timesreview.com",
            feedURL: "https://suffolktimes.timesreview.com/feed/",
            type: .rss,
            defaultRegion: .longIsland,
            enabled: true
        ),
        .init(
            name: "The Northforker Sun",
            homepageURL: "https://northforksun.com",
            feedURL: "https://northforksun.com/feed/",
            type: .rss,
            defaultRegion: .longIsland,
            enabled: true
        )
    ]

    // MARK: - Dedup keys

    private static func key(for src: FeedSource) -> String {
        key(homepageURL: src.homepageURL, feedURL: src.feedURL)
    }

    private static func key(homepageURL: String, feedURL: String) -> String {
        // Prefer host-level identity (stable across feed changes).
        let h1 = normalizedHost(homepageURL)
        let h2 = normalizedHost(feedURL)
        return (h1.isEmpty ? h2 : h1)
    }

    private static func normalizedHost(_ s: String) -> String {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)) else { return "" }
        let host = (u.host ?? "").lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
