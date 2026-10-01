//
//  ScanView.swift
//  HealthKeeper
//

import SwiftUI

@MainActor
@Observable
final class ScanViewModel {
    let kind: ScanKind

    var capturedImage: UIImage?
    var detections: [DetectedObject] = []
    var isAnalyzing = false
    var showCamera = false
    var errorMessage: String?
    var usedDemoData = false
    var showTuningPopover = false

    var minConfidence: Float
    var maxDetections: Int

    private(set) var parsedCandidates: [ParsedDetectionCandidate] = []

    var canTuneDetections: Bool {
        !usedDemoData && !parsedCandidates.isEmpty
    }

    private var detector: YOLODetector {
        var configuration = YOLOPostProcessingDefaults.configuration(
            modelResourceName: kind.modelResourceName,
            classLabels: kind.classLabels
        )
        configuration.confidenceThreshold = minConfidence
        configuration.maxDetections = maxDetections
        return YOLODetector(configuration: configuration)
    }

    init(kind: ScanKind) {
        self.kind = kind
        minConfidence = DetectionTuningPreferences.storedMinConfidence()
        maxDetections = DetectionTuningPreferences.storedMaxDetections()
    }

    func reset() {
        capturedImage = nil
        detections = []
        errorMessage = nil
        usedDemoData = false
        parsedCandidates = []
        showTuningPopover = false
    }

    func applyTuning() {
        DetectionTuningPreferences.save(
            minConfidence: minConfidence,
            maxDetections: maxDetections
        )
        guard !parsedCandidates.isEmpty else { return }
        detections = YOLOPostProcessor.makeObjects(
            from: parsedCandidates,
            classLabels: kind.classLabels,
            minConfidence: minConfidence,
            maxDetections: maxDetections,
            sameClassNmsIoU: YOLOPostProcessingDefaults.sameClassNmsIoU
        )
    }

    func analyze(image: UIImage) async {
        capturedImage = image
        isAnalyzing = true
        errorMessage = nil
        defer { isAnalyzing = false }

        do {
            guard let payload = CapturedImagePayload(uiImage: image) else {
                errorMessage = YOLODetectorError.invalidImage.errorDescription
                return
            }
            let result = try await detector.detect(
                cgImage: payload.cgImage,
                orientation: payload.orientation,
                imageSize: payload.size
            )
            parsedCandidates = result.parsedCandidates
            detections = result.objects
            usedDemoData = result.usedDemoData
            HealthDetectionHistoryStore.shared.addRecord(
                kind: kind,
                image: image,
                detections: result.objects,
                usedDemoData: result.usedDemoData
            )
        } catch {
            errorMessage = error.localizedDescription
            detections = []
            parsedCandidates = []
        }
    }
}

struct ScanView: View {
    let kind: ScanKind

    @State private var viewModel: ScanViewModel

    init(kind: ScanKind) {
        self.kind = kind
        _viewModel = State(initialValue: ScanViewModel(kind: kind))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                instructionCard

                if let image = viewModel.capturedImage {
                    AnnotatedImageView(image: image, detections: viewModel.detections)
                        .frame(minHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(alignment: .topTrailing) {
                            if viewModel.canTuneDetections, !viewModel.isAnalyzing {
                                tuningWrenchButton
                            }
                        }
                        .overlay {
                            if viewModel.isAnalyzing {
                                ProgressView("正在分析…")
                                    .padding()
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                            }
                        }

                    if viewModel.usedDemoData {
                        demoBanner
                    }

                    detectionList
                } else {
                    ContentUnavailableView(
                        "尚未拍摄",
                        systemImage: kind.systemImage,
                        description: Text("点击下方按钮打开前置摄像头自拍。")
                    )
                    .frame(minHeight: 280)
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                actionButtons
            }
            .padding()
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .fullScreenCover(isPresented: $viewModel.showCamera) {
            CameraImagePicker(
                useFrontCamera: true,
                onImage: { image in
                    viewModel.showCamera = false
                    Task { await viewModel.analyze(image: image) }
                },
                onCancel: {
                    viewModel.showCamera = false
                }
            )
            .ignoresSafeArea()
        }
    }

    private var tuningWrenchButton: some View {
        Button {
            viewModel.showTuningPopover = true
        } label: {
            Image(systemName: "wrench")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(8)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .padding(10)
        .popover(isPresented: $viewModel.showTuningPopover, arrowEdge: .top) {
            DetectionTuningPopover(viewModel: viewModel)
                .presentationCompactAdaptation(.popover)
        }
        .accessibilityLabel("调整检测参数")
    }

    private var instructionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("检测类别：\(kind.classLabels.joined(separator: "、"))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var demoBanner: some View {
        Label(
            "当前为演示数据：请将 \(kind.modelResourceName).mlpackage 加入工程以启用真实 YOLO 推理。",
            systemImage: "exclamationmark.triangle.fill"
        )
        .font(.caption)
        .foregroundStyle(.orange)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var detectionList: some View {
        if !viewModel.detections.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("检测结果")
                    .font(.headline)
                ForEach(viewModel.detections) { item in
                    HStack {
                        Text(item.label)
                        Spacer()
                        Text("\(Int(item.confidence * 100))%")
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.showCamera = true
            } label: {
                Label(viewModel.capturedImage == nil ? "拍摄" : "重新拍摄", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if viewModel.capturedImage != nil {
                Button("清除") {
                    viewModel.reset()
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

#Preview {
    NavigationStack {
        ScanView(kind: .teeth)
    }
}
