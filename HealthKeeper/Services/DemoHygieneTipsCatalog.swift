//
//  DemoHygieneTipsCatalog.swift
//  HealthKeeper
//

import Foundation
import UIKit

enum DemoHygieneTipsCatalog {
    static let bundleSubdirectory = "DemoHygieneTips"
    static let namePrefix = "hygiene_demo_"
    static let expectedCount = 8

    private static let allowedExtensions = ["jpg", "jpeg", "png", "webp", "heic"]

    /// Asset catalog names: `HygieneDemo01` … `HygieneDemo08` (most reliable in the app bundle).
    static func assetName(forDemoIndex index: Int) -> String {
        String(format: "HygieneDemo%02d", index)
    }

    static func uiImage(forDemoIndex index: Int) -> UIImage? {
        guard (1...expectedCount).contains(index) else { return nil }
        if let image = UIImage(named: assetName(forDemoIndex: index)) {
            return image
        }
        guard let url = resolvedURL(forDemoIndex: index) else { return nil }
        return BundleImageLoader.uiImage(at: url)
    }

    /// Ordered demo indices that have a loadable image (assets and/or bundle files).
    static func demoIndicesInDisplayOrder() -> [Int] {
        (1...expectedCount).filter { uiImage(forDemoIndex: $0) != nil }
    }

    static func resolvedURL(forDemoIndex index: Int) -> URL? {
        let base = String(format: "\(namePrefix)%02d", index)

        for ext in allowedExtensions {
            if let url = Bundle.main.url(forResource: base, withExtension: ext) {
                return url
            }
            if let url = Bundle.main.url(
                forResource: base,
                withExtension: ext,
                subdirectory: bundleSubdirectory
            ) {
                return url
            }
        }

        for url in allBundledDemoFileURLs() {
            if demoIndex(from: url.lastPathComponent) == index {
                return url
            }
        }
        return nil
    }

    private static func allBundledDemoFileURLs() -> [URL] {
        guard let resourceRoot = Bundle.main.resourceURL else { return [] }
        var found: [URL] = []
        scanForDemoFiles(in: resourceRoot, collected: &found)
        return found.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    private static func scanForDemoFiles(in directory: URL, collected: inout [URL]) {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for entry in entries {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                scanForDemoFiles(in: entry, collected: &collected)
                continue
            }
            guard demoIndex(from: entry.lastPathComponent) != nil else { continue }
            collected.append(entry)
        }
    }

    private static func demoIndex(from fileName: String) -> Int? {
        let base = (fileName as NSString).deletingPathExtension
        guard base.hasPrefix(namePrefix) else { return nil }
        let suffix = base.dropFirst(namePrefix.count)
        guard suffix.count == 2, let index = Int(suffix) else { return nil }
        return (1...expectedCount).contains(index) ? index : nil
    }
}
