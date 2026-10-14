//
//  SettingsView.swift
//  SignalDeck
//
//  Next-wave settings:
//  - Home defaults (scope + national slice)
//  - Refresh tuning (dedupe, retention, caps, concurrency)
//  - Reader default JavaScript
//  - Topic tuning (priority/muted keywords)
//
//  Swift 6 • iOS 17+
//

import SwiftUI
import Observation
import SwiftData
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

@MainActor
struct StacksSettingsView: View {
    @EnvironmentObject private var store: StacksStore
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettingsStore.self) private var appSettings

    @AppStorage("sd_default_javascript") private var defaultJavaScript: Bool = true

    @AppStorage("sd_dedupe_days") private var dedupeDays: Int = 7
    @AppStorage("sd_retention_days") private var retentionDays: Int = 30
    @AppStorage("sd_max_total_headlines") private var maxTotalHeadlines: Int = 8000
    @AppStorage("sd_refresh_concurrency") private var refreshConcurrency: Int = 6

    @AppStorage("sd_enable_national_slice") private var enableNationalSliceStored: Bool = false
    @AppStorage("sd_home_scope") private var homeScopeRaw: String = RegionScope.newEngland.rawValue

    var body: some View {
        Form {
            Section("Stacks") {
                Picker("Default scope", selection: $homeScopeRaw) {
                    ForEach(RegionScope.allCases) { scope in
                        Text(scope.title).tag(scope.rawValue)
                    }
                }
                .onChange(of: homeScopeRaw) { _, newValue in
                    store.scope = RegionScope(rawValue: newValue) ?? .newEngland
                }
                .onAppear {
                    store.scope = RegionScope(rawValue: homeScopeRaw) ?? .newEngland
                }

                Toggle("Show National slice", isOn: Binding(
                    get: { enableNationalSliceStored },
                    set: { v in
                        enableNationalSliceStored = v
                        store.enableNationalSlice = v
                    }
                ))
                .onAppear {
                    store.enableNationalSlice = enableNationalSliceStored
                }

                Toggle("Unread only", isOn: $store.unreadOnly)
                Toggle("Saved only", isOn: $store.savedOnly)

                Text("Tip: On Home, use the scope picker + search to narrow the feed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Sources") {
                NavigationLink {
                    SourcesView()
                } label: {
                    Label("Manage sources", systemImage: "dot.radiowaves.left.and.right")
                }

                Button {
                    PresetSourceSeeder.restorePresets(modelContext)
                    store.showToast(.success, "Default sources restored.")
                } label: {
                    Label("Restore default sources", systemImage: "arrow.counterclockwise")
                }

                Text("SignalDeck reads only the RSS/Atom feeds that publishers syndicate, shows headlines and links, and opens the publisher’s own page. It does not copy article text or images, and it does not scrape websites.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Reader") {
                Toggle("Run publisher scripts (recommended)", isOn: $defaultJavaScript)
                Text("You can override JavaScript per-article in the reader menu, and optionally set a domain-wide rule.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Refresh tuning") {
                Stepper("Dedupe window: \(dedupeDays) day(s)", value: $dedupeDays, in: 1...30)
                Stepper("Retention: \(retentionDays) day(s)", value: $retentionDays, in: 3...365)
                Stepper("Max headlines: \(maxTotalHeadlines)", value: $maxTotalHeadlines, in: 500...50_000, step: 500)
                Stepper("Concurrency: \(refreshConcurrency)", value: $refreshConcurrency, in: 1...10)

                Text("Retention and caps never delete saved items. Sources that fail repeatedly are temporarily backed off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Topics") {
                TextField("Priority keywords (comma-separated)", text: $store.priorityKeywordsRaw, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)

                TextField("Muted keywords (comma-separated)", text: $store.mutedKeywordsRaw, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)

                Text("Priority keywords boost a story to the top. Muted keywords bury it (but won't hide it).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

#if DEBUG
            Section("Ads (Debug)") {
                Button("Open Ad Inspector") {
                    #if canImport(GoogleMobileAds)
                    MobileAds.shared.presentAdInspector(from: nil) { error in
                        if let error { NSLog("AdMob Ad Inspector failed: \(error.localizedDescription)") }
                    }
                    #endif
                }
                Text("Use this to verify ad requests, responses, and mediation diagnostics in development.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
#endif
        }
        .stacksScreenBackground(highContrast: appSettings.effectiveHighContrast)
        .navigationTitle("Stacks Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
