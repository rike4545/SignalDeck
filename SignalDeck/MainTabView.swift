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
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "newspaper") }

            NavigationStack { SourcesView() }
                .tabItem { Label("Sources", systemImage: "dot.radiowaves.left.and.right") }

            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
