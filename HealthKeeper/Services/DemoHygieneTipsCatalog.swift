//
//  DemoHygieneTipsCatalog.swift
//  HealthKeeper
//

import Foundation

enum DemoHygieneTipsCatalog {
    static let bundleSubdirectory = "DemoHygieneTips"
    static let namePrefix = "hygiene_demo_"
    static let expectedCount = 8

    private static let allowedExtensions = ["jpg", "jpeg", "png", "webp", "heic"]

    static func imageURLsInDisplayOrder() -> [URL] {
        let indexed = (1...expectedCount).compactMap { urlForDemoIndex($0) }
        if indexed.count == expectedCount {
            return indexed
        }
        if let folderURLs = urlsFromSubdirectory(), folderURLs.count >= indexed.count {
            return folderURLs
        }
        let flat = urlsFromFlatBundle()
        return flat.isEmpty ? indexed : flat
    }

    private static func urlForDemoIndex(_ index: Int) -> URL? {
        let base = String(format: "\(namePrefix)%02d", index)
        for ext in allowedExtensions {
            if let url = Bundle.main.url(forResource: base, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    private static func urlsFromSubdirectory() -> [URL]? {
        guard let base = Bundle.main.resourceURL?.appendingPathComponent(bundleSubdirectory, isDirectory: true),
              FileManager.default.fileExists(atPath: base.path),
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: base,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              )
        else {
            return nil
        }
        return sortAndFilter(urls)
    }

    private static func urlsFromFlatBundle() -> [URL] {
        let urls = allowedExtensions.flatMap { ext in
            Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
        }
        return sortAndFilter(urls.filter { $0.lastPathComponent.hasPrefix(namePrefix) })
    }

    private static func sortAndFilter(_ urls: [URL]) -> [URL] {
        urls
            .filter { allowedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}
