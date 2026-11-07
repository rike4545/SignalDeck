//
//  RootView.swift
//  SignalDeck
//
//  App shell: Home + Sources + Settings.
//  (Coverage tab removed; CoverageView is now the Sources screen.)
//
//  Swift 6 • iOS 17+
//

import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var store: SignalDeckStore
    @AppStorage("sd_theme") private var themeRaw: String = SignalDeckTheme.signalOrange.rawValue

    private var selectedTheme: SignalDeckTheme {
        SignalDeckTheme(rawValue: themeRaw) ?? .signalOrange
    }

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                HomeView()
            }

            Tab("Listen", systemImage: "waveform") {
                NavigationStack { ListenView() }
            }

            Tab("Sources", systemImage: "dot.radiowaves.left.and.right") {
                NavigationStack { SourcesView() }
            }

            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsView() }
            }
        }
        .modifier(ToastHostModifier(toast: $store.toast))
        .tint(selectedTheme.accent)
        .id(themeRaw)
    }
}
