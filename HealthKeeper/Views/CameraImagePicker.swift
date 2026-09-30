//
//  CameraImagePicker.swift
//  HealthKeeper
//

import SwiftUI
import UIKit

struct CameraImagePicker: UIViewControllerRepresentable {
    var useFrontCamera: Bool = true
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> CameraHostViewController {
        let host = CameraHostViewController(
            useFrontCamera: useFrontCamera,
            onCancel: onCancel
        )
        host.pickerDelegate = context.coordinator
        return host
    }

    func updateUIViewController(_ uiViewController: CameraHostViewController, context: Context) {
        uiViewController.pickerDelegate = context.coordinator
        uiViewController.setUseFrontCamera(useFrontCamera)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage) -> Void
        let onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            } else {
                onCancel()
            }
        }
    }
}

// MARK: - Host with flash control

final class CameraHostViewController: UIViewController {
    private var useFrontCamera: Bool
    private let onCancel: () -> Void

    weak var pickerDelegate: (UIImagePickerControllerDelegate & UINavigationControllerDelegate)?

    private let imagePicker = UIImagePickerController()
    private var flashMode: UIImagePickerController.CameraFlashMode = .off
    private var flashButton: UIButton?
    private let controlsOverlay = CameraControlsOverlayView()

    init(useFrontCamera: Bool, onCancel: @escaping () -> Void) {
        self.useFrontCamera = useFrontCamera
        self.onCancel = onCancel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        imagePicker.sourceType = .camera
        imagePicker.cameraCaptureMode = .photo
        imagePicker.allowsEditing = false
        imagePicker.showsCameraControls = false
        applyCameraDevice()

        controlsOverlay.onCapture = { [weak self] in
            self?.imagePicker.takePicture()
        }
        controlsOverlay.onCancel = { [weak self] in
            self?.onCancel()
        }

        addChild(imagePicker)
        imagePicker.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imagePicker.view)
        NSLayoutConstraint.activate([
            imagePicker.view.topAnchor.constraint(equalTo: view.topAnchor),
            imagePicker.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            imagePicker.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imagePicker.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        imagePicker.didMove(toParent: self)

        imagePicker.cameraOverlayView = controlsOverlay

        installFlashButtonIfNeeded()
        applyFlashMode()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        controlsOverlay.frame = imagePicker.view.bounds
        if let flashButton {
            view.bringSubviewToFront(flashButton)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        imagePicker.delegate = pickerDelegate
        applyFlashMode()
        refreshFlashButtonVisibility()
    }

    func setUseFrontCamera(_ useFront: Bool) {
        guard useFrontCamera != useFront else { return }
        useFrontCamera = useFront
        applyCameraDevice()
        refreshFlashButtonVisibility()
        applyFlashMode()
    }

    private func applyCameraDevice() {
        let device: UIImagePickerController.CameraDevice = useFrontCamera ? .front : .rear
        guard UIImagePickerController.isCameraDeviceAvailable(device) else { return }
        imagePicker.cameraDevice = device
    }

    private func currentCameraDevice() -> UIImagePickerController.CameraDevice {
        useFrontCamera ? .front : .rear
    }

    private func isFlashAvailable() -> Bool {
        UIImagePickerController.isFlashAvailable(for: currentCameraDevice())
    }

    private func installFlashButtonIfNeeded() {
        guard flashButton == nil else { return }

        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.tintColor = .white
        button.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        button.layer.cornerRadius = 22
        button.addTarget(self, action: #selector(toggleFlash), for: .touchUpInside)
        button.accessibilityLabel = "闪光灯"
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
            button.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            button.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
        ])
        flashButton = button
        updateFlashButtonAppearance()
    }

    private func refreshFlashButtonVisibility() {
        guard let button = flashButton else { return }
        let available = isFlashAvailable()
        button.isHidden = !available
        button.isEnabled = available
        if available {
            applyFlashMode()
        }
    }

    private func applyFlashMode() {
        guard isFlashAvailable() else {
            imagePicker.cameraFlashMode = .off
            return
        }
        imagePicker.cameraFlashMode = flashMode
        updateFlashButtonAppearance()
    }

    @objc private func toggleFlash() {
        flashMode = flashMode == .off ? .on : .off
        applyFlashMode()
    }

    private func updateFlashButtonAppearance() {
        guard let button = flashButton else { return }
        let symbolName = flashMode == .on ? "bolt.fill" : "bolt.slash.fill"
        let image = UIImage(systemName: symbolName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold))
        button.setImage(image, for: .normal)
        button.accessibilityValue = flashMode == .on ? "开" : "关"
    }
}

// MARK: - Custom shutter / cancel (replaces system camera controls)

private final class CameraControlsOverlayView: UIView {
    var onCapture: (() -> Void)?
    var onCancel: (() -> Void)?

    private let cancelButton = UIButton(type: .system)
    private let captureButton = UIButton(type: .custom)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = true
        backgroundColor = .clear

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .regular)
        cancelButton.tintColor = .white
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        addSubview(cancelButton)

        captureButton.translatesAutoresizingMaskIntoConstraints = false
        captureButton.backgroundColor = .white
        captureButton.layer.cornerRadius = 36
        captureButton.layer.borderWidth = 4
        captureButton.layer.borderColor = UIColor.white.withAlphaComponent(0.85).cgColor
        captureButton.accessibilityLabel = "拍照"
        captureButton.addTarget(self, action: #selector(captureTapped), for: .touchUpInside)
        addSubview(captureButton)

        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            cancelButton.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),

            captureButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            captureButton.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -24),
            captureButton.widthAnchor.constraint(equalToConstant: 72),
            captureButton.heightAnchor.constraint(equalToConstant: 72),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    @objc private func captureTapped() {
        onCapture?()
    }

    @objc private func cancelTapped() {
        onCancel?()
    }
}
