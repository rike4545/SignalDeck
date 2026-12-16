//
//  AddSourceWizardView.swift
//  SignalDeck
//
//  Add sources with URL discovery + “Test feed” preview.
//  Compatible with DiscoveredFeedCandidate fields:
//  - feedURL, type, confidence, title, notes
//
//  Swift 6 • iOS 17+
//

import SwiftUI
import SwiftData

@MainActor
struct AddSourceWizardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SignalDeckStore

    @Query(sort: \FeedSource.name, order: .forward) private var existingSources: [FeedSource]

    @State private var step: Int = 1

    @State private var name: String = ""
    @State private var homepageURL: String = ""
    @State private var feedURL: String = ""
    @State private var type: SourceType = .rss
    @State private var region: Region = .national
    @State private var enabled: Bool = true

    @State private var discovering: Bool = false
    @State private var discovered: [DiscoveredFeedCandidate] = []
    @State private var discoveryError: String?

    @State private var testing: Bool = false
    @State private var testResult: SourceFetchResult?
    @State private var testError: String?

    @State private var customFeedInput: String = ""
    @State private var customFeedError: String?

    @AppStorage("sd_sources_refresh_after_add") private var refreshAfterAdd: Bool = true

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ProgressView(value: Double(step), total: 2)
                    .padding(.horizontal)

                if step == 1 { step1 } else { step2 }

                Spacer(minLength: 0)

                HStack {
                    Button(step == 1 ? "Cancel" : "Back") {
                        if step == 1 { dismiss() }
                        else {
                            testResult = nil
                            testError = nil
                            step = 1
                        }
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button(step == 1 ? "Next" : "Add Source") {
                        if step == 1 { step = 2 }
                        else { addSource() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(step == 2 && !canAdd)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .padding(.top, 12)
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Step 1

    private var step1: some View {
        Form {
            Section("Custom RSS feed") {
                TextField("Feed URL", text: $customFeedInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .onChange(of: customFeedInput) {
                        customFeedError = nil
                    }

                HStack {
                    Button {
                        useCustomFeed()
                    } label: {
                        Label("Use feed URL", systemImage: "plus.circle.fill")
                    }
                    .disabled(normalizedCustomFeed == nil)

                    #if canImport(UIKit)
                    Button {
                        if let pasted = UIPasteboard.general.string {
                            customFeedInput = pasted
                        }
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                    }
                    #endif
                }

                if let customFeedError {
                    Text(customFeedError)
                        .foregroundStyle(.red)
                        .font(.caption)
                } else {
                    Text("Paste any RSS or Atom URL. SignalDeck will check for duplicates before adding it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Website") {
                TextField("Homepage URL (optional)", text: $homepageURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .textContentType(.URL)

                Button {
                    discoverFeeds()
                } label: {
                    if discovering {
                        HStack { ProgressView(); Text("Discovering…") }
                    } else {
                        Label("Discover feeds", systemImage: "magnifyingglass")
                    }
                }
                .disabled(discovering || homepageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let discoveryError {
                    Text(discoveryError)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            if !discovered.isEmpty {
                Section("Discovered feeds") {
                    ForEach(discovered, id: \.id) { cand in
                        Button {
                            apply(candidate: cand)
                            step = 2
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(cand.title.isEmpty ? cand.type.displayName : cand.title)
                                    .font(.headline)
                                    .lineLimit(2)
                                Text(cand.feedURL)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                if let notes = cand.notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(notes)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section {
                    Text("Tip: pick a discovered feed, then tap “Test feed” on the next step to verify it works.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Step 2

    private var step2: some View {
        Form {
            Section("Source info") {
                TextField("Name", text: $name)

                TextField("Feed URL", text: $feedURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .onChange(of: feedURL) {
                        testResult = nil
                        testError = nil
                    }

                TextField("Homepage URL", text: $homepageURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .textContentType(.URL)

                Picker("Type", selection: $type) {
                    ForEach(SourceType.allCases) { t in
                        Text(t.displayName).tag(t)
                    }
                }

                Picker("Region", selection: $region) {
                    ForEach(Region.allCases) { r in
                        Text(r.displayName).tag(r)
                    }
                }

                Toggle("Enabled", isOn: $enabled)

                Toggle("Refresh after adding", isOn: $refreshAfterAdd)
            }

            Section("Test") {
                Button {
                    testFeed()
                } label: {
                    if testing {
                        HStack { ProgressView(); Text("Testing…") }
                    } else {
                        Label("Test feed", systemImage: "checkmark.seal")
                    }
                }
                .disabled(testing || feedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if isDuplicateFeed(feedURL) {
                    Label("This feed is already in your sources.", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if let testError {
                    Text(testError)
                        .foregroundStyle(.red)
                        .font(.caption)
                }

                if let testResult {
                    let ok = testResult.healthUpdate.success
                    HStack {
                        Image(systemName: ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(ok ? .green : .red)
                        Text(ok ? "Looks good" : "Fetch failed")
                        Spacer()
                        if let code = testResult.healthUpdate.statusCode {
                            Text("HTTP \(code)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if ok {
                        if let detected = testResult.detectedType {
                            Text("Format: \(detected.displayName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text("\(testResult.items.count) headline(s) parsed.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if testResult.items.isEmpty {
                            Text("The feed loaded but had no items with a title and link. Check that this is the feed you meant.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        ForEach(testResult.items.prefix(5), id: \.url) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.caption).lineLimit(2)
                                Text(item.domain).font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    } else if let msg = testResult.healthUpdate.errorMessage {
                        Text(msg).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Text(type.helpText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var canAdd: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        URLTools.normalize(feedURL) != nil &&
        !isDuplicateFeed(feedURL)
    }

    private var normalizedCustomFeed: String? {
        URLTools.normalize(customFeedInput)
    }

    // MARK: - Actions

    private func useCustomFeed() {
        customFeedError = nil
        guard let normalized = normalizedCustomFeed else {
            customFeedError = "Enter a valid feed URL."
            return
        }

        if isDuplicateFeed(normalized) {
            customFeedError = "That feed is already added."
            return
        }

        feedURL = normalized
        type = inferredType(from: normalized)

        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            name = inferredName(from: normalized)
        }

        if homepageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            homepageURL = inferredHomepage(from: normalized)
        }

        testResult = nil
        testError = nil
        step = 2
    }

    private func apply(candidate: DiscoveredFeedCandidate) {
        self.name = candidate.title.isEmpty ? "New Source" : candidate.title
        self.feedURL = candidate.feedURL
        self.type = candidate.type
        testResult = nil
        testError = nil

        // Keep homepageURL as-is if user entered it; otherwise infer from feed URL.
        if homepageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let normalizedFeed = URLTools.normalize(candidate.feedURL),
               let u = URL(string: normalizedFeed) {
                var comps = URLComponents(url: u, resolvingAgainstBaseURL: false)
                comps?.query = nil
                comps?.fragment = nil
                // Use site root if possible
                if let host = comps?.host {
                    self.homepageURL = "https://\(host)"
                } else {
                    self.homepageURL = normalizedFeed
                }
            }
        }
    }

    private func discoverFeeds() {
        discoveryError = nil
        discovered = []
        discovering = true

        Task {
            defer { discovering = false }
            let input = homepageURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !input.isEmpty else { return }

            let cands = await FeedURLDiscoverer.discoverCandidates(homepageURL: input)

            await MainActor.run {
                self.discovered = cands
                if cands.isEmpty {
                    self.discoveryError = "No feeds found. You can still add one manually."
                }
            }
        }
    }

    private func testFeed() {
        testError = nil
        testResult = nil
        testing = true

        Task {
            defer { testing = false }

            let normalizedFeed = URLTools.normalize(feedURL) ?? feedURL
            let normalizedHome = URLTools.normalize(homepageURL) ?? homepageURL

            let res = await store.testSourceCandidate(
                name: name.isEmpty ? "Test Source" : name,
                homepageURL: normalizedHome,
                feedURL: normalizedFeed,
                type: type,
                region: region
            )

            await MainActor.run {
                self.testResult = res
                if !res.healthUpdate.success {
                    self.testError = res.healthUpdate.errorMessage ?? "Fetch failed."
                } else if let detected = res.detectedType, detected != self.type {
                    // The content says what it is, so follow it rather than the URL guess.
                    self.type = detected
                }
            }
        }
    }

    private func addSource() {
        let feed = URLTools.normalize(feedURL) ?? feedURL
        let home = URLTools.normalize(homepageURL) ?? homepageURL
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }

        if isDuplicateFeed(feed) {
            store.showToast(.warning, "That feed is already added.")
            return
        }

        let src = FeedSource(
            name: cleanName,
            homepageURL: home.isEmpty ? (URLTools.normalize(feed) ?? feed) : home,
            feedURL: feed,
            type: type,
            enabled: enabled,
            defaultRegion: region
        )

        modelContext.insert(src)
        try? modelContext.save()

        store.showToast(.success, "Added \(cleanName)")
        if refreshAfterAdd {
            let id = src.id
            Task { await store.refreshSource(context: modelContext, sourceID: id) }
        }
        dismiss()
    }

    private func isDuplicateFeed(_ candidate: String) -> Bool {
        guard let key = feedDedupeKey(candidate) else { return false }
        return existingSources.contains { feedDedupeKey($0.feedURL) == key }
    }

    private func feedDedupeKey(_ candidate: String) -> String? {
        guard let normalized = URLTools.normalize(candidate) else { return nil }
        return normalized.lowercased()
    }

    /// A guess from the URL only. "Test feed" checks the content and corrects it.
    private func inferredType(from urlString: String) -> SourceType {
        let lower = urlString.lowercased()
        if lower.hasSuffix(".json") { return .json }
        if lower.contains("atom") { return .atom }
        return .rss
    }

    private func inferredHomepage(from urlString: String) -> String {
        guard let normalized = URLTools.normalize(urlString),
              let url = URL(string: normalized),
              let host = url.host else {
            return urlString
        }
        return "https://\(host)"
    }

    private func inferredName(from urlString: String) -> String {
        guard let normalized = URLTools.normalize(urlString),
              let url = URL(string: normalized),
              let host = url.host else {
            return "Custom Feed"
        }
        let cleanHost = host.replacingOccurrences(of: "www.", with: "")
        return cleanHost
            .split(separator: ".")
            .first
            .map { String($0).capitalized }
            ?? cleanHost
    }
}
