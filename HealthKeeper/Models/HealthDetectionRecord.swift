//
//  HealthDetectionRecord.swift
//  HealthKeeper
//

import Foundation

struct HealthDetectionSummary: Codable, Sendable, Hashable {
    let label: String
    let confidence: Float
}

struct HealthDetectionRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let capturedAt: Date
    let scanKindRaw: String
    let detectionSummaries: [HealthDetectionSummary]
    let usedDemoData: Bool
    let thumbnailFileName: String?

    var scanKind: ScanKind? {
        ScanKind(rawValue: scanKindRaw)
    }
}
