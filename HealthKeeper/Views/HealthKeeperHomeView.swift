//
//  HealthKeeperHomeView.swift
//  HealthKeeper
//

import SwiftUI

struct HealthKeeperHomeView: View {
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("健康小管家")
                    .font(.largeTitle.weight(.bold))
                    .padding(.horizontal, 20)
                    .padding(.top, 4)

                scanLinksCard
                    .padding(.horizontal, 20)

                Text("卫生小贴士")
                    .font(.largeTitle.weight(.bold))
                    .padding(.horizontal, 20)

                ScrollView {
                    HygieneTipsGallery()
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ScanKind.self) { kind in
                ScanView(kind: kind)
            }
        }
    }

    private var scanLinksCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(ScanKind.allCases.enumerated()), id: \.element.id) { index, kind in
                NavigationLink(value: kind) {
                    HStack(spacing: 12) {
                        Image(systemName: kind.systemImage)
                            .font(.title3)
                            .foregroundStyle(.tint)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(kind.title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(kind.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < ScanKind.allCases.count - 1 {
                    Divider()
                        .padding(.leading, 56)
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    HealthKeeperHomeView()
}
