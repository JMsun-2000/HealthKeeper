//
//  HygieneTipsGallery.swift
//  HealthKeeper
//

import ImageIO
import SwiftUI

struct HygieneTipsGallery: View {
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    private var demoIndices: [Int] {
        Array(1...DemoHygieneTipsCatalog.expectedCount)
    }

    var body: some View {
        if DemoHygieneTipsCatalog.demoIndicesInDisplayOrder().isEmpty {
            ContentUnavailableView(
                "暂无图片",
                systemImage: "photo.on.rectangle.angled",
                description: Text("请将演示图片放在 DemoHygieneTips 文件夹。")
            )
            .frame(minHeight: 160)
        } else {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(demoIndices, id: \.self) { index in
                    HygieneTipThumbnail(demoIndex: index)
                }
            }
            .padding(.bottom, 16)
        }
    }
}

struct HygieneTipThumbnail: View {
    let demoIndex: Int

    var body: some View {
        Group {
            if let uiImage = DemoHygieneTipsCatalog.uiImage(forDemoIndex: demoIndex) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    VStack(spacing: 4) {
                        Image(systemName: "photo")
                            .font(.title)
                        Text(DemoHygieneTipsCatalog.assetName(forDemoIndex: demoIndex))
                            .font(.caption2)
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(.separator).opacity(0.35), lineWidth: 0.5)
        }
    }
}

enum BundleImageLoader {
    static func uiImage(at url: URL) -> UIImage? {
        if let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
            return image
        }
        if let bundleURL = bundledResourceURL(matching: url.lastPathComponent) {
            if let image = UIImage(contentsOfFile: bundleURL.path) {
                return image
            }
            if let data = try? Data(contentsOf: bundleURL), let image = UIImage(data: data) {
                return image
            }
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private static func bundledResourceURL(matching fileName: String) -> URL? {
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        if let url = Bundle.main.url(forResource: base, withExtension: ext) {
            return url
        }
        return Bundle.main.url(
            forResource: base,
            withExtension: ext,
            subdirectory: DemoHygieneTipsCatalog.bundleSubdirectory
        )
    }
}

#Preview {
    ScrollView {
        HygieneTipsGallery()
            .padding()
    }
    .frame(height: 320)
}
