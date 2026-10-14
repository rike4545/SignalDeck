//
//  HomeView.swift
//  SignalDeck
//
//  Smart stacks feed (Home)
//  - Story stacking via StackEngine
//  - Quick filters (scope/unread/saved/search)
//  - “Why am I seeing this?” explainer
//  - Quick source actions (Add / Manage)
//
//  SwiftUI + SwiftData
//

import SwiftUI
import SwiftData

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: StacksStore
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppExperienceStore.self) private var appExperience

    // Keep query simple & fast; we’ll do final ordering in computeStacks() using effective freshness.
    @Query(sort: \Headline.fetchedAt, order: .reverse) private var allHeadlines: [Headline]
    @Query(sort: \FeedSource.name, order: .forward) private var allSources: [FeedSource]

    // Persist collapsed stacks across launches
    @AppStorage("sd_collapsed_stacks") private var collapsedStacksRaw: String = ""

    // Mirror SettingsView’s persisted preferences (source-of-truth for UI prefs)
    @AppStorage("sd_enable_national_slice") private var enableNationalSlicePref: Bool = false
    @AppStorage("sd_priority_keywords") private var priorityKeywordsPref: String = ""
    @AppStorage("sd_muted_keywords") private var mutedKeywordsPref: String = ""

    @State private var debouncedSearch: String = ""
    @State private var searchDebounceTask: Task<Void, Never>?

    @State private var showFilters: Bool = false
    @State private var showWhy: Bool = false
    @State private var whyHeadline: Headline?

    @State private var showAddSource: Bool = false
    @State private var showBriefing: Bool = false

    // Compute stacks (cached)
    @State private var stacks: [StoryStack] = []
    @State private var stacksTask: Task<Void, Never>?

    // Local mutation token so stack list updates immediately when user marks read/saved
    @State private var recomputeNonce: Int = 0

    private static let rtf: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        NavigationStack {
            List {
                headerCard
                    .listRowSeparator(.hidden)
                    .listRowInsets(.init(top: 16, leading: 14, bottom: 8, trailing: 14))

                if stacks.isEmpty {
                    emptyState
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init(top: 16, leading: 14, bottom: 16, trailing: 14))
                } else {
                    ForEach(Array(stacks.enumerated()), id: \.element.id) { index, stack in
                        Group {
                        StackCard(
                            stack: stack,
                            isExpanded: Binding(
                                get: { isExpanded(stackID: stack.id) },
                                set: { setExpanded($0, stackID: stack.id) }
                            ),
                            onOpenWhy: {
                                whyHeadline = stack.top
                                showWhy = true
                            },
                            onToggleSaveTop: {
                                stack.top.isSaved.toggle()
                                try? modelContext.save()
                                store.showToast(.success, stack.top.isSaved ? "Saved." : "Unsaved.")
                                bumpRecompute()
                            },
                            onMarkAllRead: {
                                for h in stack.items { h.isRead = true }
                                try? modelContext.save()
                                store.showToast(.success, "Marked \(stack.items.count) as read.")
                                bumpRecompute()
                            }
                        )
                        .listRowInsets(.init(top: 10, leading: 14, bottom: 10, trailing: 14))
                        .listRowSeparator(.hidden)

                        // Sponsored placement: a labeled card *between* stories (never pinned or overlapping
                        // controls), after the third stack and then every tenth.
                        if showsAds, index == 2 || (index > 2 && (index - 2) % 10 == 0) {
                            HeadlinesBannerCard()
                                .listRowInsets(.init(top: 14, leading: 14, bottom: 14, trailing: 14))
                                .listRowSeparator(.hidden)
                        }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .stacksScreenBackground(highContrast: appSettings.effectiveHighContrast)
            .navigationTitle("Stacks")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $store.searchText, placement: .navigationBarDrawer(displayMode: .automatic))

            // MARK: - Lifecycle + syncing SettingsView prefs -> store
            .onAppear {
                debouncedSearch = store.searchText
                applyPreferencesToStore()

                if !store.enableNationalSlice, store.scope == .nationalSlice {
                    store.scope = .newEngland
                }
            }
            .onChange(of: enableNationalSlicePref) { _, _ in
                applyPreferencesToStore()
                if !store.enableNationalSlice, store.scope == .nationalSlice {
                    store.scope = .newEngland
                }
            }
            .onChange(of: priorityKeywordsPref) { _, _ in applyPreferencesToStore() }
            .onChange(of: mutedKeywordsPref) { _, _ in applyPreferencesToStore() }

            // Debounce search
            .onChange(of: store.searchText) { _, newValue in
                searchDebounceTask?.cancel()
                let captured = newValue
                searchDebounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 320_000_000)
                    if Task.isCancelled { return }
                    if store.searchText == captured {
                        debouncedSearch = captured
                    }
                }
            }

            // Pull-to-refresh
            .refreshable { await refresh() }

            // Recompute stacks when key changes
            .task(id: stacksComputeKey) {
                await recomputeStacksCoalesced()
            }

            // MARK: - Toolbar
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Picker("Scope", selection: scopeBinding) {
                        ForEach(scopeOptions, id: \.self) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("Region scope")
                    .accessibilityValue(effectiveScope.title)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button { showFilters = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Filters")
                    .accessibilityHint("Opens unread, saved and keyword filters")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await refresh() } } label: {
                        if store.isRefreshing { ProgressView().controlSize(.small) }
                        else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(store.isRefreshing || allSources.allSatisfy { !$0.enabled })
                    .accessibilityLabel(store.isRefreshing ? "Refreshing" : "Refresh")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showAddSource = true
                        } label: {
                            Label("Add Source", systemImage: "plus")
                        }

                        NavigationLink {
                            SourcesView()
                        } label: {
                            Label("Manage Sources", systemImage: "tray.full")
                        }

                        Button {
                            showBriefing = true
                        } label: {
                            Label("Build a briefing", systemImage: "text.badge.plus")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More stack actions")
                }
            }

            // MARK: - Sheets
            .sheet(isPresented: $showFilters) {
                FilterSheet(
                    enableNationalSlice: $enableNationalSlicePref,
                    priorityKeywords: $priorityKeywordsPref,
                    mutedKeywords: $mutedKeywordsPref
                )
                .environmentObject(store)
            }
            .sheet(isPresented: $showWhy) {
                if let h = whyHeadline {
                    WhyThisStoryView(headline: h)
                        .environmentObject(store)
                }
            }
            .sheet(isPresented: $showAddSource) {
                AddSourceWizardView()
            }
            .sheet(isPresented: $showBriefing) {
                BriefingView()
                    .environmentObject(store)
            }
        }
    }

    /// AdMob (LocalAD134 banner) shows only for non-subscribers and respects the app-wide ad pacing.
    private var showsAds: Bool {
        !subscriptionStore.hasAdFreeAccess && appExperience.canShowAds
    }

    // MARK: - Preferences sync

    private func applyPreferencesToStore() {
        store.enableNationalSlice = enableNationalSlicePref
        store.priorityKeywordsRaw = priorityKeywordsPref
        store.mutedKeywordsRaw = mutedKeywordsPref
    }

    // MARK: - Scope picker

    private var scopeOptions: [RegionScope] {
        var opts: [RegionScope] = [.longIsland, .newEngland]
        if enableNationalSlicePref { opts.append(.nationalSlice) }
        opts.append(.all)
        return opts
    }

    private var effectiveScope: RegionScope {
        if !enableNationalSlicePref, store.scope == .nationalSlice { return .newEngland }
        return store.scope
    }

    private var scopeBinding: Binding<RegionScope> {
        Binding(
            get: { effectiveScope },
            set: { newValue in
                if newValue == .nationalSlice, !enableNationalSlicePref {
                    store.scope = .newEngland
                } else {
                    store.scope = newValue
                }
                bumpRecompute()
            }
        )
    }

    // MARK: - Collapse persistence

    private var collapsedSet: Set<String> {
        Set(collapsedStacksRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }

    private func isExpanded(stackID: String) -> Bool {
        !collapsedSet.contains(stackID)
    }

    private func setExpanded(_ expanded: Bool, stackID: String) {
        var s = collapsedSet
        if expanded { s.remove(stackID) } else { s.insert(stackID) }
        collapsedStacksRaw = s.sorted().joined(separator: "\n")
    }

    // MARK: - Derived data

    private var stacksComputeKey: String {
        let q = debouncedSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return [
            effectiveScope.rawValue,
            enableNationalSlicePref ? "N1" : "N0",
            store.unreadOnly ? "U1" : "U0",
            store.savedOnly ? "S1" : "S0",
            q,
            String(allHeadlines.count),
            String(recomputeNonce)
        ].joined(separator: "|")
    }

    private func recomputeStacksCoalesced() async {
        stacksTask?.cancel()

        // Coalesce bursts (filter toggles + search debounce + refresh)
        stacksTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 60_000_000)
            if Task.isCancelled { return }
            stacks = computeStacks()
        }

        await stacksTask?.value
    }

    private func bumpRecompute() {
        recomputeNonce &+= 1
    }

    private func computeStacks() -> [StoryStack] {
        // Working set tuning:
        // - Wider when searching (to find matches)
        // - Still capped to keep UI snappy
        let searching = !debouncedSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let workingLimit = searching ? 1400 : 900

        var rows = Array(allHeadlines.prefix(workingLimit))

        // Sort by effective freshness (publishedAt preferred, fallback to fetchedAt)
        rows.sort { ($0.publishedAt ?? $0.fetchedAt) > ($1.publishedAt ?? $1.fetchedAt) }

        // Freshness delay (Settings > Reading) applies to Stacks too.
        let delay = ContentPolicy.freshnessDelayInterval()
        if delay > 0 {
            let cutoff = Date().addingTimeInterval(-delay)
            rows = rows.filter { ($0.publishedAt ?? $0.fetchedAt) <= cutoff }
        }

        // Scope filter
        rows = rows.filter { h in
            switch effectiveScope {
            case .longIsland:
                return h.sourceRegion == .longIsland
            case .newEngland:
                return h.sourceRegion.isNewEngland
            case .nationalSlice:
                return enableNationalSlicePref && h.sourceRegion == .national
            case .all:
                if !enableNationalSlicePref { return h.sourceRegion != .national }
                return true
            }
        }

        // Fast pre-dedupe BEFORE stacking to reduce noise:
        // - Canonical URL key (strip tracking params)
        // - Fallback: title+domain
        rows = dedupe(rows)

        // Unread/saved filters
        if store.unreadOnly { rows = rows.filter { !$0.isRead } }
        if store.savedOnly { rows = rows.filter { $0.isSaved } }

        // Search filter (AND tokens)
        let q = debouncedSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            let tokens = q
                .split(whereSeparator: { $0.isWhitespace })
                .map { String($0) }
                .filter { !$0.isEmpty }

            if !tokens.isEmpty {
                rows = rows.filter { h in
                    let blob = (h.title + " " + (h.summary ?? "") + " " + h.sourceName).lowercased()
                    return tokens.allSatisfy { blob.contains($0) }
                }
            }
        }

        // Build stacks + cap
        let built = StackEngine.buildStacks(from: rows, score: { store.score($0) })
        return Array(built.prefix(40))
    }

    // MARK: - Header metrics

    private var enabledSourcesCount: Int {
        allSources.reduce(into: 0) { $0 += $1.enabled ? 1 : 0 }
    }

    private var unreadCount: Int {
        allHeadlines.reduce(into: 0) { $0 += $1.isRead ? 0 : 1 }
    }

    private var savedCount: Int {
        allHeadlines.reduce(into: 0) { $0 += $1.isSaved ? 1 : 0 }
    }

    private var lastRefreshText: String {
        if let last = store.lastRefreshAt {
            return Self.rtf.localizedString(for: last, relativeTo: Date())
        }
        return "—"
    }

    private func dedupe(_ rows: [Headline]) -> [Headline] {
        var seenURL = Set<String>()
        var seenTitleDomain = Set<String>()
        var out: [Headline] = []
        out.reserveCapacity(rows.count)

        for h in rows {
            let urlKey = canonicalURLKey(h.url)
            if !urlKey.isEmpty {
                if seenURL.contains(urlKey) { continue }
                seenURL.insert(urlKey)
            }

            // Title+domain fallback (helps when multiple URLs point to same story)
            let td = normalizeTitle(h.title) + "|" + h.domain.lowercased()
            if seenTitleDomain.contains(td) { continue }
            seenTitleDomain.insert(td)

            out.append(h)
        }

        return out
    }

    private func canonicalURLKey(_ raw: String) -> String {
        guard var comps = URLComponents(string: raw) else {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        comps.fragment = nil

        if let items = comps.queryItems, !items.isEmpty {
            let filtered = items.filter { item in
                let k = item.name.lowercased()
                if k.hasPrefix("utm_") { return false }
                if k == "fbclid" { return false }
                if k == "gclid" { return false }
                if k == "mc_cid" || k == "mc_eid" { return false }
                if k == "cmpid" || k == "cmp" { return false }
                if k == "ref" || k == "ref_src" { return false }
                return true
            }
            comps.queryItems = filtered.isEmpty ? nil : filtered
        }

        let normalized = comps.url?.absoluteString ?? raw
        return normalized.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func normalizeTitle(_ t: String) -> String {
        t.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Refresh

    private func refresh() async {
        guard !store.isRefreshing else { return }

        await store.refreshAll(context: modelContext)

        // Ensure stacks update even if refresh didn’t change count (e.g. metadata changes)
        bumpRecompute()
    }

    // MARK: - Empty state

    private var emptyState: some View {
        let enabledSources = allSources.filter { $0.enabled }
        return VStack(alignment: .leading, spacing: 12) {
            if allSources.isEmpty {
                ContentUnavailableView(
                    "No sources yet",
                    systemImage: "tray",
                    description: Text("Add a source to start building your SignalDeck feed.")
                )
            } else if enabledSources.isEmpty {
                ContentUnavailableView(
                    "All sources are disabled",
                    systemImage: "tray.slash",
                    description: Text("Enable at least one source to fetch headlines.")
                )
            } else {
                ContentUnavailableView(
                    "No headlines yet",
                    systemImage: "newspaper",
                    description: Text("Pull to refresh to fetch the latest headlines.")
                )
            }

            HStack(spacing: 10) {
                Button {
                    showAddSource = true
                } label: {
                    Label("Add Source", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)

                NavigationLink {
                    SourcesView()
                } label: {
                    Label("Manage", systemImage: "tray.full")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .stacksCard()
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(horizontalAlignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SignalDeck")
                        .font(.system(.title2, design: .serif).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Your focused news stack")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { Task { await refresh() } } label: {
                    if store.isRefreshing {
                        ProgressView().controlSize(.small)
                            .accessibilityLabel("Refreshing")
                    } else {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(BrandTheme.accent)
                .disabled(store.isRefreshing || enabledSourcesCount == 0)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], alignment: .leading, spacing: 10) {
                StatPill(label: "Sources", value: "\(enabledSourcesCount)")
                StatPill(label: "Unread", value: "\(unreadCount)")
                StatPill(label: "Saved", value: "\(savedCount)")
                StatPill(label: "Last", value: lastRefreshText)
            }

            if let summary = store.lastRefreshSummary {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let err = store.lastRefreshError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(A11yColor.warning)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(
                        label: "Unread",
                        isOn: store.unreadOnly,
                        systemImage: "circle.fill"
                    ) {
                        store.unreadOnly.toggle()
                        bumpRecompute()
                    }

                    FilterChip(
                        label: "Saved",
                        isOn: store.savedOnly,
                        systemImage: "bookmark.fill"
                    ) {
                        store.savedOnly.toggle()
                        bumpRecompute()
                    }

                    if !debouncedSearch.isEmpty {
                        FilterChip(
                            label: "Search: \(debouncedSearch)",
                            isOn: true,
                            systemImage: "xmark.circle.fill"
                        ) {
                            store.searchText = ""
                            debouncedSearch = ""
                            bumpRecompute()
                        }
                    }

                    Button {
                        store.unreadOnly = false
                        store.savedOnly = false
                        store.searchText = ""
                        debouncedSearch = ""
                        bumpRecompute()
                    } label: {
                        Label("Clear filters", systemImage: "xmark.circle")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                }
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: appSettings.effectiveHighContrast
                    ? [BrandTheme.cardSurface(for: true), BrandTheme.cardSurface(for: true)]
                    : [BrandTheme.accent.opacity(0.12), BrandTheme.accent.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: appSettings.effectiveHighContrast ? 1.5 : 0.5)
        )
    }
}

// MARK: - Stack Card

private struct StackCard: View {
    @EnvironmentObject private var store: StacksStore
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let stack: StoryStack
    @Binding var isExpanded: Bool

    let onOpenWhy: () -> Void
    let onToggleSaveTop: () -> Void
    let onMarkAllRead: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {

            Button {
                isExpanded.toggle()
            } label: {
                AdaptiveStack(horizontalAlignment: .top, spacing: 12) {
                    if let thumb = stack.top.imageURL,
                       let url = URL(string: thumb) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let img):
                                img.resizable().scaledToFill()
                            case .failure:
                                Color.secondary.opacity(0.12)
                            case .empty:
                                Color.secondary.opacity(0.08)
                            @unknown default:
                                Color.secondary.opacity(0.12)
                            }
                        }
                        .frame(width: 86, height: 86)
                        .accessibilityHidden(true)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12))
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(stack.top.sourceName) • \(stack.relativeTime)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Spacer(minLength: 4)

                            // Shapes + (when "Differentiate Without Color"/contrast is on) words, never color alone.
                            if stack.top.isSaved {
                                if appSettings.needsNonColorCues {
                                    StatusBadge(text: "Saved", systemImage: "bookmark.fill")
                                } else {
                                    Image(systemName: "bookmark.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if !stack.top.isRead {
                                if appSettings.needsNonColorCues {
                                    StatusBadge(text: "Unread", systemImage: "circle.fill", tint: BrandTheme.accent)
                                } else {
                                    Image(systemName: "circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(BrandTheme.accent)
                                }
                            }

                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }

                        Text(stack.top.title)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)

                        // Headline-level only (see ContentPolicy): no excerpt is stored or shown.

                        HStack(spacing: 8) {
                            Chip(stack.regionLabel)
                            Chip("\(stack.uniqueSources.count) sources")
                            if let r = stack.reasonTag { Chip(r) }
                            Spacer()
                        }
                        .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            // One clear VoiceOver element for the whole header, with the actions that were previously
            // reachable only by swipe or long-press.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voiceOverSummary)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Double tap to \(isExpanded ? "collapse" : "expand") this stack")
            .accessibilityAction(named: "Why am I seeing this?", onOpenWhy)
            .accessibilityAction(named: stack.top.isSaved ? "Unsave top story" : "Save top story", onToggleSaveTop)
            .accessibilityAction(named: "Mark all read", onMarkAllRead)
            .contextMenu {
                Button(action: onOpenWhy) {
                    Label("Why am I seeing this?", systemImage: "sparkles")
                }
                Divider()
                Button(action: onToggleSaveTop) {
                    Label(stack.top.isSaved ? "Unsave top" : "Save top",
                          systemImage: stack.top.isSaved ? "bookmark.slash" : "bookmark")
                }
                Button(action: onMarkAllRead) {
                    Label("Mark all read", systemImage: "checkmark.circle")
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(stack.previewItems) { h in
                        NavigationLink {
                            ReaderView(headline: h)
                        } label: {
                            MiniHeadlineRow(h: h)
                        }
                        .buttonStyle(.plain)
                    }

                    NavigationLink {
                        StackDetailView(stack: stack)
                    } label: {
                        HStack {
                            Text("View all coverage")
                                .font(.callout.weight(.semibold))
                            Spacer()
                            Text("\(stack.items.count)")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.top, 2)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("View all \(stack.items.count) stories in this stack")
                }
                .padding(.top, 6)
            }
        }
        .padding(14)
        .stacksCard()
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(action: onToggleSaveTop) {
                Label(stack.top.isSaved ? "Unsave top" : "Save top",
                      systemImage: stack.top.isSaved ? "bookmark.slash" : "bookmark")
            }
            .tint(.blue)

            Button(action: onMarkAllRead) {
                Label("Mark all read", systemImage: "checkmark.circle")
            }
            .tint(.gray)
        }
    }

    /// Spoken once, in reading order: story first, then context.
    private var voiceOverSummary: String {
        var parts: [String] = [stack.top.title]
        parts.append("\(stack.top.sourceName), \(stack.relativeTime)")
        parts.append(stack.top.isRead ? String(localized: "Read") : String(localized: "Unread"))
        if stack.top.isSaved { parts.append(String(localized: "Saved")) }
        let count = stack.uniqueSources.count
        parts.append(count == 1 ? String(localized: "1 source") : String(localized: "\(count) sources"))
        parts.append(stack.regionLabel)
        if let reason = stack.reasonTag { parts.append(reason) }
        return parts.joined(separator: ". ")
    }

    private struct Chip: View {
        let text: String
        init(_ text: String) { self.text = text }
        var body: some View {
            Text(text)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.secondary.opacity(0.12))
                .clipShape(Capsule())
                .foregroundStyle(.secondary)
        }
    }
}

private struct StatPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.callout.weight(.semibold))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

private struct FilterChip: View {
    let label: String
    let isOn: Bool
    let systemImage: String?
    let action: () -> Void

    init(label: String, isOn: Bool, systemImage: String? = nil, action: @escaping () -> Void) {
        self.label = label
        self.isOn = isOn
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .lineLimit(1)
                if isOn && systemImage != "xmark.circle.fill" {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .accessibilityHidden(true)
                }
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? Color.primary : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isOn ? BrandTheme.accent.opacity(0.18) : Color.secondary.opacity(0.08))
            )
            // Selected state is also a border + checkmark so it is visible without color.
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isOn ? BrandTheme.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityHint(isOn ? "Turns this filter off" : "Turns this filter on")
    }
}

private struct MiniHeadlineRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let h: Headline

    private static let rtf: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(h.sourceName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(Self.rtf.localizedString(for: h.publishedAt ?? h.fetchedAt, relativeTo: Date()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(h.title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
        }
        .padding(.vertical, 2)
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the publisher's page")
    }
}

// MARK: - Filters Sheet

private struct FilterSheet: View {
    @EnvironmentObject private var store: StacksStore
    @Environment(\.dismiss) private var dismiss

    @Binding var enableNationalSlice: Bool
    @Binding var priorityKeywords: String
    @Binding var mutedKeywords: String

    var body: some View {
        NavigationStack {
            Form {
                Section("Feed") {
                    Toggle("Unread only", isOn: $store.unreadOnly)
                    Toggle("Saved only", isOn: $store.savedOnly)
                }

                Section("National") {
                    Toggle("Enable National slice", isOn: $enableNationalSlice)
                }

                Section("Topics") {
                    TextField("Priority keywords (comma separated)", text: $priorityKeywords)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Muted keywords (comma separated)", text: $mutedKeywords)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Text("Tip: Use short phrases. Example: tesla, riverhead, zoning, metrorail")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityHint("Closes this sheet")
                }
            }
            .onChange(of: enableNationalSlice) { _, newValue in
                store.enableNationalSlice = newValue
                if !newValue, store.scope == .nationalSlice {
                    store.scope = .newEngland
                }
            }
            .onChange(of: priorityKeywords) { _, newValue in store.priorityKeywordsRaw = newValue }
            .onChange(of: mutedKeywords) { _, newValue in store.mutedKeywordsRaw = newValue }
        }
    }
}

// MARK: - Why This Story

struct WhyThisStoryView: View {
    @EnvironmentObject private var store: StacksStore
    @Environment(\.dismiss) private var dismiss

    @AppStorage("sd_priority_keywords") private var priorityKeywordsPref: String = ""
    @AppStorage("sd_muted_keywords") private var mutedKeywordsPref: String = ""

    let headline: Headline

    var body: some View {
        NavigationStack {
            List {
                Section("Story") {
                    Text(headline.title)
                        .font(.headline)
                        .lineLimit(nil)
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 8) {
                        Label(headline.sourceName, systemImage: "newspaper")
                        Spacer()
                        Text(headline.sourceRegion.displayName)
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)

                    if let d = URL(string: headline.url)?.host {
                        Text(d)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Why it ranked") {
                    let score = store.score(headline)
                    LabeledContent("Score", value: String(format: "%.0f", score))

                    let date = headline.publishedAt ?? headline.fetchedAt
                    LabeledContent("Time", value: date.formatted(date: .abbreviated, time: .shortened))

                    if !headline.isRead {
                        Label("Boosted because it’s unread", systemImage: "circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    if headline.isSaved {
                        Label("Boosted because it’s saved", systemImage: "bookmark.fill")
                            .foregroundStyle(.secondary)
                    }

                    let p = parsedKeywords(priorityKeywordsPref)
                    let m = parsedKeywords(mutedKeywordsPref)
                    let blob = (headline.title + " " + (headline.summary ?? "")).lowercased()

                    let hitsP = p.filter { blob.contains($0) }
                    let hitsM = m.filter { blob.contains($0) }

                    if !hitsP.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Matched priority keywords:")
                                .font(.callout.weight(.semibold))
                            Text(hitsP.joined(separator: ", "))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }

                    if !hitsM.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Matched muted keywords:")
                                .font(.callout.weight(.semibold))
                            Text(hitsM.joined(separator: ", "))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }

                    if hitsP.isEmpty && hitsM.isEmpty && headline.isRead && !headline.isSaved {
                        Text("This is mostly ranking by freshness + your current scope.")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Actions") {
                    if let url = URL(string: headline.url) {
                        ShareLink(item: url) {
                            Label("Share link", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            #if canImport(UIKit)
                            UIPasteboard.general.string = headline.url
                            #endif
                        } label: {
                            Label("Copy link", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
            .navigationTitle("Why this story?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityHint("Closes this sheet")
                }
            }
        }
    }

    private func parsedKeywords(_ raw: String) -> [String] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }
}
