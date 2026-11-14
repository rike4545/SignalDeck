//
//  CoverageView.swift
//  SignalDeck
//
//  Next-wave Sources management:
//  - Single “Sources” screen (coverage + management + health)
//  - Add + Delete + Enable/Disable
//  - Manual Refresh
//  - OPML import/export (export copies OPML to clipboard)
//  - Per-source health badges (with backoff info)
//
//  Swift 6 • iOS 17+
//

import Foundation
import SwiftUI
import Observation
import SwiftData
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#endif

@MainActor
struct CoverageView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: StacksStore
    @Environment(AppSettingsStore.self) private var appSettings

    @Query(sort: \FeedSource.name, order: .forward) private var sources: [FeedSource]
    @Query(sort: \Headline.fetchedAt, order: .reverse) private var headlines: [Headline]

    @State private var searchText: String = ""

    @AppStorage("sd_sources_show_disabled") private var showDisabled: Bool = true
    @AppStorage("sd_sources_problems_only") private var problemsOnly: Bool = false
    @AppStorage("sd_sources_refresh_after_opml") private var refreshAfterOPMLImport: Bool = true

    @State private var showAdd = false

    @State private var pendingDelete: FeedSource?
    @State private var showDeleteConfirm = false

    @State private var showImporter = false
    @State private var opmlError: String?
    @State private var showOPMLError = false

    var body: some View {
        // Computed once per render instead of once per row (each call walks every stored headline).
        let counts = headlineCounts

        List {
                summarySection

                if !enabledSources.isEmpty {
                    Section("Enabled") {
                        ForEach(filtered(enabledSources)) { src in
                            NavigationLink {
                                SourceCoverageDetailView(source: src)
                            } label: {
                                SourceRowView(
                                    source: src,
                                    totalCount: counts[src.id] ?? 0,
                                    health: store.health(for: src.id)
                                )
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    pendingDelete = src
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    src.enabled.toggle()
                                    if src.enabled { src.cooldownUntil = nil }
                                    try? modelContext.save()
                                } label: {
                                    Label(src.enabled ? "Disable" : "Enable",
                                          systemImage: src.enabled ? "pause.circle" : "play.circle")
                                }
                                .tint(src.enabled ? .orange : .green)
                            }
                        }
                    }
                }

                if showDisabled, !disabledSources.isEmpty {
                    Section("Disabled") {
                        ForEach(filtered(disabledSources)) { src in
                            NavigationLink {
                                SourceCoverageDetailView(source: src)
                            } label: {
                                SourceRowView(
                                    source: src,
                                    totalCount: counts[src.id] ?? 0,
                                    health: store.health(for: src.id)
                                )
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    pendingDelete = src
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    src.enabled.toggle()
                                    if src.enabled { src.cooldownUntil = nil }
                                    try? modelContext.save()
                                } label: {
                                    Label(src.enabled ? "Disable" : "Enable",
                                          systemImage: src.enabled ? "pause.circle" : "play.circle")
                                }
                                .tint(src.enabled ? .orange : .green)
                            }
                        }
                    }
                }

                if sources.isEmpty {
                    ContentUnavailableView(
                        "No sources yet",
                        systemImage: "dot.radiowaves.left.and.right",
                        description: Text("Add RSS or Atom feeds published by the news sources you follow.")
                    )
                }
            }
            .stacksScreenBackground(highContrast: appSettings.effectiveHighContrast)
            .navigationTitle("Sources")
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { Task { await store.refreshAll(context: modelContext) } } label: {
                            Label("Refresh now", systemImage: "arrow.clockwise")
                        }
                        .disabled(store.isRefreshing || enabledSources.isEmpty)

                        Button { showAdd = true } label: {
                            Label("Add source", systemImage: "plus")
                        }

                        Divider()

                        Toggle("Show disabled", isOn: $showDisabled)
                        Toggle("Problems only", isOn: $problemsOnly)

                        Divider()

                        Button { showImporter = true } label: {
                            Label("Import OPML", systemImage: "square.and.arrow.down")
                        }

                        Button { exportOPML() } label: {
                            Label("Copy OPML (clipboard)", systemImage: "doc.on.doc")
                        }

                        Toggle("Refresh after OPML import", isOn: $refreshAfterOPMLImport)

                        Divider()

                        Button(role: .destructive) { disableAllSources() } label: {
                            Label("Disable all sources", systemImage: "pause.circle")
                        }
                        .disabled(enabledSources.isEmpty)

                        Button { enableAllSources() } label: {
                            Label("Enable all sources", systemImage: "play.circle")
                        }
                        .disabled(disabledSources.isEmpty)

                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Source actions")
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button { Task { await store.refreshAll(context: modelContext) } } label: {
                        if store.isRefreshing { ProgressView().controlSize(.small) }
                        else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(store.isRefreshing || enabledSources.isEmpty)
                    .accessibilityLabel("Refresh")
                }
            }
            .sheet(isPresented: $showAdd) {
                AddSourceWizardView()
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: importerTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    importOPML(from: url)
                case .failure(let error):
                    opmlError = error.localizedDescription
                    showOPMLError = true
                }
            }
            .alert("OPML Import", isPresented: $showOPMLError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(opmlError ?? "Unknown error.")
            }
            .confirmationDialog("Delete source?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("Delete Source", role: .destructive) {
                    if let s = pendingDelete { deleteSource(s, deleteHeadlines: false) }
                }

                if let s = pendingDelete {
                    Button("Delete Source + \(counts[s.id] ?? 0) headlines", role: .destructive) {
                        deleteSource(s, deleteHeadlines: true)
                    }
                }

                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: {
                Text("Deleting the source removes it from refresh. You can optionally delete its stored headlines too.")
            }
    }

    // MARK: - Derived collections

    private var enabledSources: [FeedSource] { sources.filter { $0.enabled } }
    private var disabledSources: [FeedSource] { sources.filter { !$0.enabled } }

    private var headlineCounts: [UUID: Int] {
        var counts: [UUID: Int] = [:]
        counts.reserveCapacity(min(sources.count, 256))
        for h in headlines {
            counts[h.sourceID, default: 0] += 1
        }
        return counts
    }

    private func filtered(_ list: [FeedSource]) -> [FeedSource] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return list.filter { src in
            if problemsOnly {
                let h = store.health(for: src.id)
                if !isProblem(h) { return false }
            }

            guard !q.isEmpty else { return true }
            return src.name.lowercased().contains(q)
            || src.feedURL.lowercased().contains(q)
            || src.homepageURL.lowercased().contains(q)
        }
    }

    private func isProblem(_ health: StacksStore.SourceHealthState) -> Bool {
        if health.consecutiveFailures > 0 { return true }
        if let next = health.nextEligibleAt, next > Date() { return true }
        if let ok = health.lastSuccessAt, Date().timeIntervalSince(ok) > 48 * 3600 { return true }
        return false
    }

    private var importerTypes: [UTType] {
        var types: [UTType] = [.xml]
        if let opml = UTType(filenameExtension: "opml") { types.insert(opml, at: 0) }
        return types
    }

    // MARK: - Summary

    private var summarySection: some View {
        Section {
            HStack {
                Label("Sources", systemImage: "dot.radiowaves.left.and.right")
                Spacer()
                Text("\(sources.count)").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            HStack {
                Label("Enabled", systemImage: "play.circle")
                Spacer()
                Text("\(enabledSources.count)").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            HStack {
                Label("Headlines", systemImage: "newspaper")
                Spacer()
                Text("\(headlines.count)").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            HStack {
                Label("Last refresh", systemImage: "clock")
                Spacer()
                if let last = store.lastRefreshAt {
                    Text(last.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                } else {
                    Text("—").foregroundStyle(.secondary)
                        .accessibilityLabel("Never")
                }
            }
            .accessibilityElement(children: .combine)

            if let msg = store.lastRefreshSummary {
                Text(msg).font(.caption).foregroundStyle(.secondary)
            }
            if let err = store.lastRefreshError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(A11yColor.warning)
            }

            HStack(spacing: 10) {
                Button { showAdd = true } label: {
                    Label("Add a source", systemImage: "plus.circle.fill")
                }

                Spacer()

                Button { Task { await store.refreshAll(context: modelContext) } } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(store.isRefreshing || enabledSources.isEmpty)
            }
        }
    }

    // MARK: - Bulk actions

    private func disableAllSources() {
        for s in enabledSources { s.enabled = false }
        try? modelContext.save()
        store.showToast(.info, "All sources disabled.")
    }

    private func enableAllSources() {
        for s in disabledSources {
            s.enabled = true
            s.cooldownUntil = nil
        }
        try? modelContext.save()
        store.showToast(.success, "All sources enabled.")
    }

    // MARK: - Delete (safe with @Query)

    private func deleteSource(_ src: FeedSource, deleteHeadlines: Bool) {
        defer { pendingDelete = nil }

        if deleteHeadlines {
            // Avoid deleting while iterating a live @Query result.
            let toDelete = headlines.filter { $0.sourceID == src.id }
            for h in toDelete { modelContext.delete(h) }
        }

        modelContext.delete(src)
        try? modelContext.save()
        store.showToast(.success, deleteHeadlines ? "Source + headlines deleted." : "Source deleted.")
    }

    // MARK: - OPML

    private func exportOPML() {
        let opml = OPMLCodec.export(sources: sources)
        #if canImport(UIKit)
        UIPasteboard.general.string = opml
        store.showToast(.success, "OPML copied to clipboard.")
        #else
        store.showToast(.success, "OPML generated (clipboard not available).")
        #endif
    }

    private func importOPML(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let outlines = try OPMLCodec.importOutlines(data: data)

            if outlines.isEmpty {
                opmlError = "No feeds found in OPML."
                showOPMLError = true
                return
            }

            let existing = Set(sources.compactMap { URLTools.normalize($0.feedURL)?.lowercased() })

            var added = 0
            for o in outlines {
                guard let feed = URLTools.normalize(o.xmlURL)?.lowercased() else { continue }
                if existing.contains(feed) { continue }

                let src = FeedSource(
                    name: o.title.isEmpty ? feed : o.title,
                    homepageURL: o.htmlURL ?? feed,
                    feedURL: feed,
                    type: o.inferredType,
                    enabled: o.enabled ?? true,
                    defaultRegion: o.region ?? .national
                )
                modelContext.insert(src)
                added += 1
            }

            try modelContext.save()
            store.showToast(.success, "Imported \(added) source(s).")

            if refreshAfterOPMLImport, added > 0 {
                Task { await store.refreshAll(context: modelContext) }
            }

        } catch {
            opmlError = error.localizedDescription
            showOPMLError = true
        }
    }
}

// MARK: - Row

private struct SourceRowView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: StacksStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let source: FeedSource
    let totalCount: Int
    let health: StacksStore.SourceHealthState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AdaptiveStack(horizontalAlignment: .center, spacing: 10) {
                HStack(spacing: 10) {
                    SourceDots(names: [source.name], maxVisible: 1)
                    Text(source.name)
                        .font(.headline)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }

                Spacer(minLength: 8)

                HealthPill(health: health)
            }

            Text(source.feedURL)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)

            HStack(spacing: 8) {
                Text(source.defaultRegion.displayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text("•").font(.caption2).foregroundStyle(.secondary)

                Text(source.type.rawValue.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text("•").font(.caption2).foregroundStyle(.secondary)

                Text("\(totalCount) headlines")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                if let next = health.nextEligibleAt, next > Date() {
                    Text("backoff")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(A11yColor.warning)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Copy feed URL") { copyText(source.feedURL) }
        .accessibilityAction(named: "Reset health and backoff") { resetHealth() }
        .contextMenu {
            if let feed = URL(string: source.feedURL) {
                Button { openURL(feed) } label: {
                    Label("Open feed URL", systemImage: "safari")
                }
            }
            if let home = URL(string: source.homepageURL) {
                Button { openURL(home) } label: {
                    Label("Open homepage", systemImage: "house")
                }
            }

            Divider()

            Button { copyText(source.feedURL) } label: {
                Label("Copy feed URL", systemImage: "doc.on.doc")
            }

            Button { copyText(source.homepageURL) } label: {
                Label("Copy homepage URL", systemImage: "doc.on.doc")
            }

            Divider()

            Button(role: .destructive) { resetHealth() } label: {
                Label("Reset health/backoff", systemImage: "bolt.slash")
            }
        }
    }

    private func copyText(_ s: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = s
        #endif
        store.showToast(.success, "Copied.")
    }

    private func resetHealth() {
        source.consecutiveFailures = 0
        source.cooldownUntil = nil
        source.lastFetchSuccess = nil
        source.lastHTTPStatus = nil
        source.lastErrorMessage = nil
        try? modelContext.save()
        store.showToast(.success, "Health reset.")
    }
}

private struct HealthPill: View {
    let health: StacksStore.SourceHealthState

    var body: some View {
        let state = status()
        StatusBadge(text: LocalizedStringKey(state.label), systemImage: state.icon, tint: state.color)
            .accessibilityLabel("Health: \(state.label)")
    }

    // Icon + word + color, so status never depends on color alone.
    private func status() -> (label: String, icon: String, color: Color) {
        if health.consecutiveFailures >= 3 { return ("Down", "xmark.octagon.fill", A11yColor.danger) }
        if health.consecutiveFailures > 0 { return ("Flaky", "exclamationmark.triangle.fill", A11yColor.warning) }
        if let next = health.nextEligibleAt, next > Date() { return ("Backoff", "clock.badge.exclamationmark", A11yColor.warning) }
        if let ok = health.lastSuccessAt {
            let age = Date().timeIntervalSince(ok)
            if age > 48 * 3600 { return ("Stale", "hourglass", .secondary) }
            return ("OK", "checkmark.circle.fill", A11yColor.success)
        }
        return ("Unknown", "questionmark.circle", .secondary)
    }
}

// MARK: - Detail (predicate macro-safe)

private struct SourceCoverageDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: StacksStore

    let source: FeedSource

    @Query private var headlines: [Headline]
    @State private var showEditor = false

    init(source: FeedSource) {
        self.source = source

        // Capture UUID VALUE to avoid predicate macro “KeyPath == KeyPath” issue.
        let sid: UUID = source.id

        _headlines = Query(
            filter: #Predicate<Headline> { h in
                h.sourceID == sid
            },
            sort: \.fetchedAt,
            order: .reverse
        )
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Region", value: source.defaultRegion.displayName)
                LabeledContent("Type", value: source.type.displayName)
                LabeledContent("Homepage", value: source.homepageURL)
                LabeledContent("Feed", value: source.feedURL)
            }

            Section("Recent headlines") {
                if headlines.isEmpty {
                    ContentUnavailableView("No headlines yet", systemImage: "newspaper")
                } else {
                    ForEach(headlines.prefix(120)) { h in
                        NavigationLink {
                            ReaderView(headline: h)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(h.title).font(.headline)
                                HStack(spacing: 8) {
                                    Text(h.domain).font(.caption).foregroundStyle(.secondary)
                                    Text("•").font(.caption).foregroundStyle(.secondary)
                                    Text((h.publishedAt ?? h.fetchedAt).formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .stacksFormBackground()
            .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        Task { await store.refreshSource(context: modelContext, sourceID: source.id) }
                    } label: {
                        Label("Refresh source", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.isRefreshing || !source.enabled)

                    Button {
                        showEditor = true
                    } label: {
                        Label("Edit source", systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Source actions")
            }
        }
        .sheet(isPresented: $showEditor) {
            SourceEditorView(source: source)
        }
    }
}

private struct SourceEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: StacksStore

    @Query(sort: \FeedSource.name, order: .forward) private var allSources: [FeedSource]

    let source: FeedSource

    @State private var name: String
    @State private var homepageURL: String
    @State private var feedURL: String
    @State private var type: SourceType
    @State private var region: Region
    @State private var enabled: Bool

    init(source: FeedSource) {
        self.source = source
        _name = State(initialValue: source.name)
        _homepageURL = State(initialValue: source.homepageURL)
        _feedURL = State(initialValue: source.feedURL)
        _type = State(initialValue: source.type)
        _region = State(initialValue: source.defaultRegion)
        _enabled = State(initialValue: source.enabled)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Source info") {
                    TextField("Name", text: $name)

                    TextField("Feed URL", text: $feedURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .textContentType(.URL)

                    TextField("Homepage URL", text: $homepageURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .textContentType(.URL)

                    Picker("Type", selection: $type) {
                        ForEach(SourceType.selectable) { sourceType in
                            Text(sourceType.displayName).tag(sourceType)
                        }
                    }

                    Picker("Region", selection: $region) {
                        ForEach(Region.allCases) { sourceRegion in
                            Text(sourceRegion.displayName).tag(sourceRegion)
                        }
                    }

                    Toggle("Enabled", isOn: $enabled)
                }

                if hasDuplicateFeed {
                    Section {
                        Label("Another source already uses this feed URL.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(A11yColor.warning)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        resetHealth()
                    } label: {
                        Label("Reset health and backoff", systemImage: "bolt.slash")
                    }
                }
            }
            .stacksFormBackground()
            .navigationTitle("Edit Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        URLTools.normalize(feedURL) != nil &&
        !hasDuplicateFeed
    }

    private var hasDuplicateFeed: Bool {
        guard let key = feedDedupeKey(feedURL) else { return false }
        return allSources.contains { other in
            other.id != source.id && feedDedupeKey(other.feedURL) == key
        }
    }

    private func feedDedupeKey(_ candidate: String) -> String? {
        guard let normalized = URLTools.normalize(candidate) else { return nil }
        return normalized.lowercased()
    }

    private func save() {
        guard canSave else { return }

        source.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        source.feedURL = URLTools.normalize(feedURL) ?? feedURL
        source.homepageURL = URLTools.normalize(homepageURL) ?? homepageURL
        source.type = type
        source.defaultRegion = region
        source.enabled = enabled
        if enabled { source.cooldownUntil = nil }

        try? modelContext.save()
        store.showToast(.success, "Source updated.")
        dismiss()
    }

    private func resetHealth() {
        source.consecutiveFailures = 0
        source.cooldownUntil = nil
        source.lastFetchSuccess = nil
        source.lastHTTPStatus = nil
        source.lastErrorMessage = nil
        try? modelContext.save()
        store.setHealth(StacksStore.SourceHealthState(), for: source.id)
        store.showToast(.success, "Health reset.")
    }
}

// MARK: - OPML

private enum OPMLCodec {

    struct Outline: Hashable, Sendable {
        let title: String
        let xmlURL: String
        let htmlURL: String?

        // SignalDeck extensions (safe to ignore by other apps)
        let regionRaw: String?
        let enabledRaw: String?

        var inferredType: SourceType {
            let s = xmlURL.lowercased()
            if s.contains("atom") { return .atom }
            if s.contains("rss") { return .rss }
            if s.hasSuffix(".atom") { return .atom }
            return .rss
        }

        var region: Region? {
            guard let r = regionRaw?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty else { return nil }
            return Region(rawValue: r)
        }

        var enabled: Bool? {
            guard let e = enabledRaw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !e.isEmpty else { return nil }
            if e == "true" || e == "1" || e == "yes" { return true }
            if e == "false" || e == "0" || e == "no" { return false }
            return nil
        }
    }

    static func export(sources: [FeedSource]) -> String {
        let date = Date().formatted(date: .numeric, time: .shortened)
        var out = ""
        out += #"<?xml version="1.0" encoding="UTF-8"?>"# + "\n"
        out += #"<opml version="2.0">"# + "\n"
        out += "  <head>\n"
        out += "    <title>SignalDeck Sources</title>\n"
        out += "    <dateCreated>\(escape(date))</dateCreated>\n"
        out += "  </head>\n"
        out += "  <body>\n"
        for s in sources.sorted(by: { $0.name.lowercased() < $1.name.lowercased() }) {
            let title = escape(s.name)
            let xmlUrl = escape(URLTools.normalize(s.feedURL) ?? s.feedURL)
            let htmlUrl = escape(URLTools.normalize(s.homepageURL) ?? s.homepageURL)

            let region = escape(s.defaultRegion.rawValue)
            let enabled = s.enabled ? "true" : "false"
            let type = escape(s.type.rawValue)

            out += #"    <outline text="\#(title)" title="\#(title)" type="\#(type)" xmlUrl="\#(xmlUrl)" htmlUrl="\#(htmlUrl)" sdRegion="\#(region)" sdEnabled="\#(enabled)"/>"# + "\n"
        }
        out += "  </body>\n"
        out += "</opml>\n"
        return out
    }

    static func importOutlines(data: Data) throws -> [Outline] {
        let p = OPMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = p
        guard parser.parse() else {
            throw NSError(domain: "OPML", code: 1, userInfo: [
                NSLocalizedDescriptionKey: parser.parserError?.localizedDescription ?? "OPML parse failed"
            ])
        }
        return p.outlines
    }

    private static func escape(_ s: String) -> String {
        s
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private final class OPMLParser: NSObject, XMLParserDelegate {
        fileprivate var outlines: [Outline] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
            guard elementName.lowercased() == "outline" else { return }
            guard let xml = attributeDict["xmlUrl"] ?? attributeDict["xmlurl"] else { return }

            let title = attributeDict["title"] ?? attributeDict["text"] ?? "Feed"
            let html = attributeDict["htmlUrl"] ?? attributeDict["htmlurl"]

            let region = attributeDict["sdRegion"] ?? attributeDict["sdregion"]
            let enabled = attributeDict["sdEnabled"] ?? attributeDict["sdenabled"]

            outlines.append(
                Outline(
                    title: title,
                    xmlURL: xml,
                    htmlURL: html,
                    regionRaw: region,
                    enabledRaw: enabled
                )
            )
        }
    }
}
