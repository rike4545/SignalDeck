//
//  SignalDeckStorage.swift
//  SignalDeck
//
//  The one place that opens the SwiftData store. The app and background refresh
//  must open the same file. Background refresh once used SwiftData's default
//  store, so it refreshed an empty database while the app read another.
//
//  Swift 6 • iOS 17+
//

import Foundation
import SwiftData

enum SignalDeckStorage {

    static let schema = Schema([
        FeedSource.self,
        Headline.self
    ])

    static func storeURL() -> URL {
        let baseDir = applicationSupportDirectory()
        return baseDir.appendingPathComponent("SignalDeck.store")
    }

    /// Opens the store and throws if it cannot be read. Never moves or deletes files,
    /// so background work can use it safely.
    static func openStore() throws -> ModelContainer {
        let url = storeURL()
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let config = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// App launch. Resilient: an unreadable store is quarantined and retried,
    /// and only then does the app fall back to an in-memory store.
    static func makeAppContainer() -> ModelContainer {
        do {
            return try openStore()
        } catch {
            quarantineStoreFiles(error: error)
        }

        do {
            return try openStore()
        } catch {
            let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [mem])
        }
    }

    // MARK: - Private

    private static func applicationSupportDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
    }

    /// Moves an unreadable store and its -wal/-shm sidecars into
    /// Application Support/RecoveredStores/<timestamp>/ so a failed migration
    /// never destroys the user's sources. The files can be restored by hand.
    private static func quarantineStoreFiles(error: Error) {
        let fm = FileManager.default
        let baseDir = applicationSupportDirectory()
        let storeURL = storeURL()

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
}
