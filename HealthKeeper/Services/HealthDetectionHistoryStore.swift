//
//  HealthDetectionHistoryStore.swift
//  HealthKeeper
//

import Foundation
import UIKit

@MainActor
@Observable
final class HealthDetectionHistoryStore {
    static let shared = HealthDetectionHistoryStore()

    static let maxRecordCount = 10

    private(set) var records: [HealthDetectionRecord] = []

    private let recordsFileName = "records.json"
    private let folderName = "HealthDetectionHistory"

    private init() {
        loadRecords()
    }

    func addRecord(
        kind: ScanKind,
        image: UIImage,
        detections: [DetectedObject],
        usedDemoData: Bool
    ) {
        let id = UUID()
        let thumbnailFileName = saveThumbnail(image, recordID: id)

        let record = HealthDetectionRecord(
            id: id,
            capturedAt: Date(),
            scanKindRaw: kind.rawValue,
            detectionSummaries: detections.map {
                HealthDetectionSummary(label: $0.label, confidence: $0.confidence)
            },
            usedDemoData: usedDemoData,
            thumbnailFileName: thumbnailFileName
        )

        var updated = [record] + records
        if updated.count > Self.maxRecordCount {
            let removed = updated.suffix(from: Self.maxRecordCount)
            for old in removed {
                deleteThumbnail(named: old.thumbnailFileName)
            }
            updated = Array(updated.prefix(Self.maxRecordCount))
        }

        records = updated
        persistRecords(updated)
    }

    func thumbnailURL(for record: HealthDetectionRecord) -> URL? {
        guard let name = record.thumbnailFileName else { return nil }
        let url = historyDirectory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func reload() {
        loadRecords()
    }

    func deleteRecord(id: UUID) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        let removed = records[index]
        deleteThumbnail(named: removed.thumbnailFileName)
        records.remove(at: index)
        persistRecords(records)
    }

    private var historyDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(folderName, isDirectory: true)
    }

    private var recordsFileURL: URL {
        historyDirectory.appendingPathComponent(recordsFileName)
    }

    private func ensureDirectory() {
        let url = historyDirectory
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func loadRecords() {
        ensureDirectory()
        guard let data = try? Data(contentsOf: recordsFileURL),
              let decoded = try? JSONDecoder().decode([HealthDetectionRecord].self, from: data)
        else {
            records = []
            return
        }
        records = decoded
    }

    private func persistRecords(_ records: [HealthDetectionRecord]) {
        ensureDirectory()
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: recordsFileURL, options: [.atomic])
    }

    private func saveThumbnail(_ image: UIImage, recordID: UUID) -> String? {
        ensureDirectory()
        let scaled = Self.scaledThumbnail(from: image, maxPixel: 240)
        guard let data = scaled.jpegData(compressionQuality: 0.72) else { return nil }
        let fileName = "\(recordID.uuidString).jpg"
        let url = historyDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic])
            return fileName
        } catch {
            return nil
        }
    }

    private func deleteThumbnail(named fileName: String?) {
        guard let fileName else { return }
        let url = historyDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    private static func scaledThumbnail(from image: UIImage, maxPixel: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(maxPixel / size.width, maxPixel / size.height, 1)
        if scale >= 1 { return image }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
