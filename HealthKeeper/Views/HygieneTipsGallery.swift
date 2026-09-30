//
//  HygieneTipsGallery.swift
//  HealthKeeper
//

import SwiftUI

private struct HygieneTipPhoto: Identifiable {
    let id = UUID()
    /// Name in Assets.xcassets; add images named `hygiene_tip_1`, etc. when ready.
    let assetName: String
    let systemFallback: String
}

private let hygieneTipPhotos: [HygieneTipPhoto] = [
    HygieneTipPhoto(assetName: "hygiene_tip_1", systemFallback: "toothbrush"),
    HygieneTipPhoto(assetName: "hygiene_tip_2", systemFallback: "drop.fill"),
    HygieneTipPhoto(assetName: "hygiene_tip_3", systemFallback: "leaf.fill"),
    HygieneTipPhoto(assetName: "hygiene_tip_4", systemFallback: "heart.fill"),
]

struct HygieneTipsGallery: View {
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(hygieneTipPhotos) { photo in
                HygieneTipThumbnail(photo: photo)
            }
        }
    }
}

private struct HygieneTipThumbnail: View {
    let photo: HygieneTipPhoto

    var body: some View {
        Group {
            if UIImage(named: photo.assetName) != nil {
                Image(photo.assetName)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    Image(systemName: photo.systemFallback)
                        .font(.title)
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

#Preview {
    HygieneTipsGallery()
}
