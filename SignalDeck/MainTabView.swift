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
            HomeView()
                .tabItem { Label("Home", systemImage: "newspaper") }

            SourcesView()
                .tabItem { Label("Sources", systemImage: "dot.radiowaves.left.and.right") }

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
