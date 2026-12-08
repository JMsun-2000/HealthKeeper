//
//  YOLODetector.swift
//  HealthKeeper
//
//  Expects Ultralytics-style YOLOv8 Core ML exports (640×640 input, post-NMS in app).
//  Same-class overlap merge matches Training/scripts/visualize_val.py (IoU 0.7, larger box wins).
//  Add TeethYOLO.mlpackage and FaceYOLO.mlpackage to the HealthKeeper target.
//

import CoreML
import CoreGraphics
import ImageIO
import UIKit
import Vision

enum YOLODetectorError: LocalizedError {
    case modelNotFound(String)
    case invalidImage
    case inferenceFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotFound(let name):
            "未找到模型「\(name)」。请将训练好的 YOLO Core ML 包加入工程，或使用演示模式查看界面。"
        case .invalidImage:
            "无法读取照片。"
        case .inferenceFailed(let detail):
            "推理失败：\(detail)"
        }
    }
}

/// Keeps in sync with Training/scripts/ios_model_map.py (INFER_CONF, MIN_CONF, …).
enum YOLOPostProcessingDefaults {
    static let inferConfidenceFloor: Float = 0.001
    static let minConfidence: Float = 0.2
    static let sameClassNmsIoU: Float = 0.7
    static let maxDetections: Int = 5

    static func configuration(for kind: ScanKind) -> YOLODetectorConfiguration {
        var configuration = YOLODetectorConfiguration(
            modelResourceName: kind.modelResourceName,
            classLabels: kind.classLabels
        )
        if bundledModelURL(named: kind.modelResourceName) != nil {
            configuration.allowDemoFallback = false
        } else if kind == .face {
            // FaceYOLO is shipped with the app; never show placeholder demo boxes for face scans.
            configuration.allowDemoFallback = false
        }
        return configuration
    }

    static func bundledModelURL(named name: String) -> URL? {
        if let compiled = Bundle.main.url(forResource: name, withExtension: "mlmodelc") {
            return compiled
        }
        if let package = Bundle.main.url(forResource: name, withExtension: "mlpackage") {
            return package
        }
        return findBundledModelURL(named: name, in: Bundle.main.resourceURL)
    }

    private static func findBundledModelURL(named name: String, in directory: URL?) -> URL? {
        guard let directory,
              let entries = try? FileManager.default.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              )
        else {
            return nil
        }

        for entry in entries {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                if entry.lastPathComponent == "\(name).mlmodelc" || entry.lastPathComponent == "\(name).mlpackage" {
                    return entry
                }
                if let nested = findBundledModelURL(named: name, in: entry) {
                    return nested
                }
                continue
            }
            if entry.lastPathComponent == "\(name).mlmodelc" || entry.lastPathComponent == "\(name).mlpackage" {
                return entry
            }
        }
        return nil
    }
}

struct YOLODetectorConfiguration: Sendable {
    var modelResourceName: String
    var classLabels: [String]
    var inputSize: Int = 640
    /// Minimum anchor score when parsing raw YOLO output (`INFER_CONF` in Training).
    var inferConfidenceFloor: Float = YOLOPostProcessingDefaults.inferConfidenceFloor
    /// Minimum score before NMS (`MIN_CONF` in Training).
    var confidenceThreshold: Float = YOLOPostProcessingDefaults.minConfidence
    /// Same-class IoU merge: drop smaller boxes when overlap ≥ this value. `nil` disables.
    var sameClassNmsIoU: Float? = YOLOPostProcessingDefaults.sameClassNmsIoU
    /// Top-K by confidence after NMS (`MAX_DETECTIONS` in Training). `0` = no limit.
    var maxDetections: Int = YOLOPostProcessingDefaults.maxDetections
    /// When true, returns sample boxes if the Core ML model is missing (UI development).
    var allowDemoFallback: Bool = true
}

actor YOLODetector {
    private let configuration: YOLODetectorConfiguration
    private var visionModel: VNCoreMLModel?

    init(configuration: YOLODetectorConfiguration) {
        self.configuration = configuration
    }

    func detect(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation,
        imageSize: CGSize
    ) async throws -> DetectionRunResult {
        if visionModel == nil {
            visionModel = try loadVisionModel()
        }

        guard let visionModel else {
            if configuration.allowDemoFallback {
                return DetectionRunResult(
                    objects: demoDetections(for: imageSize),
                    usedDemoData: true,
                    parsedCandidates: []
                )
            }
            throw YOLODetectorError.modelNotFound(configuration.modelResourceName)
        }

        let request = VNCoreMLRequest(model: visionModel)
        request.imageCropAndScaleOption = .scaleFill

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation)
        try handler.perform([request])

        guard let multiArray = Self.multiArrayOutput(from: request) else {
            if configuration.allowDemoFallback {
                return DetectionRunResult(
                    objects: demoDetections(for: imageSize),
                    usedDemoData: true,
                    parsedCandidates: []
                )
            }
            throw YOLODetectorError.inferenceFailed("模型输出格式不符合 YOLOv8 预期。")
        }

        let raw = YOLORawOutputParser.parse(
            multiArray: multiArray,
            classCount: configuration.classLabels.count,
            modelInputSize: configuration.inputSize,
            minConfidence: configuration.inferConfidenceFloor
        )
        let parsedCandidates = raw.map {
            ParsedDetectionCandidate(
                classIndex: $0.classIndex,
                confidence: $0.confidence,
                boundingBox: $0.boundingBox
            )
        }
        let objects = YOLOPostProcessor.makeObjects(
            from: parsedCandidates,
            classLabels: configuration.classLabels,
            minConfidence: configuration.confidenceThreshold,
            maxDetections: configuration.maxDetections,
            sameClassNmsIoU: configuration.sameClassNmsIoU
        )
        return DetectionRunResult(objects: objects, usedDemoData: false, parsedCandidates: parsedCandidates)
    }

    private static func multiArrayOutput(from request: VNCoreMLRequest) -> MLMultiArray? {
        guard let results = request.results else { return nil }
        for result in results {
            guard let observation = result as? VNCoreMLFeatureValueObservation else { continue }
            if let multiArray = observation.featureValue.multiArrayValue {
                return multiArray
            }
        }
        return nil
    }

    private func loadVisionModel() throws -> VNCoreMLModel? {
        let name = configuration.modelResourceName
        guard let url = YOLOPostProcessingDefaults.bundledModelURL(named: name) else {
            return nil
        }

        let config = MLModelConfiguration()
        config.computeUnits = .all
        let model = try MLModel(contentsOf: url, configuration: config)
        return try VNCoreMLModel(for: model)
    }

    private func demoDetections(for size: CGSize) -> [DetectedObject] {
        let labels = configuration.classLabels
        let placements: [CGRect] = [
            CGRect(x: 0.22, y: 0.38, width: 0.18, height: 0.14),
            CGRect(x: 0.48, y: 0.42, width: 0.16, height: 0.12),
            CGRect(x: 0.62, y: 0.55, width: 0.14, height: 0.10),
            CGRect(x: 0.30, y: 0.52, width: 0.12, height: 0.08),
            CGRect(x: 0.54, y: 0.36, width: 0.10, height: 0.09),
        ]

        return placements.prefix(labels.count).enumerated().map { index, rect in
            DetectedObject(
                label: labels[index],
                confidence: Float(0.72 + Double(index) * 0.06),
                boundingBox: rect
            )
        }
    }
}

// MARK: - YOLO post-processing

private struct RawDetection {
    var classIndex: Int
    var confidence: Float
    var boundingBox: CGRect
}

private enum YOLORawOutputParser {
    static func parse(
        multiArray: MLMultiArray,
        classCount: Int,
        modelInputSize: Int,
        minConfidence: Float = YOLOPostProcessingDefaults.inferConfidenceFloor
    ) -> [RawDetection] {
        let inputScale = CGFloat(modelInputSize)
        guard inputScale > 0 else { return [] }
        let shape = multiArray.shape.map { $0.intValue }
        guard shape.count == 3, shape[0] == 1 else { return [] }

        let featureCount = 4 + classCount
        let (features, anchors): (Int, Int)
        if shape[1] == featureCount {
            features = shape[1]
            anchors = shape[2]
        } else if shape[2] == featureCount {
            features = shape[2]
            anchors = shape[1]
        } else {
            return []
        }

        let transposed = shape[1] != featureCount
        var results: [RawDetection] = []
        results.reserveCapacity(min(anchors, 512))

        for anchor in 0..<anchors {
            let cx = value(multiArray, anchor: anchor, feature: 0, features: features, anchors: anchors, transposed: transposed)
            let cy = value(multiArray, anchor: anchor, feature: 1, features: features, anchors: anchors, transposed: transposed)
            let w = value(multiArray, anchor: anchor, feature: 2, features: features, anchors: anchors, transposed: transposed)
            let h = value(multiArray, anchor: anchor, feature: 3, features: features, anchors: anchors, transposed: transposed)

            var bestClass = 0
            var bestScore: Float = 0
            for classIndex in 0..<classCount {
                let score = value(
                    multiArray,
                    anchor: anchor,
                    feature: 4 + classIndex,
                    features: features,
                    anchors: anchors,
                    transposed: transposed
                )
                if score > bestScore {
                    bestScore = score
                    bestClass = classIndex
                }
            }

            guard bestScore >= minConfidence else { continue }

            // Ultralytics Core ML export uses 640×640 pixel xywh; normalize to 0…1 for UI mapping.
            let x = (CGFloat(cx) - CGFloat(w) / 2) / inputScale
            let y = (CGFloat(cy) - CGFloat(h) / 2) / inputScale
            let box = clampNormalizedRect(
                CGRect(
                    x: x,
                    y: y,
                    width: CGFloat(w) / inputScale,
                    height: CGFloat(h) / inputScale
                )
            )
            results.append(RawDetection(classIndex: bestClass, confidence: bestScore, boundingBox: box))
        }
        return results
    }

    private static func value(
        _ array: MLMultiArray,
        anchor: Int,
        feature: Int,
        features: Int,
        anchors: Int,
        transposed: Bool
    ) -> Float {
        let index: Int
        if transposed {
            index = anchor * features + feature
        } else {
            index = feature * anchors + anchor
        }
        return array[index].floatValue
    }
}

enum YOLOPostProcessor {
    static func makeObjects(
        from candidates: [ParsedDetectionCandidate],
        classLabels: [String],
        minConfidence: Float,
        maxDetections: Int,
        sameClassNmsIoU: Float?
    ) -> [DetectedObject] {
        let raw = candidates.map {
            RawDetection(classIndex: $0.classIndex, confidence: $0.confidence, boundingBox: $0.boundingBox)
        }
        var filtered = raw.filter { $0.confidence >= minConfidence }

        if let iouThreshold = sameClassNmsIoU, iouThreshold > 0 {
            filtered = sameClassNMSLargerWins(filtered, iouThreshold: iouThreshold)
        }

        filtered.sort { $0.confidence > $1.confidence }

        if maxDetections > 0, filtered.count > maxDetections {
            filtered = Array(filtered.prefix(maxDetections))
        }

        return filtered.compactMap { detection -> DetectedObject? in
            let box = detection.boundingBox
            guard box.width > 0, box.height > 0 else { return nil }
            guard detection.classIndex >= 0, detection.classIndex < classLabels.count else { return nil }
            return DetectedObject(
                label: classLabels[detection.classIndex],
                confidence: detection.confidence,
                boundingBox: box
            )
        }
    }
}

/// Per-class: sort by area descending; keep a box unless it overlaps an already kept box (IoU ≥ threshold).
private func sameClassNMSLargerWins(
    _ detections: [RawDetection],
    iouThreshold: Float
) -> [RawDetection] {
    var byClass: [Int: [RawDetection]] = [:]
    for detection in detections {
        byClass[detection.classIndex, default: []].append(detection)
    }

    var kept: [RawDetection] = []
    kept.reserveCapacity(detections.count)

    for group in byClass.values {
        let sortedByArea = group.sorted { boundingBoxArea($0.boundingBox) > boundingBoxArea($1.boundingBox) }
        var classKept: [RawDetection] = []
        for candidate in sortedByArea {
            let overlapsKept = classKept.contains { keptBox in
                intersectionOverUnion(candidate.boundingBox, keptBox.boundingBox) >= iouThreshold
            }
            if !overlapsKept {
                classKept.append(candidate)
            }
        }
        kept.append(contentsOf: classKept)
    }
    return kept
}

private func boundingBoxArea(_ rect: CGRect) -> Float {
    Float(max(0, rect.width) * max(0, rect.height))
}

private func clampNormalizedRect(_ rect: CGRect) -> CGRect {
    var x = min(max(rect.origin.x, 0), 1)
    var y = min(max(rect.origin.y, 0), 1)
    var w = min(max(rect.width, 0), 1 - x)
    var h = min(max(rect.height, 0), 1 - y)
    if w <= 0 || h <= 0 { return .zero }
    return CGRect(x: x, y: y, width: w, height: h)
}

private func intersectionOverUnion(_ a: CGRect, _ b: CGRect) -> Float {
    let intersection = a.intersection(b)
    if intersection.isNull { return 0 }
    let interArea = Float(intersection.width * intersection.height)
    let unionArea = Float(a.width * a.height + b.width * b.height) - interArea
    guard unionArea > 0 else { return 0 }
    return interArea / unionArea
}

struct CapturedImagePayload: @unchecked Sendable {
    let cgImage: CGImage
    let orientation: CGImagePropertyOrientation
    let size: CGSize

    init?(uiImage: UIImage) {
        guard let cgImage = uiImage.cgImage else { return nil }
        self.cgImage = cgImage
        self.size = uiImage.size
        self.orientation = Self.orientation(for: uiImage.imageOrientation)
    }

    private static func orientation(for imageOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
