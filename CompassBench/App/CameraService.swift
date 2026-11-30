#if canImport(AVFoundation) && canImport(UIKit)
import AVFoundation
import Combine
import UIKit

/// Caméra arrière pour la visée uniquement (aucune photo n'est prise).
/// Adapté de SmokeSignalIOS/Services/CameraService.swift.
/// La configuration tourne sur une file série, jamais sur le fil de l'interface.
final class CameraService: NSObject, ObservableObject, @unchecked Sendable {
    let session = AVCaptureSession()
    @Published private(set) var ready = false
    @Published private(set) var error: String?
    @Published private(set) var zoom = 1.0

    private let queue = DispatchQueue(label: "fr.paperbolt.compassbench.camera")
    private var device: AVCaptureDevice?
    private var configured = false

    func start() {
        error = nil
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { self.configureAndStart() }
                    else { self.error = "Autorisez la caméra dans Réglages pour viser." }
                }
            }
        default:
            error = "Autorisez la caméra dans Réglages pour viser."
        }
    }

    private func configureAndStart() {
        queue.async {
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { self.error = "Caméra indisponible." }
                    return
                }
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.device = device
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { self.ready = true }
        }
    }

    func stop() {
        ready = false
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// Zoom numérique de la caméra grand-angle (1× à 5×), pour viser précisément une cible lointaine.
    func setZoom(_ desired: Double) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                let actual = min(CGFloat(max(1, desired)), device.activeFormat.videoMaxZoomFactor)
                device.videoZoomFactor = actual
                device.unlockForConfiguration()
                DispatchQueue.main.async { self.zoom = Double(actual) }
            } catch {
                DispatchQueue.main.async { self.error = "Impossible de modifier le zoom." }
            }
        }
    }
}
#endif
