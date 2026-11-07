//
//  MainTabView.swift
//  SignalDeck
//
//  Home + Sources + Settings (Briefing removed as redundant)
//
//  Swift 6 • iOS 17+
//

import SwiftUI

struct MainTabView: View {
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
    }
}
