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
    @EnvironmentObject private var store: SignalDeckStore

    // Keep query simple & fast; we’ll do final ordering in computeStacks() using effective freshness.
    @Query(sort: \Headline.fetchedAt, order: .reverse) private var allHeadlines: [Headline]
    @Query(sort: \FeedSource.name, order: .forward) private var allSources: [FeedSource]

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
    @State private var showSources: Bool = false

    /// False until the first sort finishes, so opening the app never flashes "No headlines yet".
    @State private var hasLoadedStacks: Bool = false

    @State private var openedHeadline: Headline?
    @State private var openedStack: StoryStack?

    // Compute stacks (cached)
    @State private var stacks: [StoryStack] = []
    @State private var stacksTask: Task<Void, Never>?

    // Local mutation token so stack list updates immediately when user marks read/saved
    @State private var recomputeNonce: Int = 0

    var body: some View {
            List {
                filterBar
                    .listRowSeparator(.hidden)
                    .listRowInsets(.init(top: 4, leading: 0, bottom: 8, trailing: 0))

                if !hasLoadedStacks {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init(top: 48, leading: 16, bottom: 16, trailing: 16))
                } else if stacks.isEmpty {
                    emptyState
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init(top: 24, leading: 16, bottom: 16, trailing: 16))
                } else {
                    ForEach(daySections) { section in
                        // A plain row, not a section header: pinned headers sit
                        // on top of story pictures and become unreadable.
                        Text(section.title)
                            .font(.title3.weight(.bold))
                            .accessibilityAddTraits(.isHeader)
                            .listRowSeparator(.hidden)
                            .listRowInsets(.init(top: 12, leading: 16, bottom: 0, trailing: 16))

                        ForEach(section.stacks) { stack in
                            storyRow(stack)

                            if stack.id == nativeAdAnchorID, NativeAdStore.shared.isReady("home") {
                                NativeAdCard(slot: "home")
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(.init(top: 14, leading: 16, bottom: 14, trailing: 16))
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HomeBannerAdView()
            }
            .claimsNativeAd("home", when: stacks.count > 4)
            .navigationTitle("SignalDeck")
            .searchable(text: $store.searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search stories")
            .navigationDestination(item: $openedHeadline) { ReaderView(headline: $0) }
            .navigationDestination(item: $openedStack) { StackDetailView(stack: $0) }
            .navigationDestination(isPresented: $showSources) { SourcesView() }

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
                    Picker("", selection: scopeBinding) {
                        ForEach(scopeOptions, id: \.self) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("Scope")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button { showFilters = true } label: {
                        Image(systemName: filtersActive
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease")
                    }
                    .accessibilityLabel("Filters")
                    .accessibilityValue(filtersActive ? "On" : "Off")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Refresh", systemImage: "arrow.clockwise") {
                            Task { await refresh() }
                        }
                        .disabled(store.isRefreshing || enabledSourcesCount == 0)

                        Divider()

                        Button("Add Source", systemImage: "plus") { showAddSource = true }
                        Button("Manage Sources", systemImage: "dot.radiowaves.left.and.right") {
                            showSources = true
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("More")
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
    }

    // MARK: - Story rows

    private struct DaySection: Identifiable {
        let title: String
        var stacks: [StoryStack]
        var id: String { title }
    }

    /// Stacks arrive newest first, so each day's stories are already together.
    private var daySections: [DaySection] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        var sections: [DaySection] = []
        for stack in stacks {
            let title: String
            if stack.newest >= startOfToday {
                title = "Today"
            } else if calendar.isDateInYesterday(stack.newest) {
                title = "Yesterday"
            } else {
                title = "Earlier"
            }
            if sections.last?.title == title {
                sections[sections.count - 1].stacks.append(stack)
            } else {
                sections.append(DaySection(title: title, stacks: [stack]))
            }
        }
        return sections
    }

    /// The story the native ad follows: the fourth, or none in a shorter list.
    private var nativeAdAnchorID: StoryStack.ID? {
        let ordered = daySections.flatMap(\.stacks)
        return ordered.count > 4 ? ordered[3].id : nil
    }

    private func storyRow(_ stack: StoryStack) -> some View {
        StoryRow(
            stack: stack,
            isLead: stack.id == stacks.first?.id,
            onOpen: { openedHeadline = stack.top },
            onOpenCoverage: { openedStack = stack },
            onOpenWhy: {
                whyHeadline = stack.top
                showWhy = true
            },
            onToggleSave: {
                stack.top.isSaved.toggle()
                try? modelContext.save()
                store.showToast(.success, stack.top.isSaved ? "Saved" : "Removed from Saved")
                bumpRecompute()
            },
            onToggleRead: {
                let markRead = !stack.top.isRead
                for item in stack.items { item.isRead = markRead }
                try? modelContext.save()
                bumpRecompute()
            }
        )
        .listRowInsets(.init(top: 14, leading: 16, bottom: 14, trailing: 16))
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

    // MARK: - Derived data

    private var filtersActive: Bool {
        store.unreadOnly || store.savedOnly || store.hideMuted
            || store.timeWindow != .anyTime
            || !store.hiddenSourceIDs.isEmpty
            || !debouncedSearch.isEmpty
    }

    private var stacksComputeKey: String {
        let q = debouncedSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return [
            effectiveScope.rawValue,
            enableNationalSlicePref ? "N1" : "N0",
            store.unreadOnly ? "U1" : "U0",
            store.savedOnly ? "S1" : "S0",
            store.timeWindow.rawValue,
            store.hideMuted ? "M1" : "M0",
            store.hiddenSourceIDs.map(\.uuidString).sorted().joined(separator: ","),
            store.priorityKeywordsRaw,
            store.mutedKeywordsRaw,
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
            hasLoadedStacks = true
        }

        await stacksTask?.value
    }

    private func bumpRecompute() {
        recomputeNonce &+= 1
    }

    private func isInScope(_ h: Headline) -> Bool {
        switch effectiveScope {
        case .longIsland:
            return h.sourceRegion == .longIsland
        case .newEngland:
            return h.sourceRegion.isNewEngland
        case .nationalSlice:
            return enableNationalSlicePref && h.sourceRegion == .national
        case .all:
            return enableNationalSlicePref || h.sourceRegion != .national
        }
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

        // Scope filter
        rows = rows.filter(isInScope)

        // Time window (publish time, falling back to fetch time)
        if let cutoff = store.timeWindow.cutoff(relativeTo: Date()) {
            rows = rows.filter { $0.sortTimestamp >= cutoff }
        }

        // Sources the reader has hidden
        if !store.hiddenSourceIDs.isEmpty {
            rows = rows.filter { !store.hiddenSourceIDs.contains($0.sourceID) }
        }

        // Muted keywords remove the story when "Hide muted stories" is on
        if store.hideMuted {
            let muted = store.mutedKeywords()
            if !muted.isEmpty {
                rows = rows.filter { store.mutedMatches($0, muted: muted).isEmpty }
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
        allHeadlines.reduce(into: 0) { $0 += !$1.isRead && isInScope($1) ? 1 : 0 }
    }

    private var savedCount: Int {
        allHeadlines.reduce(into: 0) { $0 += $1.isSaved && isInScope($1) ? 1 : 0 }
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
        return VStack(spacing: 16) {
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
            } else if filtersActive {
                ContentUnavailableView(
                    "Nothing matches your filters",
                    systemImage: "line.3.horizontal.decrease.circle",
                    description: Text("Clear your filters to see more stories.")
                )
            } else {
                ContentUnavailableView(
                    "No headlines yet",
                    systemImage: "newspaper",
                    description: Text("Get the latest stories from your sources.")
                )
            }

            if allSources.isEmpty {
                Button("Add Source") { showAddSource = true }
                    .buttonStyle(.borderedProminent)
            } else if enabledSources.isEmpty {
                Button("Manage Sources") { showSources = true }
                    .buttonStyle(.borderedProminent)
            } else if filtersActive {
                Button("Clear Filters") { clearFilters() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button {
                    Task { await refresh() }
                } label: {
                    if store.isRefreshing { ProgressView() } else { Text("Get Stories") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isRefreshing)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Filter bar

    private func clearFilters() {
        store.unreadOnly = false
        store.savedOnly = false
        store.hideMuted = false
        store.timeWindow = .anyTime
        store.hiddenSourceIDs.removeAll()
        store.searchText = ""
        debouncedSearch = ""
        bumpRecompute()
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(label: "Unread", count: unreadCount, isOn: store.unreadOnly) {
                        store.unreadOnly.toggle()
                        bumpRecompute()
                    }

                    FilterChip(label: "Saved", count: savedCount, isOn: store.savedOnly) {
                        store.savedOnly.toggle()
                        bumpRecompute()
                    }

                    if store.timeWindow != .anyTime {
                        FilterChip(label: store.timeWindow.title, isOn: true, removes: true) {
                            store.timeWindow = .anyTime
                            bumpRecompute()
                        }
                    }

                    if store.hideMuted {
                        FilterChip(label: "Muted hidden", isOn: true, removes: true) {
                            store.hideMuted = false
                            bumpRecompute()
                        }
                    }

                    if !store.hiddenSourceIDs.isEmpty {
                        let hidden = store.hiddenSourceIDs.count
                        FilterChip(
                            label: hidden == 1 ? "1 source hidden" : "\(hidden) sources hidden",
                            isOn: true,
                            removes: true
                        ) {
                            store.hiddenSourceIDs.removeAll()
                            bumpRecompute()
                        }
                    }

                    if filtersActive {
                        Button("Clear", action: clearFilters)
                            .font(.subheadline.weight(.medium))
                            .buttonStyle(.borderless)
                            .padding(.horizontal, 6)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 16)
            }

            refreshStatus
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var refreshStatus: some View {
        if store.isRefreshing {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Updating…")
            }
        } else if let error = store.lastRefreshError {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityHidden(true)
                Text(error)
            }
        } else if let last = store.lastRefreshAt {
            Text("Updated \(last.formatted(date: .omitted, time: .shortened))")
        }
    }
}

// MARK: - Story row

private struct StoryRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let stack: StoryStack
    /// The newest story gets a full-width picture and a larger headline.
    let isLead: Bool

    let onOpen: () -> Void
    let onOpenCoverage: () -> Void
    let onOpenWhy: () -> Void
    let onToggleSave: () -> Void
    let onToggleRead: () -> Void

    private var story: Headline { stack.top }
    private var imageURL: URL? { story.imageURL.flatMap(URL.init(string:)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                Group {
                    if isLead { leadLayout } else { compactLayout }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(ArticleAccessibility.label(
                title: story.title,
                source: story.sourceName,
                date: story.publishedAt ?? story.fetchedAt,
                summary: story.summary
            ))
            .accessibilityValue(ArticleAccessibility.state(isRead: story.isRead, isSaved: story.isSaved))
            .accessibilityHint("Opens the story.")
            .accessibilityAction { onOpen() }
            .accessibilityAction(named: "Why am I seeing this?") { onOpenWhy() }
            .accessibilityAction(named: story.isSaved ? "Unsave" : "Save") { onToggleSave() }

            if stack.items.count > 1 {
                Button(action: onOpenCoverage) {
                    Label("See all \(stack.items.count) reports", systemImage: "square.stack")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        }
        // Keeps lines readable on iPad and other wide screens.
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .contextMenu {
            Button(story.isSaved ? "Unsave" : "Save",
                   systemImage: story.isSaved ? "bookmark.slash" : "bookmark",
                   action: onToggleSave)
            Button(story.isRead ? "Mark as Unread" : "Mark as Read",
                   systemImage: story.isRead ? "circle.fill" : "checkmark.circle",
                   action: onToggleRead)
            if let url = URL(string: story.url) {
                ShareLink(item: url)
            }
            Divider()
            Button("View Coverage", systemImage: "square.stack", action: onOpenCoverage)
            Button("Why am I seeing this?", systemImage: "questionmark.circle", action: onOpenWhy)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(story.isSaved ? "Unsave" : "Save",
                   systemImage: story.isSaved ? "bookmark.slash" : "bookmark",
                   action: onToggleSave)
                .tint(.blue)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(story.isRead ? "Unread" : "Read",
                   systemImage: story.isRead ? "circle.fill" : "checkmark.circle",
                   action: onToggleRead)
                .tint(.gray)
        }
    }

    private var leadLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let imageURL {
                StoryImage(url: imageURL, aspectRatio: 16 / 9, cornerRadius: 14)
            }
            title.font(.system(.title2, design: .serif).weight(story.isRead ? .regular : .semibold))
            summary(lines: 3)
            byline
        }
    }

    private var compactLayout: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                title.font(.system(.headline, design: .serif).weight(story.isRead ? .regular : .semibold))
                summary(lines: 2)
                byline
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // At the largest text sizes the words need the whole width.
            if let imageURL, !dynamicTypeSize.isAccessibilitySize {
                StoryImage(url: imageURL, aspectRatio: 1, cornerRadius: 10)
                    .frame(width: 84)
            }
        }
    }

    private var title: some View {
        Text(story.title)
            .foregroundStyle(story.isRead ? .secondary : .primary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 4)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder
    private func summary(lines: Int) -> some View {
        if let text = story.summary, !text.isEmpty {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(lines)
                .multilineTextAlignment(.leading)
        }
    }

    private var byline: some View {
        HStack(spacing: 6) {
            if !story.isRead {
                Circle()
                    .fill(.tint)
                    .frame(width: 8, height: 8)
            }
            Text("\(story.sourceName) · \(stack.relativeTime)")
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            if story.isSaved {
                Image(systemName: "bookmark.fill")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// A story picture. It takes no space if the picture can't be loaded.
private struct StoryImage: View {
    let url: URL
    let aspectRatio: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                Color.clear
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .overlay { image.resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            case .failure:
                EmptyView()
            default:
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(.secondarySystemFill))
                    .aspectRatio(aspectRatio, contentMode: .fit)
            }
        }
    }
}

private struct FilterChip: View {
    let label: String
    var count: Int?
    let isOn: Bool
    /// Tapping takes this chip away, so it shows a small x.
    var removes = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label)
                if let count, count > 0 {
                    Text(count, format: .number).foregroundStyle(.secondary)
                }
                if removes {
                    Image(systemName: "xmark").font(.caption2.weight(.bold))
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(isOn ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(Color(.secondarySystemFill)),
                        in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(removes ? "Removes this filter." : "")
    }
}

// MARK: - Filters Sheet

private struct FilterSheet: View {
    @EnvironmentObject private var store: SignalDeckStore
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \FeedSource.name, order: .forward) private var allSources: [FeedSource]

    @Binding var enableNationalSlice: Bool
    @Binding var priorityKeywords: String
    @Binding var mutedKeywords: String

    var body: some View {
        NavigationStack {
            Form {
                Section("Feed") {
                    Picker("Published", selection: $store.timeWindow) {
                        ForEach(TimeWindow.allCases) { window in
                            Text(window.title).tag(window)
                        }
                    }
                    Toggle("Unread only", isOn: $store.unreadOnly)
                    Toggle("Saved only", isOn: $store.savedOnly)
                }

                Section("National") {
                    Toggle("Show national news", isOn: $enableNationalSlice)
                }

                Section("Topics") {
                    TextField("Priority keywords (comma separated)", text: $priorityKeywords)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Muted keywords (comma separated)", text: $mutedKeywords)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Toggle("Hide muted stories", isOn: $store.hideMuted)

                    Text("Tip: Use short phrases. Example: tesla, riverhead, zoning, metrorail. Muted stories are ranked lower unless you hide them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("Show all sources") {
                        store.hiddenSourceIDs.removeAll()
                    }
                    .disabled(store.hiddenSourceIDs.isEmpty)

                    ForEach(allSources) { source in
                        Toggle(source.name, isOn: sourceVisibility(source.id))
                    }
                } header: {
                    Text("Sources")
                } footer: {
                    Text("Hidden sources stay in SignalDeck and keep refreshing. They are only left out of Home.")
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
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

    private func sourceVisibility(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { !store.hiddenSourceIDs.contains(id) },
            set: { visible in
                if visible {
                    store.hiddenSourceIDs.remove(id)
                } else {
                    store.hiddenSourceIDs.insert(id)
                }
            }
        )
    }
}

// MARK: - Why This Story

struct WhyThisStoryView: View {
    @EnvironmentObject private var store: SignalDeckStore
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
                    Button("Done", systemImage: "checkmark") { dismiss() }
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
