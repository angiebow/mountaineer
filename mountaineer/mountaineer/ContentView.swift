//
//  ContentView.swift
//  mountaineer
//
//  Created by Pelangi Masita Wati on 01/09/26.
//

import SwiftUI

struct ContentView: View {
    enum AppTab: Hashable {
        case hikes, readiness, inventory, navigation
        #if DEBUG
        case evalHarness
        #endif
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var refreshToken = UUID()
    /// Lives here, outside the `.id(refreshToken)` view, so a rebuild doesn't send the user back to Hikes.
    @State private var selectedTab: AppTab = .hikes

    private var hikePlan: HikePlan {
        HikeStore.nextPlan()
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HikesView(plan: hikePlan, onOpenNavigation: { selectedTab = .navigation })
                .tabItem {
                    Label("Hikes", systemImage: "mountain.2.fill")
                }
                .tag(AppTab.hikes)

            TrainingView(plan: hikePlan)
                .tabItem {
                    Label("Readiness", systemImage: "heart.text.square.fill")
                }
                .tag(AppTab.readiness)

            InventoryView(plan: hikePlan)
                .tabItem {
                    Label("Inventory", systemImage: "backpack.fill")
                }
                .tag(AppTab.inventory)

            HikeNavigationView(plan: hikePlan)
                .tabItem {
                    Label("Navigation", systemImage: "map.fill")
                }
                .tag(AppTab.navigation)

            #if DEBUG
            // CFP evaluation harness for "Pre-Execution Review and Selective Memory for
            // On-Device Tool-Calling Agents" — compiled out of release builds, so this tab
            // never reaches the App Store. Run on a real device with Apple Intelligence.
            EvalHarnessView()
                .tabItem {
                    Label("Eval", systemImage: "flask.fill")
                }
                .tag(AppTab.evalHarness)
            #endif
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
