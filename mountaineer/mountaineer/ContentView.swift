//
//  ContentView.swift
//  mountaineer
//
//  Created by Pelangi Masita Wati on 01/09/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var refreshToken = UUID()

    private var hikePlan: HikePlan {
        HikeStore.nextPlan()
    }

    var body: some View {
        TabView {
            HikesView(plan: hikePlan)
                .tabItem {
                    Label("Hikes", systemImage: "mountain.2.fill")
                }

            TrainingView(plan: hikePlan)
                .tabItem {
                    Label("Readiness", systemImage: "heart.text.square.fill")
                }

            InventoryView(plan: hikePlan)
                .tabItem {
                    Label("Inventory", systemImage: "backpack.fill")
                }

            HikeNavigationView(plan: hikePlan)
                .tabItem {
                    Label("Navigation", systemImage: "map.fill")
                }
        }
        .id(refreshToken)
        .tint(Theme.accent)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshToken = UUID()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: HikeStore.plansDidChangeNotification)) { _ in
            refreshToken = UUID()
        }
    }
}

#Preview {
    ContentView()
}
