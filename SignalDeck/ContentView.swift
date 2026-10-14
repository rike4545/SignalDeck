// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import Observation
import SafariServices
import StoreKit
import UniformTypeIdentifiers
import WebKit

struct ContentView: View {
    @State private var savedStore = SavedArticlesStore()
    @State private var readStore = ReadHistoryStore()
    @State private var meetingNotesStore = MeetingNotesStore()
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(AppExperienceStore.self) private var appExperience
    @Environment(NotificationRouter.self) private var notificationRouter
    @EnvironmentObject private var stacksStore: StacksStore
    @Environment(\.openURL) private var openURL
    @State private var selectedTab: RootTab = .headlines

    var body: some View {
        let activeViewStyle = appSettings.viewStyle

        TabView(selection: $selectedTab) {
            Tab("Headlines", systemImage: "newspaper.fill", value: RootTab.headlines) {
                HeadlinesView(savedStore: savedStore, readStore: readStore)
            }

            Tab("Stacks", systemImage: "square.stack.3d.up.fill", value: RootTab.stacks) {
                HomeView()
            }

            Tab("Community", systemImage: "person.2.fill", value: RootTab.community) {
                CommunityView()
            }

            Tab("Saved", systemImage: "bookmark.fill", value: RootTab.saved) {
                SavedArticlesView(savedStore: savedStore, readStore: readStore)
            }

            Tab("More", systemImage: "ellipsis", value: RootTab.more) {
                MoreView(savedStore: savedStore, readStore: readStore, notesStore: meetingNotesStore)
            }
        }
        .id(activeViewStyle)
        .followsSystemAccessibility()
        .modifier(ToastHostModifier(toast: $stacksStore.toast))
        .tint(BrandTheme.accent)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .background(
            ZStack {
                BrandTheme.screenGradient(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast && !BrandTheme.isNewsie {
                    RadialGradient(
                        colors: [BrandTheme.accent.opacity(0.12), .clear],
                        center: .topLeading,
                        startRadius: 40,
                        endRadius: 420
                    )
                }
            }
            .ignoresSafeArea()
        )
        .transaction { transaction in
            if appSettings.effectiveReduceMotion {
                transaction.animation = nil
            }
        }
        .onChange(of: notificationRouter.pendingArticleURL) { _, pendingURL in
            guard pendingURL != nil else { return }
            selectedTab = .headlines
        }
        .onChange(of: notificationRouter.pendingTab) { _, pendingTab in
            guard let pendingTab else { return }
            selectedTab = pendingTab
            notificationRouter.pendingTab = nil
            A11y.announce(pendingTab == .stacks ? String(localized: "Stacks") : String(localized: "Headlines"))
        }
    }

    private func openArticle(_ article: Article, selectedArticle: Binding<Article?>) {
        if appSettings.openLinksInBrowser {
            openURL(article.url)
        } else {
            selectedArticle.wrappedValue = article
        }
    }
}

struct LocalSignatureFooter: View {
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        VStack(spacing: 4) {
            Capsule()
                .fill(BrandTheme.accentRibbon())
                .frame(width: 42, height: 4)
                .padding(.bottom, 4)
            Text("App Created and Coded Locally")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Text("Riverhead On The Record")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            ZStack {
                BrandTheme.chromeFill(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BrandTheme.border(for: appSettings.effectiveHighContrast))
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func localSignatureFooter() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            LocalSignatureFooter()
        }
    }

    func articleReaderPresentation(
        selectedArticle: Binding<Article?>,
        isRegularWidth: Bool,
        savedStore: SavedArticlesStore,
        readStore: ReadHistoryStore
    ) -> some View {
        self
            .sheet(item: isRegularWidth ? .constant(nil) : selectedArticle) { article in
                ArticleReaderView(article: article, readStore: readStore)
                    .presentationDragIndicator(.hidden)
            }
            .fullScreenCover(item: isRegularWidth ? selectedArticle : .constant(nil)) { article in
                ArticleReaderView(article: article, readStore: readStore)
            }
    }
}

private struct HeadlinesView: View {
    private static let initialBrowsePreferences = HeadlinesBrowsePreferences.load()

    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppExperienceStore.self) private var appExperience
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(NotificationRouter.self) private var notificationRouter
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openURL) private var openURL
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    @State private var model = HeadlinesViewModel()
    @State private var selectedArticle: Article?
    @State private var query = Self.initialBrowsePreferences.query
    @State private var filter = Self.initialBrowsePreferences.filter
    @State private var selectedTopic = Self.initialBrowsePreferences.selectedTopic
    @State private var sortOrder = Self.initialBrowsePreferences.sortOrder

    private let dateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var inlineAdInterval: Int {
        isRegularWidth ? 6 : 5
    }

    private var activeBrowseTokens: [HeadlinesBrowseToken] {
        var tokens: [HeadlinesBrowseToken] = []
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if filter != .all {
            tokens.append(.filter(filter))
        }
        if let selectedTopic {
            tokens.append(.topic(selectedTopic))
        }
        if sortOrder != .newest {
            tokens.append(.sort(sortOrder))
        }
        if !trimmedQuery.isEmpty {
            tokens.append(.query(trimmedQuery))
        }

        return tokens
    }

    private var visiblePublisherHosts: [String] {
        let allowed = appSettings.allowedPublisherHosts
        if !allowed.isEmpty {
            return allowed.sorted()
        }
        let hosts = NewsSection.feedSources.compactMap { source in
            source.feedURL.host?.replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
        }
        return Array(Set(hosts)).sorted()
    }

    private var hasActiveBrowseFilters: Bool {
        !activeBrowseTokens.isEmpty
    }

    private var canShowAds: Bool {
        !subscriptionStore.hasAdFreeAccess && appExperience.canShowAds
    }

    var body: some View {
        let savedIDs = savedStore.savedIDs
        let readIDs = readStore.readIDs
        let displayed = displayedArticles(savedIDs: savedIDs, readIDs: readIDs)

        NavigationStack {
            Group {
                if model.isLoading && model.articles.isEmpty {
                    HeadlinesLoadingState()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if let errorMessage = model.errorMessage, model.articles.isEmpty {
                    ContentUnavailableView(
                        "Couldn't Load Headlines",
                        systemImage: "wifi.exclamationmark",
                        description: Text(errorMessage)
                    )
                } else {
                    if isRegularWidth {
                        headlinesRegularWidthContent(displayed: displayed, savedIDs: savedIDs, readIDs: readIDs)
                    } else {
                        headlinesCompactContent(displayed: displayed, savedIDs: savedIDs, readIDs: readIDs)
                    }
                }
            }
            .navigationTitle("Headlines")
            .navigationBarTitleDisplayMode(isRegularWidth ? .inline : .automatic)
            .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .searchable(text: $query, prompt: "Search headlines")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if model.isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Refreshing headlines")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Filter headlines", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Filter", selection: $filter) {
                            ForEach(HeadlinesFilter.allCases) { item in
                                Text(item.localizedTitle).tag(item)
                            }
                        }

                        Picker("Topic", selection: $selectedTopic) {
                            Text("All Topics").tag(nil as String?)
                            ForEach(availableTopics, id: \.self) { topic in
                                Text(topic).tag(Optional(topic))
                            }
                        }

                        Picker("Sort", selection: $sortOrder) {
                            ForEach(HeadlinesSortOrder.allCases) { item in
                                Text(item.localizedTitle).tag(item)
                            }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityInputLabels(["Filter headlines", "Headlines filters"])
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Refresh headlines", systemImage: "arrow.clockwise") {
                        Task { await model.load(force: true) }
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityHint("Downloads the latest stories")
                    .accessibilityInputLabels(["Refresh headlines", "Reload headlines"])
                }
            }
            .task {
                await model.load(force: false)
            }
            .refreshable {
                await model.load(force: true)
            }
            .onChange(of: query) { _, _ in
                persistBrowsePreferences()
            }
            .onChange(of: filter) { _, _ in
                persistBrowsePreferences()
            }
            .onChange(of: selectedTopic) { _, _ in
                persistBrowsePreferences()
            }
            .onChange(of: sortOrder) { _, _ in
                persistBrowsePreferences()
            }
            .articleReaderPresentation(
                selectedArticle: $selectedArticle,
                isRegularWidth: isRegularWidth,
                savedStore: savedStore,
                readStore: readStore
            )
        }
        .onChange(of: notificationRouter.pendingArticleURL) { _, url in
            guard let url else { return }
            let allArticles = model.articles
            if let article = allArticles.first(where: { $0.url == url }) {
                readStore.markRead(article)
                openArticle(article)
            } else {
                openURL(url)
            }
            notificationRouter.pendingArticleURL = nil
        }
    }

    private func openArticle(_ article: Article) {
        if appSettings.openLinksInBrowser {
            openURL(article.url)
        } else {
            selectedArticle = article
        }
    }

    private var availableTopics: [String] {
        Array(Set(model.articles.flatMap(\.topics))).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    @ViewBuilder
    private func headlinesCompactContent(displayed: [Article], savedIDs: Set<String>, readIDs: Set<String>) -> some View {
        List {
            Section {
                HeadlinesHeroCard()
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 4, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                HeadlinesStatusCard(
                    totalCount: displayed.count,
                    isLoading: model.isLoading,
                    lastUpdated: model.lastUpdated
                )
                .listRowInsets(DeviceLayout.rowInsets(top: 4, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                PublisherBadgeRow(hosts: visiblePublisherHosts)
                    .listRowInsets(DeviceLayout.rowInsets(top: 0, bottom: 6, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                if hasActiveBrowseFilters {
                    HeadlinesActiveFiltersCard(tokens: activeBrowseTokens, onRemove: removeBrowseToken, onReset: resetBrowseFilters)
                        .listRowInsets(DeviceLayout.rowInsets(top: 0, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                if canShowAds {
                    HeadlinesNativeAdCard()
                        .listRowInsets(DeviceLayout.rowInsets(top: 4, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }

            if displayed.isEmpty {
                HeadlinesEmptyState(
                    hasActiveFilters: hasActiveBrowseFilters,
                    onReset: resetBrowseFilters
                )
                .listRowInsets(DeviceLayout.rowInsets(top: 12, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            ForEach(Array(displayed.enumerated()), id: \.element.id) { index, article in
                headlinesRow(article: article, savedIDs: savedIDs, readIDs: readIDs)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                if shouldShowInlineAd(after: index, totalCount: displayed.count) {
                    HeadlinesBannerCard()
                        .listRowInsets(DeviceLayout.rowInsets(top: 4, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
    }

    @ViewBuilder
    private func headlinesRegularWidthContent(displayed: [Article], savedIDs: Set<String>, readIDs: Set<String>) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 14) {
                    HeadlinesHeroCard()

                    HStack(alignment: .top, spacing: 14) {
                        HeadlinesStatusCard(
                            totalCount: displayed.count,
                            isLoading: model.isLoading,
                            lastUpdated: model.lastUpdated
                        )
                    }
                }

                PublisherBadgeRow(hosts: visiblePublisherHosts)

                if canShowAds {
                    HeadlinesNativeAdCard()
                }

                if hasActiveBrowseFilters {
                    HeadlinesActiveFiltersCard(tokens: activeBrowseTokens, onRemove: removeBrowseToken, onReset: resetBrowseFilters)
                }

                if displayed.isEmpty {
                    HeadlinesEmptyState(
                        hasActiveFilters: hasActiveBrowseFilters,
                        onReset: resetBrowseFilters
                    )
                } else {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 18, alignment: .top),
                            GridItem(.flexible(), spacing: 18, alignment: .top)
                        ],
                        spacing: 18
                    ) {
                        ForEach(Array(displayed.enumerated()), id: \.element.id) { index, article in
                            headlinesRow(article: article, savedIDs: savedIDs, readIDs: readIDs)

                            if shouldShowInlineAd(after: index, totalCount: displayed.count) {
                                HeadlinesBannerCard()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 18)
            .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
            .frame(maxWidth: .infinity)
        }
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
    }

    private func headlinesRow(article: Article, savedIDs: Set<String>, readIDs: Set<String>) -> some View {
        let isSaved = savedIDs.contains(article.id)
        let isUnread = !readIDs.contains(article.id)

        return Button {
            readStore.markRead(article)
            openArticle(article)
        } label: {
            ArticleRowView(
                article: article,
                dateText: dateFormatter.localizedString(for: article.publishedAt, relativeTo: .now),
                showsSummary: true,
                isSaved: isSaved,
                isUnread: isUnread
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.tr("Opens article from the publisher"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: isSaved ? "Remove from saved" : "Save article") {
            savedStore.toggle(article)
        }
        .contextMenu {
            Button {
                readStore.markRead(article)
                openArticle(article)
            } label: {
                Label("Open", systemImage: "doc.text")
            }

            ShareLink(item: article.url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }

            Button {
                openURL(article.url)
            } label: {
                Label("Open in Browser", systemImage: "safari")
            }

            Button {
                savedStore.toggle(article)
            } label: {
                Label(isSaved ? "Unsave" : "Save", systemImage: isSaved ? "bookmark.slash" : "bookmark")
            }
        }
        .modifier(HeadlineSwipeActions(enabled: !isRegularWidth, isSaved: isSaved) {
            savedStore.toggle(article)
        })
    }

    private func shouldShowInlineAd(after index: Int, totalCount: Int) -> Bool {
        guard canShowAds else { return false }
        guard totalCount > inlineAdInterval else { return false }

        let articleNumber = index + 1
        guard articleNumber.isMultiple(of: inlineAdInterval) else { return false }
        return articleNumber < totalCount
    }

    private func displayedArticles(savedIDs: Set<String>, readIDs: Set<String>) -> [Article] {
        let base: [Article]
        switch filter {
        case .all:
            base = model.articles
        case .saved:
            base = model.articles.filter { savedIDs.contains($0.id) }
        case .unread:
            base = model.articles.filter { !readIDs.contains($0.id) }
        }

        let topicFiltered = if let selectedTopic {
            base.filter { article in
                article.topics.contains {
                    $0.localizedCaseInsensitiveCompare(selectedTopic) == .orderedSame
                }
            }
        } else {
            base
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let queryFiltered = if trimmedQuery.isEmpty {
            topicFiltered
        } else {
            topicFiltered.filter { article in
                article.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                article.summary.localizedCaseInsensitiveContains(trimmedQuery) ||
                article.topics.contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
            }
        }

        switch sortOrder {
        case .newest:
            return queryFiltered.sorted { $0.publishedAt > $1.publishedAt }
        case .oldest:
            return queryFiltered.sorted { $0.publishedAt < $1.publishedAt }
        case .topic:
            return queryFiltered.sorted { lhs, rhs in
                let lhsTopic = lhs.primaryTopic ?? "~"
                let rhsTopic = rhs.primaryTopic ?? "~"
                let topicOrder = lhsTopic.localizedCaseInsensitiveCompare(rhsTopic)
                if topicOrder != .orderedSame {
                    return topicOrder == .orderedAscending
                }
                return lhs.publishedAt > rhs.publishedAt
            }
        }
    }

    private func persistBrowsePreferences() {
        HeadlinesBrowsePreferences(
            query: query,
            filterRawValue: filter.rawValue,
            selectedTopic: selectedTopic,
            sortOrderRawValue: sortOrder.rawValue
        )
        .persist()
    }

    private func removeBrowseToken(_ token: HeadlinesBrowseToken) {
        switch token {
        case .filter:
            filter = .all
        case .topic:
            selectedTopic = nil
        case .sort:
            sortOrder = .newest
        case .query:
            query = ""
        }
    }

    private func resetBrowseFilters() {
        query = ""
        filter = .all
        selectedTopic = nil
        sortOrder = .newest
    }
}

private struct SectionsView: View {
    /// True when pushed from another NavigationStack (More), so we don't nest stacks.
    var embedded = false
    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    @State private var model = HeadlinesViewModel()

    private var sectionSummaries: [SectionSummary] {
        NewsSection.all.map { section in
            let articles = model.articles.filter { section.matches($0) }
            return SectionSummary(section: section, articles: articles)
        }
    }

    var body: some View {
        if embedded {
            sectionsContent
        } else {
            NavigationStack { sectionsContent }
        }
    }

    private var sectionsContent: some View {
            Group {
                if BrandTheme.isExperimental {
                    ExperimentalSectionsDashboard(
                        summaries: sectionSummaries,
                        isLoading: model.isLoading,
                        lastUpdated: model.lastUpdated,
                        subscriptionStore: subscriptionStore
                    )
                } else {
                    SectionsListContent(
                        summaries: sectionSummaries,
                        isLoading: model.isLoading,
                        lastUpdated: model.lastUpdated,
                        subscriptionStore: subscriptionStore,
                        horizontalSizeClass: horizontalSizeClass
                    )
                }
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("Sections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationDestination(for: NewsSection.self) { section in
                SectionDetailView(
                    section: section,
                    model: model,
                    savedStore: savedStore,
                    readStore: readStore
                )
            }
            .task {
                await model.load(force: false)
            }
            .refreshable {
                await model.load(force: true)
            }
    }
}

private struct SectionSummary: Identifiable {
    let section: NewsSection
    let articles: [Article]

    var id: String { section.id }
}

private struct ExperimentalSectionsDashboard: View {
    @Environment(AppExperienceStore.self) private var appExperience
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let summaries: [SectionSummary]
    let isLoading: Bool
    let lastUpdated: Date?
    let subscriptionStore: SubscriptionStore

    private var columns: [GridItem] {
        horizontalSizeClass == .regular
            ? [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
            : [GridItem(.flexible(), spacing: 14)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ExperimentalSectionsHeroCard(
                    totalStories: summaries.first(where: { $0.section.id == "home" })?.articles.count ?? 0,
                    trackedSections: summaries.count,
                    lastUpdated: lastUpdated,
                    isLoading: isLoading
                )

                if !subscriptionStore.hasAdFreeAccess && appExperience.canShowAds {
                    HeadlinesBannerCard()
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(summaries) { summary in
                        NavigationLink(value: summary.section) {
                            ExperimentalSectionCard(summary: summary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 18)
            .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
            .frame(maxWidth: .infinity)
        }
    }
}

private struct SectionsListContent: View {
    @Environment(AppExperienceStore.self) private var appExperience
    let summaries: [SectionSummary]
    let isLoading: Bool
    let lastUpdated: Date?
    let subscriptionStore: SubscriptionStore
    let horizontalSizeClass: UserInterfaceSizeClass?

    var body: some View {
        List {
            Section {
                HeadlinesStatusCard(
                    totalCount: summaries.first(where: { $0.section.id == "home" })?.articles.count ?? 0,
                    isLoading: isLoading,
                    lastUpdated: lastUpdated
                )
                .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                if !subscriptionStore.hasAdFreeAccess && appExperience.canShowAds {
                    HeadlinesBannerCard()
                        .listRowInsets(DeviceLayout.rowInsets(top: 4, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }

            ForEach(summaries) { summary in
                NavigationLink(value: summary.section) {
                    SectionSummaryRow(summary: summary)
                }
                .buttonStyle(.plain)
                .listRowInsets(DeviceLayout.rowInsets(top: 6, bottom: 6, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
    }
}

private struct SectionSummaryRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let summary: SectionSummary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: summary.section.icon)
                .font(.title3.weight(.semibold))
                .frame(width: 34, height: 34)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .foregroundStyle(BrandTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(summary.section.title)
                        .font(BrandTheme.headlineFont())
                        .foregroundStyle(.primary)

                    Text(L10n.format("%d", summary.articles.count))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(appSettings.effectiveHighContrast ? .primary : BrandTheme.accentDark)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BrandTheme.accentSoft.opacity(appSettings.effectiveHighContrast ? 0.18 : 0.28))
                        .clipShape(Capsule())
                }

                Text(summary.section.subtitle)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(BrandTheme.cardFill(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 8, x: 0, y: 3)
    }
}

private struct ExperimentalSectionsHeroCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let totalStories: Int
    let trackedSections: Int
    let lastUpdated: Date?
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sections Pulse")
                        .font(.caption.weight(.black))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.8))
                    Text("Browse the newsroom by lane")
                        .font(BrandTheme.titleFont())
                        .foregroundStyle(.white)
                }

                Spacer()

                if isLoading {
                    ProgressView()
                        .tint(.white)
                }
            }

            HStack(spacing: 12) {
                ExperimentalMetricPill(title: "Stories", value: "\(totalStories)")
                ExperimentalMetricPill(title: "Sections", value: "\(trackedSections)")
                ExperimentalMetricPill(title: "Updated", value: lastUpdatedText)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                BrandTheme.heroGradient(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    RadialGradient(
                        colors: [Color.white.opacity(0.22), .clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 180
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.heroCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.heroCornerRadius, style: .continuous)
                .stroke(BrandTheme.accent.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 16, x: 0, y: 8)
    }

    private var lastUpdatedText: String {
        guard let lastUpdated else { return L10n.tr("Now") }
        return lastUpdated.formatted(date: .omitted, time: .shortened)
    }
}

private struct ExperimentalMetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.68))
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.white.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
    }
}

private struct ExperimentalSectionCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let summary: SectionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(summary.section.featureLabel.uppercased())
                        .font(.caption2.weight(.black))
                        .tracking(1.1)
                        .foregroundStyle(BrandTheme.accentDark)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BrandTheme.accentSoft.opacity(appSettings.effectiveHighContrast ? 0.18 : 0.22))
                        .clipShape(Capsule())

                    Text(summary.section.title)
                        .font(BrandTheme.titleFont())
                        .foregroundStyle(.primary)
                }

                Spacer()

                Image(systemName: summary.section.icon)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(BrandTheme.accent)
                    .frame(width: 42, height: 42)
                    .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Text(summary.section.subtitle)
                .font(BrandTheme.bodyFont())
                .foregroundStyle(.secondary)

            HStack {
                Label(L10n.format("%d stories", summary.articles.count), systemImage: "doc.text")
                Spacer()
                Label("Open", systemImage: "arrow.right")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(BrandTheme.accentDark)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .leading)
        .background(
            ZStack {
                BrandTheme.cardFill(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    LinearGradient(
                        colors: [BrandTheme.coolTint.opacity(0.22), BrandTheme.warmTint.opacity(0.12), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 12, x: 0, y: 4)
    }
}

private struct SectionDetailView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openURL) private var openURL
    let section: NewsSection
    let model: HeadlinesViewModel
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    @State private var selectedArticle: Article?
    @State private var query = ""

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var filteredArticles: [Article] {
        let base = model.articles.filter { section.matches($0) }
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedQuery.isEmpty else { return base }

        return base.filter { article in
            article.title.localizedCaseInsensitiveContains(trimmedQuery) ||
            article.summary.localizedCaseInsensitiveContains(trimmedQuery) ||
            article.topics.contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
        }
    }

    var body: some View {
        Group {
            if filteredArticles.isEmpty {
                SectionEmptyState(section: section)
            } else {
                List(filteredArticles) { article in
                    Button {
                        readStore.markRead(article)
                        openArticle(article)
                    } label: {
                        ArticleRowView(
                            article: article,
                            dateText: article.publishedAt.formatted(date: .abbreviated, time: .shortened),
                            showsSummary: true,
                            isSaved: savedStore.contains(article),
                            isUnread: !readStore.contains(article)
                        )
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Open Website", systemImage: "safari") {
                    openURL(section.url)
                }
            }
        }
        .searchable(text: $query, prompt: L10n.format("Search %@", section.title))
        .articleReaderPresentation(
            selectedArticle: $selectedArticle,
            isRegularWidth: isRegularWidth,
            savedStore: savedStore,
            readStore: readStore
        )
    }

    private func openArticle(_ article: Article) {
        if appSettings.openLinksInBrowser {
            openURL(article.url)
        } else {
            selectedArticle = article
        }
    }
}

private struct SectionEmptyState: View {
    let section: NewsSection

    var body: some View {
        ContentUnavailableView(
            section.title,
            systemImage: section.icon,
            description: Text("No matching stories are cached right now. You can still open the live section website from the toolbar.")
        )
    }
}

private struct SavedArticlesView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openURL) private var openURL
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    @State private var selectedArticle: Article?
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SavedDigestCard(articles: savedStore.savedArticles)
                        .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                if filteredSavedArticles.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No Saved Articles",
                            systemImage: "bookmark",
                            description: Text("Save stories from Headlines to read later.")
                        )
                    }
                    .listRowInsets(DeviceLayout.rowInsets(top: 12, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(filteredSavedArticles) { article in
                            Button {
                                readStore.markRead(article)
                                openArticle(article)
                            } label: {
                                ArticleRowView(
                                    article: article,
                                    dateText: article.url.host ?? article.url.absoluteString,
                                    showsSummary: false,
                                    isSaved: true,
                                    isUnread: !readStore.contains(article)
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .accessibilityHint("Opens saved article")
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    savedStore.remove(article)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
            .frame(maxWidth: .infinity)
            .scrollContentBackground(.hidden)
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("Saved")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .searchable(text: $query, prompt: "Search saved stories")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !savedStore.savedArticles.isEmpty {
                        EditButton()
                            .accessibilityLabel("Edit saved articles")
                    }
                }
            }
            .articleReaderPresentation(
                selectedArticle: $selectedArticle,
                isRegularWidth: horizontalSizeClass == .regular,
                savedStore: savedStore,
                readStore: readStore
            )
        }
    }

    private var filteredSavedArticles: [Article] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return savedStore.savedArticles }

        return savedStore.savedArticles.filter { article in
            article.title.localizedCaseInsensitiveContains(trimmedQuery) ||
            article.summary.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    private func openArticle(_ article: Article) {
        if appSettings.openLinksInBrowser {
            openURL(article.url)
        } else {
            selectedArticle = article
        }
    }
}

private struct RecentsView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openURL) private var openURL
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    @State private var selectedArticle: Article?

    var body: some View {
        List {
            Section {
                RecentsSummaryCard(articles: readStore.recentlyRead)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            if readStore.recentlyRead.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No Recent Reads",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Articles you open will appear here.")
                    )
                }
                .listRowInsets(DeviceLayout.rowInsets(top: 12, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(readStore.recentlyRead) { article in
                        Button {
                            openArticle(article)
                        } label: {
                            ArticleRowView(
                                article: article,
                                dateText: "Recently read",
                                showsSummary: false,
                                isSaved: savedStore.contains(article),
                                isUnread: false
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .contextMenu {
                            ShareLink(item: article.url) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                openURL(article.url)
                            } label: {
                                Label("Open in Browser", systemImage: "safari")
                            }
                            Button {
                                savedStore.toggle(article)
                            } label: {
                                Label(savedStore.contains(article) ? "Unsave" : "Save", systemImage: savedStore.contains(article) ? "bookmark.slash" : "bookmark")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle("Recents")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !readStore.recentlyRead.isEmpty {
                    Button("Clear") {
                        readStore.clear()
                    }
                    .accessibilityLabel("Clear recent articles")
                }
            }
        }
        .articleReaderPresentation(
            selectedArticle: $selectedArticle,
            isRegularWidth: horizontalSizeClass == .regular,
            savedStore: savedStore,
            readStore: readStore
        )
    }

    private func openArticle(_ article: Article) {
        if appSettings.openLinksInBrowser {
            openURL(article.url)
        } else {
            selectedArticle = article
        }
    }
}

private struct SettingsView: View {
    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    let notesStore: MeetingNotesStore
    @State private var showingSubscriptionSheet = false
    @State private var selectedSettingsURL: IdentifiedURL?
    @State private var showingAboutPrivacy = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var appSettings = appSettings

        List {
            Section("Membership") {
                Button {
                    showingSubscriptionSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: subscriptionStore.hasAdFreeAccess ? "checkmark.seal.fill" : "rectangle.badge.minus")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(subscriptionStore.hasAdFreeAccess ? BrandTheme.accentDark : BrandTheme.accent)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(subscriptionStore.hasAdFreeAccess ? "Ad-Free Active" : "Go Ad-Free")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(subscriptionStore.hasAdFreeAccess ? "Manage or restore your monthly subscription." : "Remove ads for $3.99 per month.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens subscription options")

                Button {
                    openURL(AppLinks.manageSubscriptions)
                } label: {
                    settingsActionRow(
                        title: "Manage Subscription",
                        subtitle: "Open your App Store subscriptions screen.",
                        systemImage: "creditcard"
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens App Store subscription management")

                Button {
                    Task {
                        await subscriptionStore.restorePurchases()
                    }
                } label: {
                    settingsActionRow(
                        title: "Restore Purchases",
                        subtitle: "Check App Store purchases for existing ad-free access.",
                        systemImage: "arrow.clockwise"
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Ads help reduce the administrative cost for app development and Apple Developer Program fees.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }

            Section("Accessibility") {
                Picker("App Text Size", selection: $appSettings.textSizeOption) {
                    ForEach(AppTextSizeOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(appSettings.textSizeOption.accessibilityDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Reader text and in-app cards update immediately.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)

                Toggle("Higher Contrast", isOn: $appSettings.highContrastEnabled)
                if appSettings.systemIncreasedContrast {
                    Text("Also following your iPhone's Increase Contrast setting.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Toggle("Reduce Motion", isOn: $appSettings.reduceMotionEnabled)
                if appSettings.systemReduceMotion {
                    Text("Also following your iPhone's Reduce Motion setting.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Button("Reset Accessibility Settings") {
                    appSettings.resetAccessibilitySettings()
                }
            }

            Section("Appearance") {
                Picker("App View", selection: $appSettings.viewStyle) {
                    ForEach(AppViewStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(AppViewStyle.allCases) { style in
                            Button {
                                appSettings.viewStyle = style
                            } label: {
                                AppViewStylePreviewCard(style: style, isSelected: appSettings.viewStyle == style)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(style.title)
                            .accessibilityValue(appSettings.viewStyle == style ? "Selected" : "Not selected")
                            .accessibilityHint(style.accessibilityDescription)
                        }
                    }
                    .padding(.vertical, 4)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(appSettings.viewStyle.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(appSettings.viewStyle.accessibilityDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }

            Section("Reading") {
                Toggle("Open Links in Default Browser Instead", isOn: $appSettings.openLinksInBrowser)
                Toggle("Background Refresh Headlines", isOn: $appSettings.backgroundRefreshEnabled)
                Toggle("Breaking News Alerts", isOn: $appSettings.breakingNewsEnabled)

                Picker("Breaking Alert Threshold", selection: $appSettings.breakingAlertSensitivity) {
                    ForEach(BreakingAlertSensitivity.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                Toggle("Quiet Hours", isOn: $appSettings.quietHoursEnabled)
                if appSettings.quietHoursEnabled {
                    DatePicker("Quiet Hours Start", selection: quietHoursStartBinding, displayedComponents: .hourAndMinute)
                    DatePicker("Quiet Hours End", selection: quietHoursEndBinding, displayedComponents: .hourAndMinute)
                }

                Picker("Freshness Delay", selection: $appSettings.freshnessDelay) {
                    ForEach(FreshnessDelayOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Allowed Publisher Hosts")
                        .font(.subheadline.weight(.semibold))
                    TextField("riverheadlocal.com", text: $appSettings.allowedPublisherHostsText, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Comma-separated hostnames. If this list is filled in, only those publishers appear in the feed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Blocked Publisher Hosts")
                        .font(.subheadline.weight(.semibold))
                    TextField("example.com", text: $appSettings.blockedPublisherHostsText, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Comma-separated hostnames to suppress even if they also appear in the allowed list.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(appSettings.openLinksInBrowser ? "Articles will open in your default browser." : "Articles will open in an in-app browser using the publisher's original page.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("The app shows headline-level metadata only: headline, source, date, topic, and link.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(appSettings.backgroundRefreshEnabled ? "The app can refresh headline cache in the background when iOS gives it time." : "Headlines update only while the app is open or when you refresh manually.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(appSettings.breakingNewsEnabled ? "The app will send a local alert for newly detected headlines when iOS allows background refresh." : "Breaking news alerts are off.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(appSettings.breakingAlertSensitivity.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if appSettings.quietHoursEnabled {
                        Text("Quiet hours mute breaking alerts between your selected start and end times.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text(appSettings.freshnessDelay == .none ? "Newly published headlines can appear immediately." : L10n.format("Headlines wait %@ before appearing in the app.", appSettings.freshnessDelay.title))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }

            Section("Widgets") {
                Picker("Widget Headlines", selection: $appSettings.widgetHeadlineMode) {
                    ForEach(WidgetHeadlineMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Text("Choose whether the widget shows the top headlines or only breaking alerts.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Library") {
                settingsMetricRow(title: "Saved Articles", value: "\(savedStore.savedArticles.count)")
                settingsMetricRow(title: "Meeting Notes", value: "\(notesStore.notes.count)")
                settingsMetricRow(title: "Active Notes", value: "\(notesStore.liveCount)")
                settingsMetricRow(title: "Follow-Up Items", value: "\(notesStore.followUpCount)")
                settingsMetricRow(title: "Reminders", value: "\(notesStore.reminderCount)")
                settingsMetricRow(title: "Recent Reads", value: "\(readStore.recentlyRead.count)")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Publications are all rights reserved by the respective publications.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("SignalDeck is copyrighted 2026. B. Carroll. 1-15133681261")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .frame(maxWidth: DeviceLayout.readingWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $showingSubscriptionSheet) {
            SubscriptionSheetView()
                .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $selectedSettingsURL) { identified in
            SafariView(url: identified.url)
                .ignoresSafeArea()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showingAboutPrivacy) {
            AboutPrivacyView()
                .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .localSignatureFooter()
    }

    private func settingsRow(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func settingsMetricRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(value)
    }

    private func settingsActionRow(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var quietHoursStartBinding: Binding<Date> {
        Binding(
            get: { dateFromMinutes(appSettings.quietHoursStartMinutes) },
            set: { appSettings.quietHoursStartMinutes = minutesFromDate($0) }
        )
    }

    private var quietHoursEndBinding: Binding<Date> {
        Binding(
            get: { dateFromMinutes(appSettings.quietHoursEndMinutes) },
            set: { appSettings.quietHoursEndMinutes = minutesFromDate($0) }
        )
    }

    private func dateFromMinutes(_ minutes: Int) -> Date {
        let hour = max(0, minutes / 60)
        let minute = max(0, minutes % 60)
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .minute, value: hour * 60 + minute, to: today) ?? Date()
    }

    private func minutesFromDate(_ date: Date) -> Int {
        let hour = Calendar.current.component(.hour, from: date)
        let minute = Calendar.current.component(.minute, from: date)
        return hour * 60 + minute
    }
}

private struct MoreView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let savedStore: SavedArticlesStore
    let readStore: ReadHistoryStore
    let notesStore: MeetingNotesStore
    @EnvironmentObject private var stacksStore: StacksStore
    @State private var showingBriefing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MoreHeroCard()

                    VStack(spacing: 12) {
                        NavigationLink {
                            SectionsView(embedded: true, savedStore: savedStore, readStore: readStore)
                        } label: {
                            MoreRow(
                                title: "Sections",
                                subtitle: "Browse Riverhead headlines by news, obituaries, traffic, and weather.",
                                systemImage: "square.grid.2x2"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            SourcesView()
                        } label: {
                            MoreRow(
                                title: "Sources",
                                subtitle: "Add, remove, and check the RSS feeds behind your Stacks.",
                                systemImage: "dot.radiowaves.left.and.right"
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showingBriefing = true
                        } label: {
                            MoreRow(
                                title: "Briefing",
                                subtitle: "Build a shareable, listenable summary of your top stacks.",
                                systemImage: "text.badge.plus"
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isButton)

                        NavigationLink {
                            MeetingNotesView(notesStore: notesStore)
                        } label: {
                            MoreRow(
                                title: "Notes",
                                subtitle: "Capture meeting notes, reminders, and exports.",
                                systemImage: "note.text.badge.plus"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            RecentsView(savedStore: savedStore, readStore: readStore)
                        } label: {
                            MoreRow(
                                title: "Recents",
                                subtitle: "Pick up where you left off across headlines.",
                                systemImage: "clock.arrow.circlepath"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            SettingsView(savedStore: savedStore, readStore: readStore, notesStore: notesStore)
                        } label: {
                            MoreRow(
                                title: "Settings",
                                subtitle: "Membership, accessibility, alerts, and privacy controls.",
                                systemImage: "gearshape.fill"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            StacksSettingsView()
                        } label: {
                            MoreRow(
                                title: "Stacks Settings",
                                subtitle: "Refresh tuning, topic keywords, and reader options for Stacks.",
                                systemImage: "slider.horizontal.3"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: DeviceLayout.contentWidth(for: nil))
                .frame(maxWidth: .infinity)
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(isPresented: $showingBriefing) {
                BriefingView()
                    .environmentObject(stacksStore)
            }
        }
    }
}

private struct MoreHeroCard: View {
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("More from SignalDeck")
                .font(BrandTheme.headlineFont())
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Text("Sections, sources, briefings, notes, recent reads, and app settings.")
                .font(BrandTheme.bodyFont())
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                BrandTheme.cardFill(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    LinearGradient(
                        colors: [BrandTheme.coolTint.opacity(0.18), BrandTheme.warmTint.opacity(0.12), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 8, x: 0, y: 3)
    }
}

private struct MoreRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 36, height: 36)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(BrandTheme.headlineFont())
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 6, x: 0, y: 2)
        .accessibilityElement(children: .combine)
    }
}

private struct AppViewStylePreviewCard: View {
    let style: AppViewStyle
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: style.previewCornerRadius, style: .continuous)
                    .fill(style.previewSurface)
                    .frame(width: 136, height: 84)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(style.previewAccent)
                            .frame(height: style == .newsie ? 2 : 8)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: style.previewCornerRadius, style: .continuous)
                            .stroke(isSelected ? style.previewAccent : style.previewAccent.opacity(0.18), lineWidth: isSelected ? 2 : 1)
                    }

                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: style == .newsie ? 3 : 8, style: .continuous)
                        .fill(style.previewHighlight)
                        .frame(width: 74, height: style == .newsie ? 10 : 16)
                    VStack(alignment: .leading, spacing: 5) {
                        Rectangle()
                            .fill(style.previewAccent.opacity(0.75))
                            .frame(width: 92, height: 3)
                        Rectangle()
                            .fill(style.previewAccent.opacity(0.24))
                            .frame(width: 72, height: 3)
                        Rectangle()
                            .fill(style.previewAccent.opacity(0.16))
                            .frame(width: 58, height: 3)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 18)
            }

            HStack(spacing: 6) {
                Text(style.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                if isSelected {
                    Label("Current", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .labelStyle(.iconOnly)
                        .foregroundStyle(style.previewAccent)
                        .accessibilityHidden(true)
                }
            }

            Text(style.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(width: 136, alignment: .leading)
        }
        .frame(width: 136, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct CommunityView: View {
    @Environment(AppExperienceStore.self) private var appExperience
    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @State private var selectedURL: IdentifiedURL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Community and Events")
                            .font(BrandTheme.headlineFont())
                        Text("Find official agendas, civic calendars, newsletter access, and ways to reach the newsroom.")
                            .font(BrandTheme.bodyFont())
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                    .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                            .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                    )
                    .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 8, x: 0, y: 3)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                if !subscriptionStore.hasAdFreeAccess && appExperience.canShowAds {
                    Section {
                        HeadlinesBannerCard()
                            .listRowInsets(DeviceLayout.rowInsets(top: 4, bottom: 8, sizeClass: horizontalSizeClass))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }

                Section {
                    NavigationLink {
                        TownDeskBriefingView()
                    } label: {
                        CommunityActionRow(
                            title: "Town Desk Briefing",
                            subtitle: "Original Riverhead Local reporting notes and civic context.",
                            systemImage: "newspaper"
                        )
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                    NavigationLink {
                        LocalSignalsView()
                    } label: {
                        CommunityActionRow(
                            title: "Local Signals",
                            subtitle: "Primary-source alerts, agendas, and notices.",
                            systemImage: "dot.radiowaves.left.and.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                ForEach(CommunityResourceSection.all) { section in
                    Section {
                        ForEach(section.items) { item in
                            Button {
                                openDestination(item.url)
                            } label: {
                                CommunityResourceRow(item: item)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }

                        if section.id == "support" {
                            Button {
                                requestReview()
                            } label: {
                                CommunityActionRow(
                                    title: "Rate This App",
                                    subtitle: "Leave an App Store rating if the app is useful.",
                                    systemImage: "star"
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(section.title)
                            Text(section.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
            .frame(maxWidth: .infinity)
            .scrollContentBackground(.hidden)
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("Community")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(item: $selectedURL) { identified in
                SafariView(url: identified.url)
                    .ignoresSafeArea()
                    .presentationDetents([.large])
            }
        }
    }

    private func openDestination(_ url: URL) {
        if appSettings.openLinksInBrowser {
            openURL(url)
        } else {
            selectedURL = .init(id: url.absoluteString, url: url)
        }
    }
}

private struct CommunityResourceRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let item: CommunityResource

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 32, height: 32)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.iconCornerRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(BrandTheme.headlineFont())
                    .foregroundStyle(.primary)
                Text(item.subtitle)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "arrow.up.right.square")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 6, x: 0, y: 2)
        .accessibilityElement(children: .combine)
    }
}

private struct CommunityActionRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 32, height: 32)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.iconCornerRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(BrandTheme.headlineFont())
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 6, x: 0, y: 2)
        .accessibilityElement(children: .combine)
    }
}

private struct MeetingNotesView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let notesStore: MeetingNotesStore
    @State private var selectedNote: MeetingNote?
    @State private var query = ""
    @State private var statusFilter: MeetingNoteStatus?

    var body: some View {
        List {
            Section {
                MeetingNotesDashboardCard(
                    notesStore: notesStore,
                    onCreateNote: { type in
                        selectedNote = notesStore.makeDraftNote(meetingType: type)
                    }
                )
                .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if !notesStore.notes.isEmpty {
                Section {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            MeetingNotesFilterChip(
                                title: "All",
                                systemImage: "tray.full",
                                isSelected: statusFilter == nil
                            ) {
                                statusFilter = nil
                            }

                            ForEach(MeetingNoteStatus.allCases) { status in
                                MeetingNotesFilterChip(
                                    title: status.localizedTitle,
                                    systemImage: status.icon,
                                    isSelected: statusFilter == status
                                ) {
                                    statusFilter = status
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                }
                .listRowInsets(DeviceLayout.rowInsets(top: 0, bottom: 4, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if filteredNotes.isEmpty {
                Section {
                    ContentUnavailableView(
                        query.isEmpty ? "No Meeting Notes" : "No Matching Notes",
                        systemImage: "note.text",
                        description: Text(query.isEmpty ? "Create a note for a public hearing, town board meeting, or work session." : "Try a different search or filter.")
                    )
                }
                .listRowInsets(DeviceLayout.rowInsets(top: 12, bottom: 8, sizeClass: horizontalSizeClass))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(filteredNotes) { note in
                        Button {
                            selectedNote = note
                        } label: {
                            MeetingNoteRowView(note: note)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(DeviceLayout.rowInsets(top: 8, bottom: 8, sizeClass: horizontalSizeClass))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .contextMenu {
                            Button {
                                selectedNote = note
                            } label: {
                                Label("Open", systemImage: "note.text")
                            }

                            ShareLink(item: note.shareText) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }

                            Button {
                                notesStore.togglePin(note)
                            } label: {
                                Label(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.slash" : "pin")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                notesStore.togglePin(note)
                            } label: {
                                Label(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.slash" : "pin")
                            }
                            .tint(.orange)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                notesStore.delete(note)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle("Meeting Notes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .searchable(text: $query, prompt: "Search notes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Create meeting note", systemImage: "plus.circle.fill") {
                    ForEach(MeetingType.allCases) { type in
                        Button {
                            selectedNote = notesStore.makeDraftNote(meetingType: type)
                        } label: {
                            Label(type.localizedTitle, systemImage: type.icon)
                        }
                    }
                }
                .labelStyle(.iconOnly)
                .accessibilityInputLabels(["Create meeting note", "New meeting note"])
            }
        }
        .sheet(item: $selectedNote) { note in
            MeetingNoteEditorView(note: note, notesStore: notesStore)
                .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.medium, .large])
        }
    }

    private var filteredNotes: [MeetingNote] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return notesStore.notes.filter { note in
            let matchesQuery = trimmedQuery.isEmpty || note.title.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.location.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.body.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.takeaway.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.followUp.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.meetingType.rawValue.localizedCaseInsensitiveContains(trimmedQuery) ||
            note.meetingType.localizedTitle.localizedCaseInsensitiveContains(trimmedQuery)
            let matchesStatus = statusFilter == nil || note.status == statusFilter
            return matchesQuery && matchesStatus
        }
    }
}

private struct MeetingNotesDashboardCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let notesStore: MeetingNotesStore
    let onCreateNote: (MeetingType) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cover Meetings Better")
                .font(BrandTheme.headlineFont())

            Text("Start a meeting note, capture takeaways, schedule a follow-up reminder, and export clean notes after the meeting.")
                .font(BrandTheme.bodyFont())
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                dashboardMetric(title: "Notes", value: "\(notesStore.notes.count)")
                dashboardMetric(title: "Active", value: "\(notesStore.liveCount)")
                dashboardMetric(title: "Reminders", value: "\(notesStore.reminderCount)")
            }

            HStack(spacing: 10) {
                Button {
                    onCreateNote(.publicHearing)
                } label: {
                    Label("Hearing Note", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MeetingDashboardButtonStyle(filled: true, highContrastEnabled: appSettings.effectiveHighContrast))

                Button {
                    onCreateNote(.townBoard)
                } label: {
                    Label("Board Note", systemImage: "building.columns")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MeetingDashboardButtonStyle(filled: false, highContrastEnabled: appSettings.effectiveHighContrast))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 8, x: 0, y: 3)
    }

    private func dashboardMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(BrandTheme.accentDark)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
    }
}

private struct MeetingNotesFilterChip: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .foregroundStyle(isSelected ? Color.white : BrandTheme.accentDark)
                .background(isSelected ? BrandTheme.accent : BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: isSelected ? 0 : 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct MeetingDashboardButtonStyle: ButtonStyle {
    let filled: Bool
    let highContrastEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .foregroundStyle(filled ? Color.white : BrandTheme.accentDark)
            .background(filled ? BrandTheme.accent : BrandTheme.cardSurface(for: highContrastEnabled))
            .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous)
                    .stroke(BrandTheme.border(for: highContrastEnabled), lineWidth: filled ? 0 : 1)
            )
            .opacity(configuration.isPressed ? 0.88 : 1)
    }
}

private struct MeetingNoteRowView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let note: MeetingNote

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: note.meetingType.icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 32, height: 32)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.iconCornerRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Text(note.title.isEmpty ? note.meetingType.localizedTitle : note.title)
                        .font(BrandTheme.headlineFont())
                        .foregroundStyle(.primary)

                    if note.isPinned {
                        Image(systemName: "pin.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 8) {
                    Text(note.meetingType.localizedTitle.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(BrandTheme.accentDark)

                    Text(note.status.localizedTitle.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(note.status == .inProgress ? Color.white : BrandTheme.accentDark)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(note.status == .inProgress ? BrandTheme.accent : BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                        .clipShape(Capsule())

                    Text(note.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                if !note.location.isEmpty {
                    Text(note.location)
                        .font(BrandTheme.bodyFont())
                        .foregroundStyle(.secondary)
                }

                if !note.takeaway.isEmpty {
                    Label(note.takeaway, systemImage: "text.quote")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

                Text(note.bodyPreview)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if !note.followUp.isEmpty {
                    Label(note.followUp, systemImage: "arrow.turn.down.right")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(BrandTheme.accentDark)
                        .lineLimit(2)
                }

                if note.reminderEnabled, let reminderDate = note.reminderDate {
                    Label("Reminder \(reminderDate.formatted(date: .abbreviated, time: .shortened))", systemImage: "bell.badge")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 6, x: 0, y: 2)
        .accessibilityElement(children: .combine)
    }
}

private struct MeetingNoteEditorView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var note: MeetingNote
    @State private var showingTextExporter = false
    @State private var showingPDFExporter = false
    @State private var didExplicitlySave = false
    @State private var isPolishingWithAI = false
    @State private var aiErrorMessage: String?
    @State private var aiPolishPreview: MeetingNotePolishResult?
    let notesStore: MeetingNotesStore

    init(note: MeetingNote, notesStore: MeetingNotesStore) {
        self._note = State(initialValue: note)
        self.notesStore = notesStore
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Meeting title", text: $note.title)
                            .textInputAutocapitalization(.words)
                            .font(.title3.weight(.semibold))

                        Picker("Meeting type", selection: $note.meetingType) {
                            ForEach(MeetingType.allCases) { type in
                                Text(type.localizedTitle).tag(type)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker("Status", selection: $note.status) {
                            ForEach(MeetingNoteStatus.allCases) { status in
                                Text(status.localizedTitle).tag(status)
                            }
                        }
                        .pickerStyle(.segmented)

                        DatePicker("Date and time", selection: $note.date)

                        TextField("Location", text: $note.location)
                            .textInputAutocapitalization(.words)

                        TextField("Key takeaway", text: $note.takeaway, axis: .vertical)
                            .lineLimit(2...4)

                        TextField("Follow-up", text: $note.followUp, axis: .vertical)
                            .lineLimit(2...4)

                        Toggle("Reminder", isOn: $note.reminderEnabled)

                        if note.reminderEnabled {
                            DatePicker(
                                "Reminder time",
                                selection: reminderBinding,
                                in: Date.now...,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                        }
                    }

                    quickInsertBar

                    if isPolishingWithAI {
                        MeetingNoteAIStatusCard()
                    }

                    TextEditor(text: $note.body)
                        .font(.body.monospaced())
                        .frame(minHeight: 320)
                        .padding(12)
                        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                        )

                    HStack(spacing: 12) {
                        ShareLink(item: note.shareText) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }

                        Spacer()

                        Button(note.isPinned ? "Unpin" : "Pin") {
                            note.isPinned.toggle()
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BrandTheme.accentDark)
                }
                .frame(maxWidth: DeviceLayout.readingWidth(for: horizontalSizeClass), alignment: .leading)
                .padding(20)
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle(note.title.isEmpty ? "New Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") {
                        saveAndDismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Note actions", systemImage: "ellipsis.circle") {
                        Button("Polish with AI") {
                            polishWithAI()
                        }
                        .disabled(!canUseAIPolish || isPolishingWithAI)

                        Button("Use Template") {
                            note.body = note.meetingType.template
                        }

                        Button("Export as Text") {
                            showingTextExporter = true
                        }

                        Button("Export as PDF") {
                            showingPDFExporter = true
                        }
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityInputLabels(["Note actions", "More note actions"])
                }
            }
        }
        .onDisappear {
            guard !didExplicitlySave else { return }
            notesStore.saveDraftIfNeeded(note)
        }
        .fileExporter(
            isPresented: $showingTextExporter,
            document: MeetingNoteExporter.plainTextDocument(for: note),
            contentType: .plainText,
            defaultFilename: MeetingNoteExporter.suggestedFilename(for: note, fileExtension: "txt")
        ) { _ in }
        .fileExporter(
            isPresented: $showingPDFExporter,
            document: MeetingNoteExporter.pdfDocument(for: note),
            contentType: .pdf,
            defaultFilename: MeetingNoteExporter.suggestedFilename(for: note, fileExtension: "pdf")
        ) { _ in }
        .sheet(item: $aiPolishPreview) { result in
            MeetingNoteAIPreviewView(
                result: result,
                onApply: {
                    applyPolish(result)
                    aiPolishPreview = nil
                },
                onCancel: {
                    aiPolishPreview = nil
                }
            )
            .presentationDetents(horizontalSizeClass == .regular ? [.medium] : [.medium, .large])
        }
        .alert("AI Note Polish", isPresented: Binding(
            get: { aiErrorMessage != nil },
            set: { if !$0 { aiErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(aiErrorMessage ?? "")
        }
    }

    private var quickInsertBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                quickInsertButton("Time", systemImage: "clock") {
                    insertLine("[\(Date.now.formatted(date: .omitted, time: .shortened))] ")
                }
                quickInsertButton("Speaker", systemImage: "person.fill") {
                    insertLine("Speaker: ")
                }
                quickInsertButton("Action", systemImage: "checklist") {
                    insertLine("Action item: ")
                }
                quickInsertButton("Vote", systemImage: "checkmark.circle") {
                    insertLine("Vote: ")
                }
                quickInsertButton("Comment", systemImage: "text.bubble") {
                    insertLine("Public comment: ")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func quickInsertButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func insertLine(_ line: String) {
        if !note.body.isEmpty && !note.body.hasSuffix("\n") {
            note.body.append("\n")
        }
        note.body.append(line)
    }

    private var reminderBinding: Binding<Date> {
        Binding(
            get: { note.reminderDate ?? max(note.date, .now.addingTimeInterval(1800)) },
            set: { note.reminderDate = $0 }
        )
    }

    private var canUseAIPolish: Bool {
        let meaningfulBody = note.body.trimmingCharacters(in: .whitespacesAndNewlines) != note.meetingType.template.trimmingCharacters(in: .whitespacesAndNewlines)
        return meaningfulBody ||
            !note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !note.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !note.takeaway.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !note.followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func saveAndDismiss() {
        if !note.reminderEnabled {
            note.reminderDate = nil
        } else if note.reminderDate == nil {
            note.reminderDate = max(note.date, .now.addingTimeInterval(1800))
        }
        didExplicitlySave = true
        notesStore.update(note)
        dismiss()
    }

    private func polishWithAI() {
        guard !isPolishingWithAI else { return }
        isPolishingWithAI = true
        aiErrorMessage = nil

        Task {
            do {
                let result = try await MeetingNotePolishService.shared.polish(note)
                await MainActor.run {
                    aiPolishPreview = result
                    isPolishingWithAI = false
                }
            } catch {
                await MainActor.run {
                    aiErrorMessage = error.localizedDescription
                    isPolishingWithAI = false
                }
            }
        }
    }

    private func applyPolish(_ result: MeetingNotePolishResult) {
        if !result.titleSuggestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            note.title = result.titleSuggestion.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        note.takeaway = result.takeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        note.followUp = result.followUp.trimmingCharacters(in: .whitespacesAndNewlines)
        let polishedBody = result.polishedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !polishedBody.isEmpty {
            note.body = polishedBody
        }
    }
}

private struct MeetingNoteAIStatusCard: View {
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(BrandTheme.accent)

            VStack(alignment: .leading, spacing: 4) {
                Text("Polishing with AI")
                    .font(.subheadline.weight(.semibold))
                Text("The note stays grounded in your current draft and won’t invent missing facts.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(14)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}

private struct MeetingNoteAIPreviewView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss
    let result: MeetingNotePolishResult
    let onApply: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    previewSection(title: "Suggested Title", body: displayValue(result.titleSuggestion))
                    previewSection(title: "Takeaway", body: displayValue(result.takeaway))
                    previewSection(title: "Follow-Up", body: displayValue(result.followUp))
                    previewSection(title: "Polished Note", body: displayValue(result.polishedBody))
                }
                .padding(20)
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("AI Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        onCancel()
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        onApply()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func previewSection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(body)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                        .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                )
        }
    }

    private func displayValue(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No supported update." : trimmed
    }
}

private struct ArticleReaderView: View {
    let article: Article
    let readStore: ReadHistoryStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            SafariView(url: article.url)
                .ignoresSafeArea()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Open in Safari", systemImage: "safari") {
                            openURL(article.url)
                        }
                    }
                }
        }
        .task {
            readStore.markRead(article)
        }
    }
}

private struct WelcomeOnboardingView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Welcome to SignalDeck")
                            .font(.largeTitle.weight(.bold))
                        Text("Get straight to the local news, save stories for later, and keep the app feeling calm before sponsored placements appear.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    onboardingCard(
                        title: "Read first, ads later",
                        systemImage: "timer",
                        body: "Your first 30 seconds stay focused on headlines so new sessions feel smoother and more engaging."
                    )

                    onboardingCard(
                        title: "Catch up fast",
                        systemImage: "newspaper.fill",
                        body: "Headlines, sections, community links, and recents are all one tap away from the tab bar."
                    )

                    onboardingCard(
                        title: "Make it yours",
                        systemImage: "textformat.size",
                        body: "Adjust text size, contrast, motion, and browser preferences anytime in Settings."
                    )

                    Button("Start Reading", action: onContinue)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(BrandTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.top, 8)
                }
                .padding(20)
            }
            .background(BrandTheme.screenGradient(for: appSettings.effectiveHighContrast).ignoresSafeArea())
            .navigationBarBackButtonHidden()
        }
    }

    private func onboardingCard(title: String, systemImage: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .frame(width: 40, height: 40)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .foregroundStyle(BrandTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.headline)
                Text(body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}

private struct HeadlinesLoadingState: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var rowCount: Int {
        horizontalSizeClass == .regular ? 4 : 5
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HeadlinesHeroCard()
                    .redacted(reason: .placeholder)

                HeadlinesStatusCard(totalCount: 0, isLoading: true, lastUpdated: nil)
                    .redacted(reason: .placeholder)

                ForEach(0..<rowCount, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 10) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.secondary.opacity(0.14))
                            .frame(height: 18)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.secondary.opacity(0.12))
                            .frame(height: 16)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.secondary.opacity(0.1))
                            .frame(width: 120, height: 12)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                    .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                            .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
                    )
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 18)
            .frame(maxWidth: DeviceLayout.contentWidth(for: horizontalSizeClass))
            .frame(maxWidth: .infinity)
        }
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
    }
}

private struct HeadlinesStatusCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let totalCount: Int
    let isLoading: Bool
    let lastUpdated: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Capsule()
                .fill(BrandTheme.accentRibbon())
                .frame(width: 52, height: 5)

            HStack {
                Text(L10n.format("%d stories", totalCount))
                    .font(BrandTheme.isNewsie ? .system(.subheadline, design: .serif).weight(.semibold) : .subheadline.weight(.semibold))
                Spacer()
                if isLoading {
                    Label("Refreshing", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                        .foregroundStyle(BrandTheme.accent)
                }
            }
            Text(lastUpdatedText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                BrandTheme.chromeFill(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: false), radius: 12, x: 0, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(L10n.format("%d stories", totalCount)). \(lastUpdatedText)")
    }

    private var lastUpdatedText: String {
        guard let lastUpdated else { return L10n.tr("Not updated yet") }
        return L10n.format("Updated %@", lastUpdated.formatted(date: .abbreviated, time: .shortened))
    }
}

private struct HeadlinesActiveFiltersCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let tokens: [HeadlinesBrowseToken]
    let onRemove: (HeadlinesBrowseToken) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Active filters")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button("Clear all", action: onReset)
                    .font(.caption.weight(.semibold))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tokens) { token in
                        Button {
                            onRemove(token)
                        } label: {
                            Label(token.label, systemImage: "xmark")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Removes this filter")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}

private struct HeadlinesEmptyState: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let hasActiveFilters: Bool
    let onReset: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(hasActiveFilters ? "No Matching Headlines" : "No Headlines Yet", systemImage: "newspaper")
        } description: {
            Text(
                hasActiveFilters
                ? "Try clearing one of the active filters or search terms to widen the feed."
                : "Pull to refresh or try again in a moment while the feed updates."
            )
        } actions: {
            if hasActiveFilters {
                Button("Clear Filters", action: onReset)
                    .buttonStyle(.borderedProminent)
                    .tint(BrandTheme.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}

private struct HeadlinesHeroCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isNewsie: Bool {
        BrandTheme.isNewsie
    }

    private var heroDateText: String {
        Date.now.formatted(date: .abbreviated, time: .omitted)
    }

    private var heroDaypart: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12:
            return "Morning Desk"
        case 12..<17:
            return "Afternoon Desk"
        case 17..<22:
            return "Evening Desk"
        default:
            return "Late Desk"
        }
    }

    private var heroCornerRadius: CGFloat {
        BrandTheme.heroCornerRadius
    }

    private var heroTitleFont: Font {
        switch appSettings.viewStyle {
        case .classic:
            return .title2.weight(.heavy)
        case .newsie:
            return .system(.largeTitle, design: .serif).weight(.bold)
        case .experimental:
            return .largeTitle.weight(.black)
        }
    }

    private var heroSubtitleFont: Font {
        isNewsie ? .system(.body, design: .serif) : .subheadline.weight(.medium)
    }

    private var brandForeground: Color {
        isNewsie ? .primary : .white.opacity(0.94)
    }

    private var pillForeground: Color {
        isNewsie ? .primary : .white.opacity(0.92)
    }

    private var titleForeground: Color {
        isNewsie ? .primary : .white
    }

    private var subtitleForeground: Color {
        isNewsie ? .secondary : .white.opacity(0.84)
    }

    private var tagForeground: Color {
        isNewsie ? BrandTheme.accentDark : .white.opacity(0.92)
    }

    private var heroPadding: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 14 : 18
    }

    @ViewBuilder
    private var heroBackground: some View {
        if isNewsie {
            BrandTheme.cardSurface(for: appSettings.effectiveHighContrast)
        } else {
            ZStack {
                BrandTheme.heroGradient(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    RadialGradient(
                        colors: [.white.opacity(0.2), .clear],
                        center: .topTrailing,
                        startRadius: 12,
                        endRadius: 180
                    )
                    HeroBackdropShapes()
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SIGNALDECK")
                            .font(.caption.weight(.black))
                            .tracking(1.5)
                            .foregroundStyle(brandForeground)
                        Text(heroDateText.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(brandForeground.opacity(0.9))
                    }

                    Spacer()

                    Text(heroDaypart)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isNewsie ? BrandTheme.cardSurface(for: appSettings.effectiveHighContrast) : Color.white.opacity(0.16))
                        .clipShape(Capsule())
                        .overlay {
                            if isNewsie {
                                Capsule()
                                    .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                            }
                        }
                        .foregroundStyle(pillForeground)
                }

                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SIGNALDECK")
                            .font(.caption.weight(.black))
                            .tracking(1.5)
                            .foregroundStyle(brandForeground)
                        Text(heroDateText.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(brandForeground.opacity(0.9))
                    }

                    Text(heroDaypart)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isNewsie ? BrandTheme.cardSurface(for: appSettings.effectiveHighContrast) : Color.white.opacity(0.16))
                        .clipShape(Capsule())
                        .overlay {
                            if isNewsie {
                                Capsule()
                                    .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                            }
                        }
                        .foregroundStyle(pillForeground)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("Source-first")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isNewsie ? BrandTheme.iconFill(for: appSettings.effectiveHighContrast) : Color.white.opacity(0.14))
                        .clipShape(Capsule())
                        .foregroundStyle(pillForeground)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Source-first")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isNewsie ? BrandTheme.iconFill(for: appSettings.effectiveHighContrast) : Color.white.opacity(0.14))
                        .clipShape(Capsule())
                        .foregroundStyle(pillForeground)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Riverhead, First.")
                    .font(heroTitleFont)
                    .foregroundStyle(titleForeground)
                Text("Riverhead and North Fork headlines, public records, and neighbor-to-neighbor reporting.")
                    .font(heroSubtitleFont)
                    .foregroundStyle(subtitleForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Label("Headlines", systemImage: "newspaper")
                    Label("Town Hall", systemImage: "building.columns")
                    Label("North Fork", systemImage: "water.waves")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(tagForeground)

                VStack(alignment: .leading, spacing: 6) {
                    Label("Headlines", systemImage: "newspaper")
                    Label("Town Hall", systemImage: "building.columns")
                    Label("North Fork", systemImage: "water.waves")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(tagForeground)
            }

        }
        .padding(heroPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(heroBackground)
        .clipShape(RoundedRectangle(cornerRadius: heroCornerRadius, style: .continuous))
        .overlay(alignment: .topLeading) {
            Capsule()
                .fill(BrandTheme.accentRibbon())
                .frame(width: 88, height: 6)
                .padding(.top, 12)
                .padding(.leading, 18)
        }
        .overlay(
            RoundedRectangle(cornerRadius: heroCornerRadius, style: .continuous)
                .stroke(
                    isNewsie
                        ? BrandTheme.border(for: appSettings.effectiveHighContrast)
                        : (appSettings.effectiveHighContrast ? Color.black.opacity(0.35) : BrandTheme.accent.opacity(0.25)),
                    lineWidth: 1
                )
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: false), radius: 16, x: 0, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("SignalDeck. Riverhead first. Headlines, town hall, and North Fork reporting.")
    }
}

private struct HeroBackdropShapes: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(BrandTheme.accentSoft.opacity(0.22))
                .frame(width: 160, height: 120)
                .rotationEffect(.degrees(-8))
                .offset(x: 120, y: -40)

            Circle()
                .fill(BrandTheme.accent.opacity(0.12))
                .frame(width: 180, height: 180)
                .offset(x: -90, y: 70)

            HeroWaveShape()
                .stroke(BrandTheme.accent.opacity(0.2), lineWidth: 2)
                .frame(width: 220, height: 80)
                .offset(x: -40, y: -10)
        }
        .accessibilityHidden(true)
    }
}

private struct HeroWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let startX = rect.minX
        let endX = rect.maxX
        let amplitude = rect.height * 0.22

        path.move(to: CGPoint(x: startX, y: midY))
        path.addCurve(
            to: CGPoint(x: rect.width * 0.35, y: midY - amplitude),
            control1: CGPoint(x: rect.width * 0.12, y: midY + amplitude),
            control2: CGPoint(x: rect.width * 0.22, y: midY - amplitude)
        )
        path.addCurve(
            to: CGPoint(x: rect.width * 0.7, y: midY + amplitude),
            control1: CGPoint(x: rect.width * 0.48, y: midY - amplitude * 1.2),
            control2: CGPoint(x: rect.width * 0.58, y: midY + amplitude)
        )
        path.addCurve(
            to: CGPoint(x: endX, y: midY - amplitude * 0.5),
            control1: CGPoint(x: rect.width * 0.82, y: midY + amplitude * 1.1),
            control2: CGPoint(x: rect.width * 0.92, y: midY - amplitude * 0.6)
        )
        return path
    }
}

private struct HeadlineSwipeActions: ViewModifier {
    let enabled: Bool
    let isSaved: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button {
                    action()
                } label: {
                    Label(isSaved ? "Unsave" : "Save", systemImage: isSaved ? "bookmark.slash" : "bookmark")
                }
                .tint(BrandTheme.accent)
            }
        } else {
            content
        }
    }
}

private struct ArticleRowView: View {
    let article: Article
    let dateText: String
    let showsSummary: Bool
    let isSaved: Bool
    let isUnread: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Capsule()
                    .fill(BrandTheme.accentRibbon())
                    .frame(width: BrandTheme.isNewsie ? 30 : 38, height: BrandTheme.isNewsie ? 3 : 5)

                Text(dateText.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(BrandTheme.accentDark)

                Spacer()

                if isUnread {
                    if differentiateWithoutColor {
                        Text("NEW")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(BrandTheme.accentDark)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(BrandTheme.accentSoft.opacity(appSettings.effectiveHighContrast ? 0.18 : 0.28))
                            .clipShape(Capsule())
                            .accessibilityHidden(true)
                    } else {
                        Circle()
                            .fill(BrandTheme.accent)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                    }
                }

                if isSaved {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(BrandTheme.accent)
                        .accessibilityHidden(true)
                }
            }

            Text(article.title)
                .font(BrandTheme.headlineFont())
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)

            HStack(spacing: 8) {
                Text(article.sourceLabel.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                    .clipShape(Capsule())

                if let topic = article.primaryTopic {
                    Text(topic.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                        .clipShape(Capsule())
                }
            }

            if showsSummary && !article.summary.isEmpty {
                Text(article.summary)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (horizontalSizeClass == .regular ? 3 : 2))
            }
        }
        .padding(horizontalSizeClass == .regular ? 18 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: horizontalSizeClass == .regular ? 164 : nil, alignment: .topLeading)
        .background(
            ZStack {
                BrandTheme.cardFill(for: appSettings.effectiveHighContrast)
                if !appSettings.effectiveHighContrast {
                    LinearGradient(
                        colors: [Color.white.opacity(0.18), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
        .shadow(color: BrandTheme.cardShadow(for: appSettings.effectiveHighContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 10, x: 0, y: 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(L10n.tr("Double tap to open the article from the publisher"))
    }

    private var accessibilityLabel: String {
        var parts = [article.title, dateText]
        parts.append(article.sourceLabel)
        if showsSummary && !article.summary.isEmpty {
            parts.append(article.summary)
        }
        if isSaved {
            parts.append(L10n.tr("Saved"))
        }
        if isUnread {
            parts.append(L10n.tr("Unread"))
        }
        return parts.joined(separator: ". ")
    }
}


private struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.dismissButtonStyle = .close
        return controller
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

private struct AboutPrivacyView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Group {
                        Text("About SignalDeck")
                            .font(.title2.weight(.bold))
                        Text("SignalDeck is a local-news reader focused on headlines, story stacks from the sources you follow, saved stories, meeting notes, recent reads, and direct access to each publisher's original pages.")
                            .font(.body)
                        Text("The app is designed for headline discovery and research access to publisher pages rather than reproducing articles inside the app.")
                            .font(.body)
                    }

                    Group {
                        Text("Privacy Summary")
                            .font(.headline)
                        Text("This app stores saved articles, recent reads, meeting notes, follow-up reminders, ad-free status, and accessibility preferences on-device to personalize the reading experience. The app also opens publisher webpages in a browser view and loads Google AdMob advertisements unless you have an active ad-free subscription.")
                            .font(.body)
                        Text("AdMob may collect data needed to serve and measure ads. Publisher website pages you open may apply their own cookies, analytics, and site policies.")
                            .font(.body)
                        Text("Headline data is limited to feed metadata such as title, link, publication date, topics, source, and host filtering rules. Full article text and publisher images are not cached for offline reading inside the app.")
                            .font(.body)
                        Text("The app does not generate substitute rewrites of fresh publisher stories for the headline feed.")
                            .font(.body)
                    }

                    Group {
                        Text("Respecting Publishers")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Text("SignalDeck exists to send readers to the news organizations that report the news, not to replace them. Every story shows only a headline, the source, the date, and a link, and opens on the publisher's own page, with the publisher's own ads and paywall intact.")
                            .font(.body)
                        Text("The app does not copy article text, excerpts, or images, does not scrape websites, and does not rewrite or republish stories. It reads only the RSS and Atom feeds that publishers syndicate, honors your blocked-publisher list, and can hold fresh headlines back with the Freshness Delay setting.")
                            .font(.body)
                        Text("Publishers who would like their feed removed can contact us and it will be taken off the default list.")
                            .font(.body)
                    }

                    Group {
                        Text("Meeting Notes")
                            .font(.headline)
                        Text("Meeting notes are stored only on this device. You can create public hearing and town board notes, add takeaways and follow-up items, schedule local reminder notifications, and export notes as text or PDF.")
                            .font(.body)
                    }

                    Group {
                        Text("Rights")
                            .font(.headline)
                        Text("Publications are all rights reserved by the respective publications.")
                            .font(.body)
                        Text("SignalDeck is copyrighted 2026. B. Carroll. 1-15133681261")
                            .font(.body)
                    }

                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("About and Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}
