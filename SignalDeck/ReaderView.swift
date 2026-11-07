//
//  ReaderView.swift
//  SignalDeck
//
//  Web reader with per-article JavaScript toggle + per-domain defaults.
//
//  Fixes:
//  - Prevents WKWebView reload loop flicker when a load fails (ATS/http, offline, etc.)
//  - Upgrades http -> https automatically when possible (avoids ATS failures)
//  - Provides a clean in-app error overlay with Retry + Open in Safari
//
//  Swift 6 • iOS 17+
//

import SwiftUI
import SwiftData
import WebKit

#if canImport(UIKit)
import UIKit
#endif

@MainActor
struct ReaderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SignalDeckStore
    @Environment(\.modelContext) private var modelContext

    let headline: Headline

    @AppStorage("sd_default_javascript") private var defaultJavaScript: Bool = false

    @State private var articleJSOverride: Bool? = nil
    @State private var reloadID: UUID = UUID()
    @State private var domainRule: DomainRuleStore.Rule = .init()

    @State private var loadState: WebReader.LoadState = .idle
    @State private var showArticleListen = false

    var body: some View {
        let normalized = (URLTools.normalize(headline.url) ?? headline.url).trimmingCharacters(in: .whitespacesAndNewlines)
        let secured = Self.forceHTTPSIfHTTP(normalized)
        let url = URL(string: secured)
        let domain = URLTools.domain(from: secured)
        let wasUpgraded = Self.wasUpgradedToHTTPS(original: normalized, secured: secured)

        VStack(spacing: 0) {
            header(domain: domain, securedURL: secured)

            Divider()

            if let url {
                ZStack {
                    WebReader(
                        url: url,
                        javaScriptEnabled: effectiveJavaScript,
                        onState: { st in
                            // Avoid "Modifying state during view update" warnings from UIKit callbacks.
                            Task { @MainActor in
                                self.loadState = st
                            }
                        }
                    )
                    .id(reloadID)
                    .ignoresSafeArea(edges: .bottom)

                    if case .failed(let message) = loadState {
                        errorOverlay(
                            message: message,
                            urlString: secured,
                            originalURLString: normalized,
                            wasUpgraded: wasUpgraded
                        )
                            .padding(16)
                    }
                }
            } else {
                ContentUnavailableView("Bad URL", systemImage: "link.badge.plus", description: Text(secured))
                    .padding()
            }
        }
        // Clearly separated footer placement; the article remains scrollable above it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NativeAdCardView()
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .background(.bar)
        }
        .navigationTitle(headline.sourceName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showArticleListen = true
                } label: {
                    Image(systemName: "waveform")
                }
                .accessibilityLabel("Listen to article")
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Section("JavaScript") {
                        Toggle(isOn: Binding(
                            get: { self.effectiveJavaScript },
                            set: { newValue in
                                self.articleJSOverride = newValue
                                self.reloadID = UUID() // rebuild WKWebView with new JS setting
                            }
                        )) {
                            Text("Enable for this article")
                        }

                        if !domain.isEmpty {
                            Button {
                                DomainRuleStore.shared.setJavaScript(true, forDomain: domain)
                                domainRule = DomainRuleStore.shared.rule(forDomain: domain)
                                articleJSOverride = nil
                                reloadID = UUID()
                                store.showToast(.success, "JS enabled for \(domain)")
                            } label: {
                                Label("Always enable for \(domain)", systemImage: "checkmark.seal")
                            }

                            Button {
                                DomainRuleStore.shared.setJavaScript(false, forDomain: domain)
                                domainRule = DomainRuleStore.shared.rule(forDomain: domain)
                                articleJSOverride = nil
                                reloadID = UUID()
                                store.showToast(.success, "JS disabled for \(domain)")
                            } label: {
                                Label("Always disable for \(domain)", systemImage: "nosign")
                            }

                            if domainRule.hasAnyRule {
                                Button(role: .destructive) {
                                    DomainRuleStore.shared.clearRules(forDomain: domain)
                                    domainRule = DomainRuleStore.shared.rule(forDomain: domain)
                                    articleJSOverride = nil
                                    reloadID = UUID()
                                    store.showToast(.info, "Domain rules cleared")
                                } label: {
                                    Label("Clear domain rules", systemImage: "trash")
                                }
                            }
                        }

                        if articleJSOverride != nil {
                            Button {
                                articleJSOverride = nil
                                reloadID = UUID()
                            } label: {
                                Label("Reset for this article", systemImage: "arrow.uturn.backward")
                            }
                        }
                    }

                    Divider()

                    Section("Reading") {
                        Button {
                            openInSafari(urlString: secured)
                        } label: {
                            Label("Open in Safari", systemImage: "safari")
                        }
                        .disabled(url == nil)

                        Button {
                            copyLink(secured)
                        } label: {
                            Label("Copy link", systemImage: "doc.on.doc")
                        }
                    }

                    Divider()

                    Section("This headline") {
                        Button { toggleSaved() } label: {
                            Label(headline.isSaved ? "Unsave" : "Save",
                                  systemImage: headline.isSaved ? "bookmark.fill" : "bookmark")
                        }

                        Button { markRead() } label: {
                            Label(headline.isRead ? "Mark unread" : "Mark read",
                                  systemImage: headline.isRead ? "circle" : "checkmark.circle")
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
        }
        .sheet(isPresented: $showArticleListen) {
            NavigationStack {
                ArticleListenView(headline: headline)
            }
        }
        .onAppear {
            if !headline.isRead {
                headline.isRead = true
                try? modelContext.save()
            }
            if !domain.isEmpty {
                domainRule = DomainRuleStore.shared.rule(forDomain: domain)
            }
        }
        .onChange(of: defaultJavaScript) { _, _ in
            if articleJSOverride == nil && domainRule.javaScriptEnabled == nil {
                reloadID = UUID()
            }
        }
        .onChange(of: headline.url) { _, _ in
            // if the headline changes while this view is on-screen, reset the webview
            loadState = .idle
            reloadID = UUID()
            articleJSOverride = nil
            let next = URLTools.domain(from: normalized)
            if !next.isEmpty {
                domainRule = DomainRuleStore.shared.rule(forDomain: next)
            } else {
                domainRule = .init()
            }
        }
    }

    // MARK: - JavaScript rules

    private var effectiveJavaScript: Bool {
        if let v = articleJSOverride { return v }
        if let v = domainRule.javaScriptEnabled { return v }
        return defaultJavaScript
    }

    // MARK: - UI

    private func header(domain: String, securedURL: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(headline.title)
                .font(.headline)
                .lineLimit(3)

            if let summary = headline.summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
            }

            HStack(spacing: 8) {
                if !domain.isEmpty {
                    Text(domain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("•").font(.caption).foregroundStyle(.secondary)

                let d = headline.publishedAt ?? headline.fetchedAt
                Text(d.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                if domainRule.hasAnyRule {
                    Text("domain rules")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.secondary)
                }

                if effectiveJavaScript {
                    Text("JS")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.secondary)
                }

                // subtle hint if we upgraded http -> https
                if Self.wasUpgradedToHTTPS(original: headline.url, secured: securedURL) {
                    Text("https")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private func errorOverlay(
        message: String,
        urlString: String,
        originalURLString: String,
        wasUpgraded: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                Text("Couldn’t load")
                    .font(.headline.weight(.semibold))
                Spacer()
            }

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(nil)

            HStack(spacing: 10) {
                Button {
                    // retry by rebuilding WKWebView
                    loadState = .idle
                    reloadID = UUID()
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    openInSafari(urlString: urlString)
                } label: {
                    Label("Open in Safari", systemImage: "safari")
                }
                .buttonStyle(.bordered)

                if wasUpgraded, originalURLString != urlString {
                    Button {
                        openInSafari(urlString: originalURLString)
                    } label: {
                        Label("Open original link", systemImage: "link")
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    copyLink(urlString)
                } label: {
                    Label("Copy link", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Actions

    private func toggleSaved() {
        headline.isSaved.toggle()
        try? modelContext.save()
    }

    private func markRead() {
        headline.isRead.toggle()
        try? modelContext.save()
    }

    private func copyLink(_ s: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = s
        store.showToast(.success, "Link copied.")
        #endif
    }

    private func openInSafari(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        #if canImport(UIKit)
        UIApplication.shared.open(url)
        #endif
    }

    // MARK: - HTTPS helpers (ATS)

    private static func forceHTTPSIfHTTP(_ s: String) -> String {
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), scheme == "http" else { return s }
        var comps = URLComponents(url: u, resolvingAgainstBaseURL: false)
        comps?.scheme = "https"
        return comps?.string ?? s
    }

    private static func wasUpgradedToHTTPS(original: String, secured: String) -> Bool {
        let o = (URLTools.normalize(original) ?? original).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: o), u.scheme?.lowercased() == "http" else { return false }
        return secured.lowercased().hasPrefix("https://")
    }
}

// MARK: - WebReader

private struct WebReader: UIViewRepresentable {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    let url: URL
    let javaScriptEnabled: Bool
    let onState: (LoadState) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = javaScriptEnabled

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.navigationDelegate = context.coordinator

        context.coordinator.lastRequestedURL = url
        onState(.loading)
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // ✅ Key fix: only request a new load when the requested URL actually changes.
        // Never “retry” just because webView.url is nil (that causes flicker loops on failures).
        if context.coordinator.lastRequestedURL != url {
            context.coordinator.lastRequestedURL = url
            onState(.loading)
            webView.load(URLRequest(url: url))
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onState: onState) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onState: (LoadState) -> Void
        var lastRequestedURL: URL?

        init(onState: @escaping (LoadState) -> Void) {
            self.onState = onState
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onState(.loading)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onState(.loaded)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onState(.failed(error.localizedDescription))
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onState(.failed(error.localizedDescription))
        }
    }
}

// MARK: - Domain rules

private final class DomainRuleStore {
    static let shared = DomainRuleStore()
    private let key = "sd_domain_rules_v1"

    struct Rule: Codable, Hashable, Sendable {
        var javaScriptEnabled: Bool? = nil
        var hasAnyRule: Bool { javaScriptEnabled != nil }
    }

    private init() {}

    func rule(forDomain domain: String) -> Rule {
        let d = domain.lowercased()
        guard !d.isEmpty else { return .init() }
        let all = load()
        return all[d] ?? .init()
    }

    func setJavaScript(_ enabled: Bool, forDomain domain: String) {
        let d = domain.lowercased()
        guard !d.isEmpty else { return }
        var all = load()
        var r = all[d] ?? .init()
        r.javaScriptEnabled = enabled
        all[d] = r
        save(all)
    }

    func clearRules(forDomain domain: String) {
        let d = domain.lowercased()
        guard !d.isEmpty else { return }
        var all = load()
        all.removeValue(forKey: d)
        save(all)
    }

    private func load() -> [String: Rule] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([String: Rule].self, from: data)) ?? [:]
    }

    private func save(_ dict: [String: Rule]) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
