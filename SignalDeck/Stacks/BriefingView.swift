//
//  BriefingView.swift
//  SignalDeck
//
//  Lightweight “shareable briefing” builder.
//  - Uses local filters (does NOT mutate Home’s store settings)
//  - Mirrors HomeView scope behavior (incl. National slice enable)
//  - Dedupe by canonical URL + title/domain fallback
//  - Tokenized AND-search
//  - Deterministic local scoring (unread/saved + keyword boosts)
//
//  Swift 6 • iOS 17+
//

import Foundation
import SwiftUI
import Observation
import SwiftData

struct BriefingView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: StacksStore
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettingsStore.self) private var appSettings
    @StateObject private var speech = SpeechReader()

    @Query(sort: \Headline.fetchedAt, order: .reverse) private var allHeadlines: [Headline]

    @AppStorage("sd_enable_national_slice") private var enableNationalSlicePref: Bool = false
    @AppStorage("sd_priority_keywords") private var priorityKeywordsPref: String = ""
    @AppStorage("sd_muted_keywords") private var mutedKeywordsPref: String = ""

    // Local (briefing-only) filters
    @State private var scope: RegionScope = .newEngland
    @State private var includeNational: Bool = false
    @State private var unreadOnly: Bool = false
    @State private var savedOnly: Bool = false
    @State private var searchText: String = ""

    @State private var maxStories: Int = 12
    @State private var briefingText: String = ""
    @State private var isBuilding: Bool = false

    @State private var showShare: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Briefing filters") {
                    Picker("Scope", selection: $scope) {
                        Text(RegionScope.longIsland.title).tag(RegionScope.longIsland)
                        Text(RegionScope.newEngland.title).tag(RegionScope.newEngland)
                        Text(RegionScope.nationalSlice.title).tag(RegionScope.nationalSlice)
                        Text(RegionScope.all.title).tag(RegionScope.all)
                    }
                    .pickerStyle(.menu)
                    .onChange(of: scope) { _, newValue in
                        if newValue == .nationalSlice, !includeNational {
                            scope = .newEngland
                        }
                    }

                    Toggle("Include National stories", isOn: $includeNational)
                        .onChange(of: includeNational) { _, newValue in
                            if !newValue, scope == .nationalSlice {
                                scope = .newEngland
                            }
                        }

                    Toggle("Unread only", isOn: $unreadOnly)
                    Toggle("Saved only", isOn: $savedOnly)

                    TextField("Search (optional)", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Stepper("Max stories: \(maxStories)", value: $maxStories, in: 6...40, step: 2)
                }

                Section("Generate") {
                    Button { Task { await buildBriefing() } } label: {
                        if isBuilding {
                            HStack(spacing: 10) { ProgressView(); Text("Building…") }
                        } else {
                            Label("Build Briefing", systemImage: "text.append")
                        }
                    }
                    .disabled(isBuilding)

                    Button { copyToClipboard() } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .disabled(briefingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button { showShare = true } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .disabled(briefingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button { speech.toggle(spokenBriefing) } label: {
                        Label(speech.isSpeaking ? "Stop listening" : "Listen",
                              systemImage: speech.isSpeaking ? "speaker.slash" : "speaker.wave.2")
                    }
                    .disabled(briefingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityHint("Reads the briefing aloud")
                }

                Section("Preview") {
                    if briefingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ContentUnavailableView(
                            "No briefing yet",
                            systemImage: "text.badge.plus",
                            description: Text("Tap “Build Briefing” to generate a shareable summary.")
                        )
                    } else {
                        TextEditor(text: $briefingText)
                            .frame(minHeight: 260)
                            .font(.callout)
                            .accessibilityLabel("Briefing text")
                    }
                }
            }
            .navigationTitle("Briefing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showShare) {
                ShareSheet(items: [briefingText])
            }
            .onDisappear { speech.stop() }
            .onAppear {
                // Seed from current store/prefs (but keep local)
                scope = store.scope
                includeNational = enableNationalSlicePref
                unreadOnly = store.unreadOnly
                savedOnly = store.savedOnly
                searchText = store.searchText

                if !includeNational, scope == .nationalSlice {
                    scope = .newEngland
                }
            }
        }
    }

    private var effectiveScope: RegionScope {
        if !includeNational, scope == .nationalSlice { return .newEngland }
        return scope
    }

    // MARK: - Build

    private func buildBriefing() async {
        guard !isBuilding else { return }
        isBuilding = true
        defer { isBuilding = false }

        let rows = filteredHeadlines(limit: 1200)
        let stacks = StackEngine.buildStacks(from: rows, score: { briefingScore($0) })
        let topStacks = Array(stacks.prefix(maxStories))

        var lines: [String] = []
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short

        lines.append("SignalDeck Briefing — \(effectiveScope.title)")
        lines.append(df.string(from: Date()))
        lines.append("")

        if topStacks.isEmpty {
            lines.append("No stories matched your filters.")
            briefingText = lines.joined(separator: "\n")
            store.showToast(.info, "No matches.")
            return
        }

        lines.append("Top \(topStacks.count) stories:")
        for (idx, s) in topStacks.enumerated() {
            let top = s.top

            let title = top.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let src = top.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
            let region = s.region.displayName

            let u = upgradeToHTTPSIfPossible(canonicalizeURLString(top.url))
            let domain = URLTools.domain(from: u)

            lines.append("\(idx + 1). \(title)")
            lines.append("   \(src) • \(region) • \(domain.isEmpty ? top.domain : domain)")
            lines.append("   \(u)")

            let others = s.items
                .dropFirst()
                .prefix(3)
                .map { $0.sourceName }
            if !others.isEmpty {
                lines.append("   Also: " + others.joined(separator: " • "))
            }

            lines.append("")
        }

        let noted = rows.compactMap { h -> String? in
            guard let note = h.note?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !note.isEmpty else { return nil }
            let u = upgradeToHTTPSIfPossible(canonicalizeURLString(h.url))
            return "• \(h.title)\n  Note: \(note)\n  \(u)"
        }
        if !noted.isEmpty {
            lines.append("Notes:")
            lines.append(contentsOf: noted.prefix(8))
            lines.append("")
        }

        lines.append("Headlines and links only. Read each full story on the publisher's own site.")

        briefingText = lines.joined(separator: "\n")
        store.showToast(.success, "Briefing built.")
    }

    /// Spoken version: drops raw URLs, which are unpleasant to hear.
    private var spokenBriefing: String {
        briefingText
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("http") }
            .joined(separator: "\n")
    }

    private func filteredHeadlines(limit: Int) -> [Headline] {
        var rows = Array(allHeadlines.prefix(limit))

        // Prefer publish time if present
        rows.sort { ($0.publishedAt ?? $0.fetchedAt) > ($1.publishedAt ?? $1.fetchedAt) }

        // Scope logic mirrors HomeView
        rows = rows.filter { h in
            switch effectiveScope {
            case .longIsland:
                return h.sourceRegion == .longIsland
            case .newEngland:
                return h.sourceRegion.isNewEngland
            case .nationalSlice:
                return includeNational && h.sourceRegion == .national
            case .all:
                if !includeNational { return h.sourceRegion != .national }
                return true
            }
        }

        // Dedupe early
        rows = dedupe(rows)

        if unreadOnly { rows = rows.filter { !$0.isRead } }
        if savedOnly { rows = rows.filter { $0.isSaved } }

        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            let tokens = q.split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { !$0.isEmpty }
            if !tokens.isEmpty {
                rows = rows.filter { h in
                    let blob = (h.title + " " + (h.summary ?? "") + " " + h.sourceName).lowercased()
                    return tokens.allSatisfy { blob.contains($0) }
                }
            }
        }

        return rows
    }

    private func dedupe(_ rows: [Headline]) -> [Headline] {
        var seenURL = Set<String>()
        var seenTitleDomain = Set<String>()
        var out: [Headline] = []
        out.reserveCapacity(rows.count)

        for h in rows {
            let u = canonicalizeURLString(h.url).lowercased()
            if !u.isEmpty {
                if seenURL.contains(u) { continue }
                seenURL.insert(u)
            }

            let td = normalizeTitle(h.title) + "|" + h.domain.lowercased()
            if seenTitleDomain.contains(td) { continue }
            seenTitleDomain.insert(td)

            out.append(h)
        }
        return out
    }

    // MARK: - Scoring

    private func briefingScore(_ h: Headline) -> Double {
        let now = Date()
        let age = now.timeIntervalSince(h.publishedAt ?? h.fetchedAt)
        let ageMinutes = max(0, age / 60.0)

        var score = max(0, 10_000 - ageMinutes)

        if !h.isRead { score += 400 }
        if h.isSaved { score += 600 }

        let p = parsedKeywords(priorityKeywordsPref)
        let m = parsedKeywords(mutedKeywordsPref)

        if !p.isEmpty || !m.isEmpty {
            let blob = (h.title + " " + (h.summary ?? "")).lowercased()
            score += Double(p.filter { blob.contains($0) }.count) * 250
            score -= Double(m.filter { blob.contains($0) }.count) * 250
        }

        return score
    }

    private func parsedKeywords(_ raw: String) -> [String] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }

    // MARK: - URL hygiene

    private func canonicalizeURLString(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var comps = URLComponents(string: trimmed) else { return trimmed }
        comps.fragment = nil
        if let items = comps.queryItems, !items.isEmpty {
            let filtered = items.filter { item in
                let k = item.name.lowercased()
                if k.hasPrefix("utm_") { return false }
                if k == "fbclid" { return false }
                if k == "gclid" { return false }
                if k == "mc_cid" || k == "mc_eid" { return false }
                if k == "cmp" || k == "cmpid" { return false }
                if k == "ref" || k == "ref_src" { return false }
                return true
            }
            comps.queryItems = filtered.isEmpty ? nil : filtered
        }
        return comps.url?.absoluteString ?? trimmed
    }

    private func upgradeToHTTPSIfPossible(_ raw: String) -> String {
        guard var comps = URLComponents(string: raw) else { return raw }
        if (comps.scheme ?? "").lowercased() == "http" {
            comps.scheme = "https"
            return comps.url?.absoluteString ?? raw
        }
        return raw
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

    // MARK: - Copy / Share

    private func copyToClipboard() {
        #if canImport(UIKit)
        UIPasteboard.general.string = briefingText
        store.showToast(.success, "Copied.")
        #else
        store.showToast(.info, "Copy not available on this platform.")
        #endif
    }
}

#if canImport(UIKit)
import UIKit

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#else
struct ShareSheet: View {
    let items: [Any]
    var body: some View { EmptyView() }
}
#endif
