//
//  SignalDeckApp.swift
//  SignalDeck
//
//  - Injects SignalDeckStore as EnvironmentObject
//  - Opens the shared SwiftData store (see SignalDeckStorage)
//  - Registers + schedules Background Refresh (requires Info.plist identifiers + capability)
//  - Seeds a small set of HTTPS-first RSS sources for a reliable first run
//
//  Swift 6 • iOS 17+
//

import SwiftUI
import SwiftData
import BackgroundTasks

@main
@MainActor
struct SignalDeckApp: App {

    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var store = SignalDeckStore()
    private let container: ModelContainer

    init() {
        FirebaseBootstrap.configureIfAvailable()
        self.container = SignalDeckStorage.makeAppContainer()

        // Mobile Ads starts in AdConsentGate, after Google's consent form.
        BackgroundRefresh.register()
        BackgroundRefresh.schedule(afterMinutes: 60)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .modelContainer(container)
                .removeAdsSupportPrompts()
                .task {
                    await RemoveAdsStore.shared.loadEntitlement()
                    await AdConsentGate.shared.gatherConsentAndStartAds(
                        skipAds: RemoveAdsStore.shared.isAdFree
                    )
                }
                .task {
                    await RemoveAdsStore.shared.loadProduct()
                }
                .task {
                    await seedPresetsIfEmpty()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background {
                        BackgroundRefresh.schedule(afterMinutes: 90)
                    }
                    if newPhase == .active {
                        Task {
                            await AdConsentGate.shared.retryIfNeeded(
                                skipAds: RemoveAdsStore.shared.isAdFree
                            )
                        }
                    }
                }
        }
    }

    // MARK: - Preset seeding (HTTPS-first)

    private struct Preset: Sendable {
        let name: String
        let homepage: String
        let feed: String
        let type: SourceType
        let regionRaw: String
        /// Publisher presets were added in a later release. Installs that
        /// already have sources get only these, once.
        var isPublisher: Bool = false
    }

    private static let publisherSeedKey = "sd_seeded_publishers_v1"

    private func seedPresetsIfEmpty() async {
        let ctx = ModelContext(container)
        let count = (try? ctx.fetchCount(FetchDescriptor<FeedSource>())) ?? 0
        let seedAll = count == 0
        let seedPublishers = !UserDefaults.standard.bool(forKey: Self.publisherSeedKey)
        guard seedAll || seedPublishers else { return }

        // Small, reliable starter set (all HTTPS feeds) to reduce “HTML list page” fragility.
        // (Feed URLs are commonly published by the sites. See citations in chat around this section.)
        let presets: [Preset] = [
            // Long Island / Riverhead
            .init(
                name: "RiverheadLOCAL",
                homepage: "https://riverheadlocal.com",
                feed: "https://riverheadlocal.com/feed/",
                type: .rss,
                regionRaw: "longIsland"
            ),

            // New England
            .init(
                name: "Boston.com (Local News)",
                homepage: "https://www.boston.com/tag/local-news/",
                feed: "https://www.boston.com/tag/local-news/?feed=rss",
                type: .rss,
                regionRaw: "ma"
            ),
            .init(
                name: "CT Mirror",
                homepage: "https://ctmirror.org",
                feed: "https://ctmirror.org/feed/",
                type: .rss,
                regionRaw: "ct"
            ),

            // National
            .init(
                name: "BBC News",
                homepage: "https://www.bbc.co.uk/news",
                feed: "https://feeds.bbci.co.uk/news/rss.xml",
                type: .rss,
                regionRaw: "national"
            ),
            .init(
                name: "CNN Top Stories",
                homepage: "https://www.cnn.com",
                feed: "https://rss.cnn.com/rss/cnn_topstories.rss",
                type: .rss,
                regionRaw: "national"
            ),
            .init(
                name: "The Guardian (US News)",
                homepage: "https://www.theguardian.com/us-news",
                feed: "https://www.theguardian.com/us-news/rss",
                type: .rss,
                regionRaw: "national"
            ),

            // Publishers. Their feeds are published by the sites; paywalled
            // articles open in the reader as the publisher serves them.
            .init(
                name: "The New York Times (Top Stories)",
                homepage: "https://www.nytimes.com",
                feed: "https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml",
                type: .rss,
                regionRaw: "national",
                isPublisher: true
            ),
            .init(
                name: "Bloomberg (Markets)",
                homepage: "https://www.bloomberg.com/markets",
                feed: "https://www.bloomberg.com/feeds/markets/news.rss",
                type: .rss,
                regionRaw: "national",
                isPublisher: true
            ),
            .init(
                name: "Newsday (Most Recent)",
                homepage: "https://www.newsday.com",
                feed: "https://www.newsday.com/api/rss/recent",
                type: .atom,
                regionRaw: "longIsland",
                isPublisher: true
            ),
            .init(
                name: "Hartford Courant",
                homepage: "https://www.courant.com",
                feed: "https://www.courant.com/feed/",
                type: .rss,
                regionRaw: "ct",
                isPublisher: true
            )
        ]

        let existing = Set(
            (try? ctx.fetch(FetchDescriptor<FeedSource>()))?
                .compactMap { URLTools.normalize($0.feedURL)?.lowercased() } ?? []
        )

        var added = 0
        for p in presets where seedAll || p.isPublisher {
            guard let normalizedFeed = URLTools.normalize(p.feed)?.lowercased() else { continue }
            if existing.contains(normalizedFeed) { continue }

            let region = Region(rawValue: p.regionRaw) ?? .national

            let src = FeedSource(
                name: p.name,
                homepageURL: URLTools.normalize(p.homepage) ?? p.homepage,
                feedURL: URLTools.normalize(p.feed) ?? p.feed,
                type: p.type,
                enabled: true,
                defaultRegion: region
            )
            ctx.insert(src)
            added += 1
        }

        try? ctx.save()
        UserDefaults.standard.set(true, forKey: Self.publisherSeedKey)
        // A new install shows Home's own "Get Stories" prompt instead of a message.
        if added > 0, !seedAll {
            store.showToast(.success, added == 1 ? "1 new source added" : "\(added) new sources added")
        }
    }
}
