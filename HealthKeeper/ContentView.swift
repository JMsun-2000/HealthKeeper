//
//  ContentView.swift
//  HealthKeeper
//
//  Created by Jimmy Sun on 2026/9/29.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List(ScanKind.allCases) { kind in
                NavigationLink(value: kind) {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(kind.title)
                                .font(.headline)
                            Text(kind.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: kind.systemImage)
                            .foregroundStyle(.tint)
                    }
                }
            }
            .navigationTitle("健康小管家")
            .navigationDestination(for: ScanKind.self) { kind in
                ScanView(kind: kind)
            }
        }
    }
}

#Preview {
    ContentView()
}
