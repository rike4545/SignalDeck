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

    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "house") }

            NavigationStack { ListenView() }
                .tabItem { Label("Listen", systemImage: "waveform") }

            NavigationStack { SourcesView() }
                .tabItem { Label("Sources", systemImage: "dot.radiowaves.left.and.right") }

            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .modifier(ToastHostModifier(toast: $store.toast))
        .tint(SignalDeckPalette.accent)
    }
}
