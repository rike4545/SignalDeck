//
//  StacksPersistence.swift
//  SignalDeck
//
//  One SwiftData container shared by the UI and background refresh, so a background
//  refresh writes into the same store the Stacks tab reads.
//

import Foundation
import SwiftData

enum StacksPersistence {
    static let storeName = "SignalDeck.store"

    static let schema = Schema([
        FeedSource.self,
        Headline.self
    ])

    /// Created once per process.
    static let shared: ModelContainer = makeContainer()

    private static func makeContainer() -> ModelContainer {
        let fm = FileManager.default
        let baseDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let storeURL = baseDir.appendingPathComponent(storeName)

        try? fm.createDirectory(at: baseDir, withIntermediateDirectories: true)

        do {
            let config = ModelConfiguration(schema: schema, url: storeURL)
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Reset-on-failure: delete the store and its SQLite sidecars, retry, then fall back to memory.
            for suffix in ["", "-wal", "-shm"] {
                try? fm.removeItem(at: baseDir.appendingPathComponent(storeName + suffix))
            }

            do {
                let config = ModelConfiguration(schema: schema, url: storeURL)
                return try ModelContainer(for: schema, configurations: [config])
            } catch {
                let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return try! ModelContainer(for: schema, configurations: [mem])
            }
        }
    }
}

extension StacksPersistence {
    /// Older SignalDeck versions stored feed excerpts and image URLs. ContentPolicy no longer allows that,
    /// so clear them from any existing store. Runs once (ingest never stores them again).
    @MainActor
    static func purgeStoredExcerpts(in context: ModelContext) {
        let doneKey = "sd_excerpts_purged_v1"
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }

        let descriptor = FetchDescriptor<Headline>(
            predicate: #Predicate<Headline> { $0.summary != nil || $0.imageURL != nil }
        )
        guard let stale = try? context.fetch(descriptor) else { return }   // try again next launch

        for headline in stale {
            headline.summary = nil
            headline.imageURL = nil
        }
        if !stale.isEmpty { try? context.save() }
        UserDefaults.standard.set(true, forKey: doneKey)
    }
}

enum StacksRefresh {
    /// Refreshes every enabled source into the shared store. Used by the background task.
    @MainActor
    static func run() async -> Bool {
        let context = ModelContext(StacksPersistence.shared)
        let store = StacksStore()
        await store.refreshAll(context: context)
        return store.lastRefreshAt != nil
    }
}
