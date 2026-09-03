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

            PlanView(plan: hikePlan)
                .tabItem {
                    Label("Plan", systemImage: "map")
                }

            TrainingView(plan: hikePlan)
                .tabItem {
                    Label("Training", systemImage: "figure.hiking")
                }
        }
    }
}

#Preview {
    ContentView()
}
