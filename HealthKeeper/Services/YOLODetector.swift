//
//  YOLODetector.swift
//  HealthKeeper
//
//  Expects Ultralytics-style YOLOv8 Core ML exports (640×640 input, NMS in app).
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

struct YOLODetectorConfiguration: Sendable {
    var modelResourceName: String
    var classLabels: [String]
    var inputSize: Int = 640
    var confidenceThreshold: Float = 0.35
    var iouThreshold: Float = 0.45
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
    ) async throws -> (objects: [DetectedObject], usedDemoData: Bool) {
        if visionModel == nil {
            visionModel = try loadVisionModel()
        }

        guard let visionModel else {
            if configuration.allowDemoFallback {
                return (demoDetections(for: imageSize), true)
            }
            throw YOLODetectorError.modelNotFound(configuration.modelResourceName)
        }

        let request = VNCoreMLRequest(model: visionModel)
        request.imageCropAndScaleOption = .scaleFill

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation)
        try handler.perform([request])

        guard let observation = request.results?.first as? VNCoreMLFeatureValueObservation,
              let multiArray = observation.featureValue.multiArrayValue
        else {
            if configuration.allowDemoFallback {
                return (demoDetections(for: imageSize), true)
            }
            throw YOLODetectorError.inferenceFailed("模型输出格式不符合 YOLOv8 预期。")
        }

        let raw = YOLORawOutputParser.parse(
            multiArray: multiArray,
            classCount: configuration.classLabels.count
        )
        let filtered = nonMaximumSuppression(
            raw,
            confidenceThreshold: configuration.confidenceThreshold,
            iouThreshold: configuration.iouThreshold
        )

        let objects = filtered.map { detection in
            DetectedObject(
                label: configuration.classLabels[detection.classIndex],
                confidence: detection.confidence,
                boundingBox: detection.boundingBox
            )
        }
        return (objects, false)
    }

    private func loadVisionModel() throws -> VNCoreMLModel? {
        let name = configuration.modelResourceName
        guard let url = Bundle.main.url(forResource: name, withExtension: "mlmodelc")
            ?? Bundle.main.url(forResource: name, withExtension: "mlpackage")
        else {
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
    static func parse(multiArray: MLMultiArray, classCount: Int) -> [RawDetection] {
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

            guard bestScore > 0.01 else { continue }

            let x = CGFloat(cx - w / 2)
            let y = CGFloat(cy - h / 2)
            let box = CGRect(x: x, y: y, width: CGFloat(w), height: CGFloat(h))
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

private func nonMaximumSuppression(
    _ detections: [RawDetection],
    confidenceThreshold: Float,
    iouThreshold: Float
) -> [RawDetection] {
    let candidates = detections
        .filter { $0.confidence >= confidenceThreshold }
        .sorted { $0.confidence > $1.confidence }

    var selected: [RawDetection] = []
    var suppressed = Set<Int>()

    for (index, detection) in candidates.enumerated() {
        if suppressed.contains(index) { continue }
        selected.append(detection)
        for otherIndex in (index + 1)..<candidates.count {
            if suppressed.contains(otherIndex) { continue }
            let iou = intersectionOverUnion(detection.boundingBox, candidates[otherIndex].boundingBox)
            if iou >= iouThreshold {
                suppressed.insert(otherIndex)
            }
        }
    }
    return selected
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
