//
//  HealthKeeperHomeView.swift
//  HealthKeeper
//

import SwiftUI

struct HealthKeeperHomeView: View {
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
            .listStyle(.insetGrouped)
            .contentMargins(.top, 14, for: .scrollContent)
            .navigationTitle("健康小管家")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: ScanKind.self) { kind in
                ScanView(kind: kind)
            }
        }
    }
}

#Preview {
    HealthKeeperHomeView()
}
