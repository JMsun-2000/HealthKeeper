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

    private var imageURLs: [URL] {
        DemoHygieneTipsCatalog.imageURLsInDisplayOrder()
    }

    var body: some View {
        Group {
            if imageURLs.isEmpty {
                ContentUnavailableView(
                    "暂无图片",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("请将演示图片放在 DemoHygieneTips 文件夹。")
                )
                .frame(minHeight: 160)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(imageURLs, id: \.path) { url in
                        HygieneTipThumbnail(fileURL: url)
                    }
                }
            }
        }
    }
}

struct HygieneTipThumbnail: View {
    let fileURL: URL

    var body: some View {
        Group {
            if let uiImage = BundleImageLoader.uiImage(at: fileURL) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    VStack(spacing: 4) {
                        Image(systemName: "photo")
                            .font(.title)
                        Text(fileURL.lastPathComponent)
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
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

#Preview {
    ScrollView {
        HygieneTipsGallery()
            .padding()
    }
    .frame(height: 320)
}
