//
//  HealthKeeperHomeView.swift
//  HealthKeeper
//

import SwiftUI

struct HealthKeeperHomeView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ScanKind.allCases) { kind in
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
                }

                Section {
                    HygieneTipsGallery()
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } header: {
                    Text("卫生小贴士")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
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
