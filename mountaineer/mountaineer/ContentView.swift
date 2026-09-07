//
//  ContentView.swift
//  mountaineer
//
//  Created by Pelangi Masita Wati on 01/09/26.
//

import SwiftUI

struct ContentView: View {
    private let hikePlan = HikePlan.sample

    var body: some View {
        TabView {
            HomeView(plan: hikePlan)
                .tabItem {
                    Label("Home", systemImage: "house")
                }

            TrainingView(plan: hikePlan)
                .tabItem {
                    Label("Training", systemImage: "figure.hiking")
                }

            InventoryView(plan: hikePlan)
                .tabItem {
                    Label("Inventory", systemImage: "backpack.fill")
                }

            PlanView(plan: hikePlan)
                .tabItem {
                    Label("Plan", systemImage: "map")
                }
        }
    }
}

#Preview {
    ContentView()
}
