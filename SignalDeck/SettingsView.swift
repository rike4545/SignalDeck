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
    @EnvironmentObject private var adConsentManager: AdMobConsentManager

    @AppStorage("sd_default_javascript") private var defaultJavaScript: Bool = false
    @AppStorage("sd_theme") private var themeRaw: String = SignalDeckTheme.signalOrange.rawValue

    @AppStorage("sd_dedupe_days") private var dedupeDays: Int = 7
    @AppStorage("sd_retention_days") private var retentionDays: Int = 30
    @AppStorage("sd_max_total_headlines") private var maxTotalHeadlines: Int = 8000
    @AppStorage("sd_refresh_concurrency") private var refreshConcurrency: Int = 6

    @AppStorage("sd_enable_national_slice") private var enableNationalSliceStored: Bool = false
    @AppStorage("sd_home_scope") private var homeScopeRaw: String = RegionScope.newEngland.rawValue

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Color theme", selection: $themeRaw) {
                    ForEach(SignalDeckTheme.allCases) { theme in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 12, height: 12)
                            Text(theme.title)
                        }
                        .tag(theme.rawValue)
                    }
                }
                Text((SignalDeckTheme(rawValue: themeRaw) ?? .signalOrange).subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Home") {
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

            Section("Reader") {
                Toggle("Default JavaScript ON", isOn: $defaultJavaScript)
                Text("You can override JavaScript per-article in the reader menu, and optionally set a domain-wide rule.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if adConsentManager.privacyOptionsRequired {
                Section("Privacy") {
                    Button {
                        adConsentManager.presentPrivacyOptions()
                    } label: {
                        Label("Privacy choices", systemImage: "hand.raised")
                    }
                    Text("Review or change the choices used to request ads.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Listen") {
                Label("On-device text-to-speech", systemImage: "waveform")
                    .foregroundStyle(SignalDeckPalette.accent)
                Text("Listen to articles from the reader or import PDF, TXT, Markdown, RTF, HTML, and DOCX documents. Choose an available system voice, adjust playback speed, and follow word highlighting.")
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
