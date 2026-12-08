//
//  Detection.swift
//  HealthKeeper
//

import CoreGraphics
import Foundation

/// Parsed model output before min-conf / NMS (used for on-device tuning).
struct ParsedDetectionCandidate: Sendable {
    let classIndex: Int
    let confidence: Float
    let boundingBox: CGRect
}

struct DetectionRunResult: Sendable {
    let objects: [DetectedObject]
    let usedDemoData: Bool
    let parsedCandidates: [ParsedDetectionCandidate]
}

struct DetectedObject: Identifiable, Sendable {
    let id: UUID
    let label: String
    let confidence: Float
    /// Normalized coordinates in image space (origin top-left), 0...1.
    let boundingBox: CGRect

    init(id: UUID = UUID(), label: String, confidence: Float, boundingBox: CGRect) {
        self.id = id
        self.label = label
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

enum ScanKind: String, CaseIterable, Identifiable {
    case teeth
    case face

    var id: String { rawValue }

    var title: String {
        switch self {
        case .teeth: "牙齿健康检查"
        case .face: "面部健康分析"
        }
    }

    var subtitle: String {
        switch self {
        case .teeth: "拍摄牙齿照片，识别蛀牙、牙菌斑等"
        case .face: "拍摄面部自拍，检查健康状况"
        }
    }

    var systemImage: String {
        switch self {
        case .teeth: "mouth.fill"
        case .face: "face.smiling.fill"
        }
    }

    var modelResourceName: String {
        switch self {
        case .teeth: "TeethYOLO"
        case .face: "FaceYOLO"
        }
    }

    var classLabels: [String] {
        switch self {
        case .teeth: ["蛀牙", "牙菌斑", "食物残渣", "牙龈出血", "牙结石"]
        case .face: ["眼底充血", "眼底清澈", "嘴唇发白", "嘴唇发紫", "嘴唇红润"]
        }
    }
}
