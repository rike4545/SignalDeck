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

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var store: SignalDeckStore

    @AppStorage("sd_default_javascript") private var defaultJavaScript: Bool = false

    @AppStorage("sd_dedupe_days") private var dedupeDays: Int = 7
    @AppStorage("sd_retention_days") private var retentionDays: Int = 30
    @AppStorage("sd_max_total_headlines") private var maxTotalHeadlines: Int = 8000
    @AppStorage("sd_refresh_concurrency") private var refreshConcurrency: Int = 6

    @AppStorage("sd_enable_national_slice") private var enableNationalSliceStored: Bool = false
    @AppStorage("sd_home_scope") private var homeScopeRaw: String = RegionScope.newEngland.rawValue

    var body: some View {
        Form {
            Section("Home") {
                Picker("Show stories from", selection: $homeScopeRaw) {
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

                Toggle("Show national news", isOn: Binding(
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

                Text("You can also change these on Home.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Reader") {
                Toggle("Load JavaScript in articles", isOn: $defaultJavaScript)
                Text("Some sites need JavaScript to show the whole story. You can change it for one article or site from the reader's menu.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Storage and updates") {
                Stepper("Hide repeats for \(dedupeDays) \(dedupeDays == 1 ? "day" : "days")", value: $dedupeDays, in: 1...30)
                Stepper("Keep stories for \(retentionDays) days", value: $retentionDays, in: 3...365)
                Stepper("Keep up to \(maxTotalHeadlines) stories", value: $maxTotalHeadlines, in: 500...50_000, step: 500)
                Stepper("Update \(refreshConcurrency) \(refreshConcurrency == 1 ? "source" : "sources") at once", value: $refreshConcurrency, in: 1...10)

                Text("Saved stories are never deleted. A source that keeps failing is skipped for a while, then tried again.")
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

                Text("Priority keywords help decide which report leads a story. To remove muted stories, turn on Hide muted stories in Home's filters.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            RemoveAdsSettingsSection()
            AdPrivacyChoicesButton()

#if DEBUG
            Section("Ads (Debug)") {
                Button("Open Ad Inspector") {
                    AdMobManager.presentAdInspector()
                }
                Text("Use this to verify ad requests, responses, and mediation diagnostics in development.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
#endif
        }
        .navigationTitle("Settings")
    }
}
