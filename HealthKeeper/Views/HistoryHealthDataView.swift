//
//  HistoryHealthDataView.swift
//  HealthKeeper
//

import SwiftUI

struct HistoryHealthDataView: View {
    @State private var historyStore = HealthDetectionHistoryStore.shared

    var body: some View {
        NavigationStack {
            Group {
                if historyStore.records.isEmpty {
                    ContentUnavailableView(
                        "暂无记录",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("这里可以显示最近10次的健康记录哦~")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(historyStore.records) { record in
                                HistoryRecordBlockView(record: record)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
            .navigationTitle("历史健康数据")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                historyStore.reload()
            }
        }
    }
}

private struct HistoryRecordBlockView: View {
    let record: HealthDetectionRecord

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh-Hans")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            thumbnailView

            VStack(alignment: .leading, spacing: 8) {
                Text(record.scanKind?.title ?? "健康检测")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(Self.dateFormatter.string(from: record.capturedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if record.detectionSummaries.isEmpty {
                    Text("未检测到明显异常")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(record.detectionSummaries, id: \.self) { item in
                            HStack(spacing: 8) {
                                Text(item.label)
                                    .font(.subheadline.weight(.medium))
                                Spacer(minLength: 0)
                                Text("\(Int(item.confidence * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if record.usedDemoData {
                    Text("演示数据")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color(.separator).opacity(0.35), lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private var thumbnailView: some View {
        Group {
            if let url = HealthDetectionHistoryStore.shared.thumbnailURL(for: record),
               let uiImage = UIImage(contentsOfFile: url.path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    Image(systemName: record.scanKind?.systemImage ?? "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    HistoryHealthDataView()
}
