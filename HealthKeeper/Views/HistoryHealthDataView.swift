//
//  HistoryHealthDataView.swift
//  HealthKeeper
//

import SwiftUI

struct HistoryHealthDataView: View {
    @State private var historyStore = HealthDetectionHistoryStore.shared
    @State private var revealedRecordID: UUID?
    @State private var detailRecord: HealthDetectionRecord?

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
                                SwipeableHistoryRecordRow(
                                    record: record,
                                    revealedRecordID: $revealedRecordID,
                                    onViewDetail: {
                                        detailRecord = record
                                        revealedRecordID = nil
                                    },
                                    onDelete: {
                                        historyStore.deleteRecord(id: record.id)
                                        if revealedRecordID == record.id {
                                            revealedRecordID = nil
                                        }
                                    }
                                )
                            }

                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 200)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    closeRevealedMenu()
                                }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle("历史健康数据")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                historyStore.reload()
            }
            .sheet(item: $detailRecord) { record in
                HistoryRecordDetailView(record: record)
            }
        }
    }

    private func closeRevealedMenu() {
        guard revealedRecordID != nil else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            revealedRecordID = nil
        }
    }
}

// MARK: - Swipe row

private struct SwipeableHistoryRecordRow: View {
    let record: HealthDetectionRecord
    @Binding var revealedRecordID: UUID?
    let onViewDetail: () -> Void
    let onDelete: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var containerWidth: CGFloat = 0

    private let revealFraction: CGFloat = 2 / 3

    var body: some View {
        let revealWidth = max(containerWidth * revealFraction, 0)
        let detailWidth = revealWidth / 2
        let deleteWidth = revealWidth / 2
        let openOffset = -revealWidth

        ZStack(alignment: .trailing) {
            HStack(spacing: 0) {
                Button {
                    onViewDetail()
                } label: {
                    Text("查看明细")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: detailWidth)
                        .frame(maxHeight: .infinity)
                        .background(Color(red: 0.52, green: 0.32, blue: 0.82))
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        onDelete()
                    }
                } label: {
                    Text("删除记录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: deleteWidth)
                        .frame(maxHeight: .infinity)
                        .background(Color(red: 0.92, green: 0.26, blue: 0.24))
                }
                .buttonStyle(.plain)
            }
            .frame(width: revealWidth)

            HistoryRecordBlockView(record: record)
                .offset(x: dragOffset)
                .gesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .local)
                        .onChanged { value in
                            if revealedRecordID != nil, revealedRecordID != record.id {
                                revealedRecordID = nil
                            }
                            let base = revealedRecordID == record.id ? openOffset : 0
                            let next = base + value.translation.width
                            dragOffset = min(0, max(-revealWidth, next))
                        }
                        .onEnded { _ in
                            let shouldOpen = -dragOffset > revealWidth * 0.28
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                                if shouldOpen {
                                    dragOffset = openOffset
                                    revealedRecordID = record.id
                                } else {
                                    dragOffset = 0
                                    if revealedRecordID == record.id {
                                        revealedRecordID = nil
                                    }
                                }
                            }
                        }
                )
                .onTapGesture {
                    if revealedRecordID == record.id {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            dragOffset = 0
                            revealedRecordID = nil
                        }
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        containerWidth = geometry.size.width
                    }
                    .onChange(of: geometry.size.width) { _, width in
                        containerWidth = width
                    }
            }
        }
        .onChange(of: revealedRecordID) { _, newValue in
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                dragOffset = newValue == record.id ? openOffset : 0
            }
        }
        .onAppear {
            dragOffset = revealedRecordID == record.id ? openOffset : 0
        }
    }
}

// MARK: - Block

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

// MARK: - Detail

private struct HistoryRecordDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let record: HealthDetectionRecord

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh-Hans")
        formatter.dateStyle = .long
        formatter.timeStyle = .medium
        return formatter
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let url = HealthDetectionHistoryStore.shared.thumbnailURL(for: record),
                       let uiImage = UIImage(contentsOfFile: url.path) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    Text(record.scanKind?.title ?? "健康检测")
                        .font(.title2.weight(.bold))

                    Text(Self.dateFormatter.string(from: record.capturedAt))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if record.detectionSummaries.isEmpty {
                        Text("未检测到明显异常")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("检测结果")
                                .font(.headline)
                            ForEach(record.detectionSummaries, id: \.self) { item in
                                HStack {
                                    Text(item.label)
                                    Spacer()
                                    Text("\(Int(item.confidence * 100))%")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                .font(.body)
                            }
                        }
                    }

                    if record.usedDemoData {
                        Label("演示数据", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(20)
            }
            .navigationTitle("检测明细")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}

extension HealthDetectionRecord: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: HealthDetectionRecord, rhs: HealthDetectionRecord) -> Bool {
        lhs.id == rhs.id
    }
}

#Preview {
    HistoryHealthDataView()
}
