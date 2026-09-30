//
//  DetectionTuningPopover.swift
//  HealthKeeper
//

import SwiftUI
import UIKit

struct DetectionTuningPopover: View {
    @Bindable var viewModel: ScanViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("检测参数")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("最低置信度")
                    Spacer()
                    Text(String(format: "%.2f", viewModel.minConfidence))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                IOSSlider(
                    value: $viewModel.minConfidence,
                    range: DetectionTuningPreferences.minConfidenceRange
                ) {
                    viewModel.applyTuning()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("最多框数")
                    Spacer()
                    Text("\(viewModel.maxDetections)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                IOSSlider(
                    value: Binding(
                        get: { Float(viewModel.maxDetections) },
                        set: { viewModel.maxDetections = Int($0.rounded()) }
                    ),
                    range: Float(DetectionTuningPreferences.maxDetectionsRange.lowerBound)...Float(
                        DetectionTuningPreferences.maxDetectionsRange.upperBound
                    ),
                    step: 1
                ) {
                    viewModel.applyTuning()
                }
            }
        }
        .padding(16)
        .frame(minWidth: 260)
    }
}

struct IOSSlider: UIViewRepresentable {
    @Binding var value: Float
    var range: ClosedRange<Float>
    var step: Float = 0
    var onEditingChanged: () -> Void

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider(frame: .zero)
        slider.minimumValue = range.lowerBound
        slider.maximumValue = range.upperBound
        slider.addTarget(
            context.coordinator,
            action: #selector(Coordinator.valueChanged(_:)),
            for: .valueChanged
        )
        return slider
    }

    func updateUIView(_ uiView: UISlider, context: Context) {
        context.coordinator.parent = self
        if step > 0 {
            uiView.value = snap(uiView.value)
        }
        if abs(uiView.value - value) > 0.0001 {
            uiView.value = value
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    private func snap(_ raw: Float) -> Float {
        guard step > 0 else { return raw }
        let steps = round((raw - range.lowerBound) / step)
        return min(range.upperBound, max(range.lowerBound, range.lowerBound + steps * step))
    }

    final class Coordinator: NSObject {
        var parent: IOSSlider

        init(parent: IOSSlider) {
            self.parent = parent
        }

        @objc func valueChanged(_ sender: UISlider) {
            var next = sender.value
            if parent.step > 0 {
                next = parent.snap(next)
                sender.value = next
            }
            parent.value = next
            parent.onEditingChanged()
        }
    }
}
