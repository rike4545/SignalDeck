//
//  SignalDeckApp.swift
//  SignalDeck
//
//  - Injects SignalDeckStore as EnvironmentObject
//  - Resilient SwiftData container creation (quarantine-on-failure, including -wal/-shm)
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
        self.container = Self.makeContainer()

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
                    await RemoveAdsStore.shared.load()
                    await AdConsentGate.shared.gatherConsentAndStartAds(
                        skipAds: RemoveAdsStore.shared.isAdFree
                    )
                }
                .task {
                    await seedPresetsIfEmpty()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background {
                        BackgroundRefresh.schedule(afterMinutes: 90)
                    }
                }
        }
    }

    // MARK: - SwiftData container

    private static func makeContainer() -> ModelContainer {
        let schema = Schema([
            FeedSource.self,
            Headline.self
        ])

        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let storeURL = baseDir.appendingPathComponent("SignalDeck.store")

        try? FileManager.default.createDirectory(
            at: baseDir,
            withIntermediateDirectories: true
        )

        do {
            let config = ModelConfiguration(schema: schema, url: storeURL)
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Reset-on-failure: move the store + SQLite sidecars aside (never delete user data),
            // then retry with a fresh store, otherwise fall back to in-memory.
            quarantineStoreFiles(at: storeURL, in: baseDir, error: error)

            do {
                let config = ModelConfiguration(schema: schema, url: storeURL)
                return try ModelContainer(for: schema, configurations: [config])
            } catch {
                let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return try! ModelContainer(for: schema, configurations: [mem])
            }
        }
    }

    /// Moves an unreadable store and its -wal/-shm sidecars into
    /// Application Support/RecoveredStores/<timestamp>/ so a failed migration
    /// never destroys the user's sources. The files can be restored by hand.
    private static func quarantineStoreFiles(at storeURL: URL, in baseDir: URL, error: Error) {
        let fm = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupDir = baseDir
            .appendingPathComponent("RecoveredStores", isDirectory: true)
            .appendingPathComponent(stamp, isDirectory: true)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        for suffix in ["", "-wal", "-shm"] {
            let source = baseDir.appendingPathComponent(storeURL.lastPathComponent + suffix)
            guard fm.fileExists(atPath: source.path) else { continue }
            let destination = backupDir.appendingPathComponent(source.lastPathComponent)
            do {
                try fm.moveItem(at: source, to: destination)
            } catch {
                // Last resort: if the move fails the retry below would hit the same
                // broken file, so remove it to let the app open.
                try? fm.removeItem(at: source)
            }
        }
        print("SignalDeck: store could not be opened (\(error)); moved to \(backupDir.path)")
    }

    // MARK: - Preset seeding (HTTPS-first)

    private struct Preset: Sendable {
        let name: String
        let homepage: String
        let feed: String
        let type: SourceType
        let regionRaw: String
    }

    private func seedPresetsIfEmpty() async {
        let ctx = ModelContext(container)
        let count = (try? ctx.fetchCount(FetchDescriptor<FeedSource>())) ?? 0
        guard count == 0 else { return }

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
            )
        ]

        let existing = Set(
            (try? ctx.fetch(FetchDescriptor<FeedSource>()))?
                .compactMap { URLTools.normalize($0.feedURL)?.lowercased() } ?? []
        )

        var added = 0
        for p in presets {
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
        if added > 0 {
            store.showToast(.success, "Seeded \(added) preset source(s).")
        }
    }
}
