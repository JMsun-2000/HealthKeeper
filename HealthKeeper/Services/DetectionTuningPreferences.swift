//
//  DetectionTuningPreferences.swift
//  HealthKeeper
//

import Foundation

enum DetectionTuningPreferences {
    private static let minConfidenceKey = "DetectionTuning.minConfidence"
    private static let maxDetectionsKey = "DetectionTuning.maxDetections"

    static let minConfidenceRange: ClosedRange<Float> = 0.01...1.0
    static let maxDetectionsRange = 1...7

    static func storedMinConfidence() -> Float {
        guard UserDefaults.standard.object(forKey: minConfidenceKey) != nil else {
            return YOLOPostProcessingDefaults.minConfidence
        }
        let raw = UserDefaults.standard.float(forKey: minConfidenceKey)
        return minConfidenceRange.clamp(raw)
    }

    static func storedMaxDetections() -> Int {
        guard UserDefaults.standard.object(forKey: maxDetectionsKey) != nil else {
            return YOLOPostProcessingDefaults.maxDetections
        }
        let raw = UserDefaults.standard.integer(forKey: maxDetectionsKey)
        return maxDetectionsRange.clamp(raw)
    }

    static func save(minConfidence: Float, maxDetections: Int) {
        let defaults = UserDefaults.standard
        defaults.set(minConfidenceRange.clamp(minConfidence), forKey: minConfidenceKey)
        defaults.set(maxDetectionsRange.clamp(maxDetections), forKey: maxDetectionsKey)
    }
}

private extension ClosedRange where Bound == Float {
    func clamp(_ value: Float) -> Float {
        min(upperBound, max(lowerBound, value))
    }
}

private extension ClosedRange where Bound == Int {
    func clamp(_ value: Int) -> Int {
        min(upperBound, max(lowerBound, value))
    }
}
