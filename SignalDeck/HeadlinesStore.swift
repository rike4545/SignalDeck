//
//  HeadlinesStore.swift
//  SignalDeck
//
//  Deprecated shim (old v1 store referenced NewsSource/Article/etc).
//  Keep it only to satisfy older call sites while you migrate.
//
//  Swift 6 • iOS 17+
//

import Foundation
import Combine
import SwiftData

@MainActor
@available(*, deprecated, message: "Use SignalDeckStore (environment object) instead of HeadlinesStore.")
final class HeadlinesStore: ObservableObject {
    @Published var searchText: String = ""
    @Published var isRefreshing: Bool = false
    @Published var lastError: String? = nil

    @Published var articles: [Headline] = [] // compatibility only

    init() {}

    func refreshAll(context: ModelContext) async {
        // Intentionally no-op. If this is still being called, you’re wired to the wrong store.
        assertionFailure("HeadlinesStore.refreshAll was called. Migrate callers to SignalDeckStore.refreshAll(context:).")
    }
}
