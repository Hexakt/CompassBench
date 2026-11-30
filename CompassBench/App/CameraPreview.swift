#if canImport(SwiftUI) && canImport(AVFoundation)
import AVFoundation
import SwiftUI

/// Aperçu caméra plein écran. Le remplissage (aspect fill) recadre les bords
/// mais garde le centre : le réticule au centre de l'écran vise bien l'axe optique.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

/// Réticule fin au centre de l'écran : croix interrompue et petit cercle,
/// avec contour sombre pour rester lisible sur le ciel comme sur la végétation.
struct Crosshair: View {
    var body: some View {
        ZStack {
            reticle.stroke(Color.black.opacity(0.6), lineWidth: 3)
            reticle.stroke(Color.white, lineWidth: 1)
            Circle().fill(Color.red).frame(width: 3, height: 3)
        }
        .frame(width: 120, height: 120)
        .allowsHitTesting(false)
    }

    private var reticle: Path {
        var p = Path()
        let c: CGFloat = 60, gap: CGFloat = 8, len: CGFloat = 50
        p.move(to: CGPoint(x: c - len, y: c)); p.addLine(to: CGPoint(x: c - gap, y: c))
        p.move(to: CGPoint(x: c + gap, y: c)); p.addLine(to: CGPoint(x: c + len, y: c))
        p.move(to: CGPoint(x: c, y: c - len)); p.addLine(to: CGPoint(x: c, y: c - gap))
        p.move(to: CGPoint(x: c, y: c + gap)); p.addLine(to: CGPoint(x: c, y: c + len))
        p.addEllipse(in: CGRect(x: c - 20, y: c - 20, width: 40, height: 40))
        return p
    }
}
#endif
