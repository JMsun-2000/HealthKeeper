//
//  ContentView.swift
//  HealthKeeper
//
//  Created by Jimmy Sun on 2026/9/29.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            HealthKeeperHomeView()
                .tabItem {
                    Label("健康小管家", systemImage: "heart.text.square")
                }

            HistoryHealthDataView()
                .tabItem {
                    Label("历史健康数据", systemImage: "clock.arrow.circlepath")
                }
        }
    }
}

#Preview {
    ContentView()
}
