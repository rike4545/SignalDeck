//
//  StacksStore.swift
//  SignalDeck
//
//  Toast UI types + StacksStore (refresh pipeline + scoring + source health).
//
//  Swift 6 • iOS 17+
//

import Foundation
import Combine
import SwiftData
import SwiftUI

// MARK: - Toast

enum ToastKind: String, Codable, Hashable, Sendable {
    case info
    case success
    case warning
    case error
}

struct ToastMessage: Identifiable, Hashable, Sendable {
    let id = UUID()
    let kind: ToastKind
    let text: String
}

// MARK: - Store

@MainActor
final class StacksStore: ObservableObject {

    @Published var searchText: String = ""
    @Published var scope: RegionScope = .all
    @Published var enableNationalSlice: Bool = false
    @Published var unreadOnly: Bool = false
    @Published var savedOnly: Bool = false

    @Published var priorityKeywordsRaw: String = ""
    @Published var mutedKeywordsRaw: String = ""

    @Published var toast: ToastMessage?
    @Published var isRefreshing: Bool = false
    @Published var lastRefreshAt: Date? = nil
    @Published var lastRefreshSummary: String? = nil
    @Published var lastRefreshError: String? = nil

    struct SourceHealthState: Codable, Hashable, Sendable {
        var lastAttemptAt: Date?
        var lastSuccessAt: Date?
        var lastStatusCode: Int?
        var lastError: String?
        var consecutiveFailures: Int
        var nextEligibleAt: Date?
        var lastUsedFallback: Bool

        init() {
            self.lastAttemptAt = nil
            self.lastSuccessAt = nil
            self.lastStatusCode = nil
            self.lastError = nil
            self.consecutiveFailures = 0
            self.nextEligibleAt = nil
            self.lastUsedFallback = false
        }
    }

    private let healthKey = "sd_source_health_v1"
    private var cancellables: Set<AnyCancellable> = []

    init() {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: "sd_home_scope"), let sc = RegionScope(rawValue: raw) {
            self.scope = sc
        }
        // On by default so sources added with the National region show up without a settings trip.
        self.enableNationalSlice = d.object(forKey: "sd_enable_national_slice") as? Bool ?? true
        self.unreadOnly = d.bool(forKey: "sd_unread_only")
        self.savedOnly = d.bool(forKey: "sd_saved_only")
        self.priorityKeywordsRaw = d.string(forKey: "sd_priority_keywords") ?? ""
        self.mutedKeywordsRaw = d.string(forKey: "sd_muted_keywords") ?? ""

        $scope.dropFirst().sink { d.set($0.rawValue, forKey: "sd_home_scope") }.store(in: &cancellables)
        $enableNationalSlice.dropFirst().sink { d.set($0, forKey: "sd_enable_national_slice") }.store(in: &cancellables)
        $unreadOnly.dropFirst().sink { d.set($0, forKey: "sd_unread_only") }.store(in: &cancellables)
        $savedOnly.dropFirst().sink { d.set($0, forKey: "sd_saved_only") }.store(in: &cancellables)
        $priorityKeywordsRaw.dropFirst().sink { d.set($0, forKey: "sd_priority_keywords") }.store(in: &cancellables)
        $mutedKeywordsRaw.dropFirst().sink { d.set($0, forKey: "sd_muted_keywords") }.store(in: &cancellables)
    }

    func showToast(_ kind: ToastKind, _ text: String) {
        let message = ToastMessage(kind: kind, text: text)
        toast = message

        // Tell VoiceOver users; the banner is visual-only otherwise.
        A11y.announce(text)

        // Keep it up long enough to read (longer with VoiceOver), and only clear *this* toast.
        let dwell = A11y.dwellTime(for: text)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(dwell * 1_000_000_000))
            if self.toast?.id == message.id { self.toast = nil }
        }
    }

    func health(for sourceID: UUID) -> SourceHealthState {
        let all = loadHealth()
        return all[sourceID.uuidString] ?? SourceHealthState()
    }

    func setHealth(_ state: SourceHealthState, for sourceID: UUID) {
        var all = loadHealth()
        all[sourceID.uuidString] = state
        saveHealth(all)
    }

    /// Decoded once and kept in memory. `health(for:)` is called for every source row on every render,
    /// and it used to JSON-decode the whole table from UserDefaults each time.
    private var healthCache: [String: SourceHealthState]?

    private func loadHealth() -> [String: SourceHealthState] {
        if let healthCache { return healthCache }
        let loaded: [String: SourceHealthState]
        if let data = UserDefaults.standard.data(forKey: healthKey) {
            loaded = (try? JSONDecoder().decode([String: SourceHealthState].self, from: data)) ?? [:]
        } else {
            loaded = [:]
        }
        healthCache = loaded
        return loaded
    }

    private func saveHealth(_ dict: [String: SourceHealthState]) {
        healthCache = dict
        guard let data = try? JSONEncoder().encode(dict) else { return }
        UserDefaults.standard.set(data, forKey: healthKey)
    }

    // Keyword lists are parsed once per change instead of once per `score()` call
    // (sorting hundreds of headlines called score() thousands of times).
    private var priorityCache: (raw: String, words: [String]) = ("", [])
    private var mutedCache: (raw: String, words: [String]) = ("", [])

    private static func parseKeywords(_ raw: String) -> [String] {
        raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }

    func priorityKeywords() -> [String] {
        if priorityCache.raw != priorityKeywordsRaw {
            priorityCache = (priorityKeywordsRaw, Self.parseKeywords(priorityKeywordsRaw))
        }
        return priorityCache.words
    }

    func mutedKeywords() -> [String] {
        if mutedCache.raw != mutedKeywordsRaw {
            mutedCache = (mutedKeywordsRaw, Self.parseKeywords(mutedKeywordsRaw))
        }
        return mutedCache.words
    }

    func score(_ h: Headline) -> Double {
        let date = h.publishedAt ?? h.fetchedAt
        let age = Date().timeIntervalSince(date)
        let hours = max(0, age / 3600.0)
        var s = 100.0 - min(96.0, hours)

        let titleLower = h.title.lowercased()
        for kw in priorityKeywords() { if titleLower.contains(kw) { s += 25.0 } }
        for kw in mutedKeywords() { if titleLower.contains(kw) { s -= 40.0 } }

        if h.isSaved { s += 12.0 }
        if !h.isRead { s += 4.0 }

        if h.sourceRegion == .longIsland { s += 10.0 }
        if h.sourceRegion.isNewEngland { s += 6.0 }

        return s
    }

    func refreshAll(context: ModelContext) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        lastRefreshError = nil

        let defaults = UserDefaults.standard
        let concurrency = clamp(defaults.integer(forKey: "sd_refresh_concurrency"), 1, 10, fallback: 6)
        let retentionDays = clamp(defaults.integer(forKey: "sd_retention_days"), 3, 365, fallback: 30)
        let maxTotal = clamp(defaults.integer(forKey: "sd_max_total_headlines"), 500, 50_000, fallback: 8000)
        let dedupeDays = clamp(defaults.integer(forKey: "sd_dedupe_days"), 1, 30, fallback: 7)

        let allSources = (try? context.fetch(FetchDescriptor<FeedSource>())) ?? []
        var sources = allSources.filter { $0.enabled }

        if sources.isEmpty {
            lastRefreshError = "No enabled sources."
            showToast(.warning, "No enabled sources.")
            return
        }

        let now = Date()
        var skipped = 0
        sources = sources.filter { src in
            let h = health(for: src.id)
            if let next = h.nextEligibleAt, next > now {
                skipped += 1
                return false
            }
            return true
        }

        var existing = Set<String>()
        do {
            let cutoff = Calendar.current.date(byAdding: .day, value: -dedupeDays, to: now) ?? now.addingTimeInterval(-Double(dedupeDays) * 86400)
            let pred = #Predicate<Headline> { $0.fetchedAt >= cutoff }
            var d = FetchDescriptor<Headline>(predicate: pred, sortBy: [SortDescriptor(\.fetchedAt, order: .reverse)])
            d.fetchLimit = min(12_000, maxTotal)
            let recent = try context.fetch(d)
            existing = Set(recent.compactMap { URLTools.canonicalKey($0.url) ?? URLTools.normalize($0.url) ?? $0.url })
        } catch {
            do {
                var d = FetchDescriptor<Headline>(sortBy: [SortDescriptor(\.fetchedAt, order: .reverse)])
                d.fetchLimit = 6000
                let recent = try context.fetch(d)
                existing = Set(recent.compactMap { URLTools.canonicalKey($0.url) ?? URLTools.normalize($0.url) ?? $0.url })
            } catch { /* ignore */ }
        }

        var inserted = 0
        var fetchedSources = 0
        var failedSources = 0

        let batches = sources.chunked(into: concurrency)

        for batch in batches {
            await withTaskGroup(of: SourceFetchResult.self) { group in
                for src in batch {
                    group.addTask { await FeedIngestor.fetch(source: src) }
                }

                for await result in group {
                    let srcID = result.healthUpdate.sourceID
                    if let src = allSources.first(where: { $0.id == srcID }) {
                        src.lastFetchedAt = result.healthUpdate.fetchedAt
                        if let e = result.healthUpdate.etag { src.etag = e }
                        if let lm = result.healthUpdate.lastModified { src.lastModified = lm }
                    }

                    applyHealthUpdate(result.healthUpdate)

                    if result.healthUpdate.success { fetchedSources += 1 }
                    else { failedSources += 1 }

                    for item in result.items {
                        let key = URLTools.canonicalKey(item.url) ?? (URLTools.normalize(item.url) ?? item.url)
                        if existing.contains(key) { continue }
                        existing.insert(key)

                        let h = Headline(
                            title: item.title,
                            url: item.url,
                            domain: item.domain,
                            summary: ContentPolicy.storesExcerpts ? item.summary : nil,
                            imageURL: ContentPolicy.storesImages ? item.imageURL : nil,
                            note: nil,
                            sourceID: item.sourceID,
                            sourceName: item.sourceName,
                            sourceRegion: item.sourceDefaultRegion,
                            publishedAt: item.publishedAt,
                            fetchedAt: result.healthUpdate.fetchedAt,
                            isRead: false,
                            isSaved: false
                        )
                        context.insert(h)
                        inserted += 1
                    }
                }
            }
        }

        prune(context: context, retentionDays: retentionDays, maxTotal: maxTotal)

        do {
            try context.save()
            lastRefreshAt = Date()
            let summary = "Updated \(inserted) • sources ok \(fetchedSources) • failed \(failedSources)\(skipped > 0 ? " • skipped \(skipped)" : "")"
            lastRefreshSummary = summary
            lastRefreshError = failedSources > 0 ? "Some sources failed to refresh." : nil
            showToast(.success, summary)
        } catch {
            lastRefreshError = "Save failed: \(error.localizedDescription)"
            showToast(.error, "Save failed: \(error.localizedDescription)")
        }
    }

    func refreshSource(context: ModelContext, sourceID: UUID) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        lastRefreshError = nil

        guard let source = fetchSource(context: context, sourceID: sourceID) else {
            lastRefreshError = "Source not found."
            showToast(.warning, "Source not found.")
            return
        }

        let existing = fetchExistingHeadlineKeys(context: context)
        let result = await FeedIngestor.fetch(source: source)

        source.lastFetchedAt = result.healthUpdate.fetchedAt
        if let e = result.healthUpdate.etag { source.etag = e }
        if let lm = result.healthUpdate.lastModified { source.lastModified = lm }

        applyHealthUpdate(result.healthUpdate)

        var seen = existing
        var inserted = 0
        for item in result.items {
            let key = URLTools.canonicalKey(item.url) ?? (URLTools.normalize(item.url) ?? item.url)
            if seen.contains(key) { continue }
            seen.insert(key)

            let h = Headline(
                title: item.title,
                url: item.url,
                domain: item.domain,
                summary: ContentPolicy.storesExcerpts ? item.summary : nil,
                imageURL: ContentPolicy.storesImages ? item.imageURL : nil,
                note: nil,
                sourceID: item.sourceID,
                sourceName: item.sourceName,
                sourceRegion: item.sourceDefaultRegion,
                publishedAt: item.publishedAt,
                fetchedAt: result.healthUpdate.fetchedAt,
                isRead: false,
                isSaved: false
            )
            context.insert(h)
            inserted += 1
        }

        do {
            try context.save()
            lastRefreshAt = Date()
            if result.healthUpdate.success {
                let summary = "\(source.name): \(inserted) new headline(s)"
                lastRefreshSummary = summary
                showToast(.success, summary)
            } else {
                let message = result.healthUpdate.errorMessage ?? "Refresh failed."
                lastRefreshError = message
                showToast(.error, message)
            }
        } catch {
            lastRefreshError = "Save failed: \(error.localizedDescription)"
            showToast(.error, "Save failed: \(error.localizedDescription)")
        }
    }

    private func applyHealthUpdate(_ update: SourceHealthUpdate) {
        var state = health(for: update.sourceID)
        state.lastAttemptAt = update.fetchedAt
        state.lastStatusCode = update.statusCode
        state.lastUsedFallback = update.usedHTMLFallback

        if update.success {
            state.lastSuccessAt = update.fetchedAt
            state.lastError = nil
            state.consecutiveFailures = 0
            state.nextEligibleAt = nil
        } else {
            state.lastError = normalizedErrorMessage(update)
            state.consecutiveFailures = min(8, state.consecutiveFailures + 1)
            state.nextEligibleAt = nextEligibleDate(
                after: update.fetchedAt,
                statusCode: update.statusCode,
                failures: state.consecutiveFailures
            )
        }

        setHealth(state, for: update.sourceID)
    }

    private func normalizedErrorMessage(_ update: SourceHealthUpdate) -> String? {
        if let code = update.statusCode {
            switch code {
            case 403:
                return "403 Forbidden. Source blocked this request (auth/paywall/bot protection)."
            case 404:
                return "404 Not Found. Feed URL is invalid or removed."
            case 410:
                return "410 Gone. Feed was removed by the publisher."
            default:
                break
            }
        }
        return update.errorMessage
    }

    private func nextEligibleDate(after date: Date, statusCode: Int?, failures: Int) -> Date? {
        let minutes: Int

        switch statusCode {
        case 404, 410:
            // Missing/gone feeds usually don't recover quickly.
            minutes = 24 * 60
        case 403:
            // Slow retries reduce repeated blocking.
            minutes = min(12 * 60, 60 * max(1, failures))
        default:
            minutes = min(12 * 60, 10 * Int(pow(2.0, Double(max(0, failures - 1)))))
        }

        return Calendar.current.date(byAdding: .minute, value: minutes, to: date)
    }

    private func fetchSource(context: ModelContext, sourceID: UUID) -> FeedSource? {
        do {
            let pred = #Predicate<FeedSource> { $0.id == sourceID }
            var descriptor = FetchDescriptor<FeedSource>(predicate: pred)
            descriptor.fetchLimit = 1
            return try context.fetch(descriptor).first
        } catch {
            return nil
        }
    }

    private func fetchExistingHeadlineKeys(context: ModelContext) -> Set<String> {
        do {
            var descriptor = FetchDescriptor<Headline>(sortBy: [SortDescriptor(\.fetchedAt, order: .reverse)])
            descriptor.fetchLimit = 12_000
            let recent = try context.fetch(descriptor)
            return Set(recent.compactMap { URLTools.canonicalKey($0.url) ?? URLTools.normalize($0.url) ?? $0.url })
        } catch {
            return []
        }
    }

    private func prune(context: ModelContext, retentionDays: Int, maxTotal: Int) {
        let now = Date()
        let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: now) ?? now.addingTimeInterval(-Double(retentionDays) * 86400)

        do {
            let pred = #Predicate<Headline> { $0.fetchedAt < cutoff && !$0.isSaved }
            let old = try context.fetch(FetchDescriptor<Headline>(predicate: pred))
            for h in old { context.delete(h) }
        } catch { }

        do {
            let total = (try? context.fetchCount(FetchDescriptor<Headline>())) ?? 0
            let over = total - maxTotal
            guard over > 0 else { return }

            var d = FetchDescriptor<Headline>(sortBy: [SortDescriptor(\.fetchedAt, order: .forward)])
            d.fetchLimit = min(over, maxTotal)
            let oldest = try context.fetch(d).filter { !$0.isSaved }
            for h in oldest.prefix(over) { context.delete(h) }
        } catch { }
    }

    func testSourceCandidate(
        name: String,
        homepageURL: String,
        feedURL: String,
        type: SourceType,
        region: Region
    ) async -> SourceFetchResult {
        let tmp = FeedSource(
            name: name.isEmpty ? "Test Source" : name,
            homepageURL: homepageURL.isEmpty ? (URLTools.normalize(feedURL) ?? feedURL) : homepageURL,
            feedURL: feedURL,
            type: type,
            enabled: true,
            defaultRegion: region
        )
        return await FeedIngestor.fetch(source: tmp)
    }

    private func clamp(_ value: Int, _ minV: Int, _ maxV: Int, fallback: Int) -> Int {
        if value == 0 { return fallback }
        return min(maxV, max(minV, value))
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        var out: [[Element]] = []
        out.reserveCapacity((count / size) + 1)
        var i = 0
        while i < count {
            let j = Swift.min(i + size, count)
            out.append(Array(self[i..<j]))
            i = j
        }
        return out
    }
}
