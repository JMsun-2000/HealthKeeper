//
//  AnnotatedImageView.swift
//  HealthKeeper
//

import SwiftUI

struct AnnotatedImageView: View {
    let image: UIImage
    let detections: [DetectedObject]

    var body: some View {
        GeometryReader { geometry in
            let fitted = aspectFitRect(imageSize: image.size, in: geometry.size)

            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geometry.size.width, height: geometry.size.height)

                ForEach(detections) { detection in
                    let rect = mapNormalized(detection.boundingBox, to: fitted)
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .stroke(color(for: detection.label), lineWidth: 3)
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)

                        Text("\(detection.label) \(Int(detection.confidence * 100))%")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(color(for: detection.label).opacity(0.85))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .offset(x: rect.minX, y: max(rect.minY - 22, fitted.minY))
                    }
                }
            }
        }
    }

    private func color(for label: String) -> Color {
        switch label {
        case "蛀牙": .orange
        case "牙菌斑": .yellow
        case "食物残渣": .brown
        case "牙龈出血": .red
        case "牙结石": .mint
        case "眼睛": .blue
        case "鼻子": .purple
        case "嘴唇": .pink
        default: .green
        }
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(origin: .zero, size: container)
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2
        )
        return CGRect(origin: origin, size: size)
    }

    private func mapNormalized(_ box: CGRect, to fitted: CGRect) -> CGRect {
        CGRect(
            x: fitted.minX + box.minX * fitted.width,
            y: fitted.minY + box.minY * fitted.height,
            width: box.width * fitted.width,
            height: box.height * fitted.height
        )
    }
}
