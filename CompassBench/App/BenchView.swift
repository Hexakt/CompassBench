#if canImport(SwiftUI) && canImport(UIKit)
import CoreLocation
import SwiftUI
import UIKit

/// Écran principal : la caméra plein écran avec un réticule au centre.
/// Tout le déroulé d'un essai se fait ici, sans quitter la visée.
struct BenchView: View {
    @StateObject private var model = BenchModel()
    @State private var showSettings = false

    var body: some View {
        ZStack {
            CameraPreview(session: model.camera.session).ignoresSafeArea()
            Crosshair()
            VStack(spacing: 8) {
                TopPanel(model: model)
                Spacer()
                BottomPanel(model: model, showSettings: $showSettings)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            if let c = model.countdown {
                Text("\(c)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(radius: 6)
                    .offset(y: -130)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            model.camera.start()
            UIApplication.shared.isIdleTimerDisabled = true
            if !model.targetReady { showSettings = true }
        }
        .onDisappear {
            model.camera.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
    }
}

// MARK: - Haut : consigne de l'essai et mesures en direct

private struct TopPanel: View {
    @ObservedObject var model: BenchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let next = model.current {
                let (gesture, index) = next
                Text("Essai \(model.position + 1)/\(model.plan.count) · \(gesture.rawValue) n°\(index) · \(gesture.title)")
                    .font(.subheadline.bold())
                Text(gesture.instruction).font(.footnote)
            } else {
                Text("Batterie terminée. Exportez les données (⚙︎).").font(.subheadline.bold())
            }
            HStack(spacing: 6) {
                Text(model.targetSummary)
                if let c = model.landmarkCoordinates {
                    DistanceLabel(sampler: model.sampler, lat: c.lat, lon: c.lon)
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            LiveStrip(sampler: model.sampler)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Distance en direct jusqu'à la cible cartographiée. Au-delà de 300 m, l'erreur GPS
/// de quelques mètres n'influence presque pas l'azimut de référence.
private struct DistanceLabel: View {
    @ObservedObject var sampler: Sampler
    let lat: Double
    let lon: Double

    var body: some View {
        if let here = sampler.location {
            let d = here.distance(from: CLLocation(latitude: lat, longitude: lon))
            Text(d >= 1000 ? String(format: "· %.2f km", d / 1000) : String(format: "· %.0f m", d))
                .foregroundStyle(d < 300 ? Color.orange : Color.secondary)
        } else {
            Text("· distance : GPS en attente")
        }
    }
}

/// Mesures en direct, observées directement sur le Sampler pour se rafraîchir.
private struct LiveStrip: View {
    @ObservedObject var sampler: Sampler

    var body: some View {
        HStack(spacing: 12) {
            value("Précision", sampler.liveAccuracy, "±%.0f°")
            value("Azimut", sampler.liveBearing, "%.1f°")
            value("Élévation", sampler.liveElevation, "%.0f°")
            HStack(spacing: 4) {
                Circle().fill(stabilityColor).frame(width: 10, height: 10)
                Text(stabilityLabel).font(.caption2)
            }
        }
        .monospacedDigit()
    }

    private func value(_ label: String, _ v: Double?, _ format: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(v.map { String(format: format, $0) } ?? "—").font(.caption.bold())
        }
    }

    // Seuils indicatifs de vitesse de rotation (rad/s).
    private var stabilityColor: Color {
        guard let r = sampler.liveRotation else { return .gray }
        if r < 0.15 { return .green }
        if r < 0.5 { return .orange }
        return .red
    }
    private var stabilityLabel: String {
        guard let r = sampler.liveRotation else { return "—" }
        if r < 0.15 { return "Stable" }
        if r < 0.5 { return "Bouge" }
        return "Trop rapide"
    }
}

// MARK: - Bas : zoom, avancement et lancement

private struct BottomPanel: View {
    @ObservedObject var model: BenchModel
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 8) {
            if model.running && model.countdown == nil {
                ProgressView(value: model.progress)
                    .tint(.white)
                Text("Enregistrement… gardez le réticule sur la cible.").font(.caption)
            }
            if !model.message.isEmpty {
                Text(model.message).font(.caption)
            }
            HStack(spacing: 12) {
                ZoomBar(camera: model.camera)
                Spacer()
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill").font(.title2)
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .disabled(model.running)
            }
            Button {
                model.runTrial()
            } label: {
                Text(model.running ? "Essai en cours…" : "Lancer l'essai")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.running || model.current == nil)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ZoomBar: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        HStack(spacing: 6) {
            ForEach([1.0, 2.0, 5.0], id: \.self) { z in
                Button {
                    camera.setZoom(z)
                } label: {
                    Text("\(Int(z))×")
                        .font(.footnote.bold())
                        .frame(width: 40, height: 32)
                        .background(abs(camera.zoom - z) < 0.05 ? Color.yellow.opacity(0.9) : Color.black.opacity(0.4),
                                    in: Capsule())
                        .foregroundStyle(abs(camera.zoom - z) < 0.05 ? Color.black : Color.white)
                }
            }
            if let error = camera.error {
                Text(error).font(.caption2).foregroundStyle(.red)
            }
        }
    }
}

// MARK: - Réglages : cible, note et données

private struct SettingsSheet: View {
    @ObservedObject var model: BenchModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Cible de référence") {
                    Picker("Type", selection: $model.targetKind) {
                        Text("Point cartographié").tag(TargetKind.landmark)
                        Text("Soleil").tag(TargetKind.sun)
                        Text("Azimut connu").tag(TargetKind.manual)
                    }
                    switch model.targetKind {
                    case .landmark:
                        Button("Utiliser le \(ReferencePoint.name) (référence)") { model.useReferencePoint() }
                            .disabled(model.isReferencePoint)
                        TextField("Latitude de la cible", text: $model.targetLatText)
                            .keyboardType(.numbersAndPunctuation)
                        TextField("Longitude de la cible", text: $model.targetLonText)
                            .keyboardType(.numbersAndPunctuation)
                        Text("Votre position et l'heure sont enregistrées automatiquement.")
                            .font(.caption).foregroundStyle(.secondary)
                    case .sun:
                        Text("Ne regardez jamais le soleil directement : visez-le uniquement à travers l'écran. L'azimut solaire est calculé à l'analyse.")
                            .font(.caption).foregroundStyle(.secondary)
                    case .manual:
                        TextField("Azimut connu, en degrés", text: $model.manualAzimuthText)
                            .keyboardType(.numbersAndPunctuation)
                    }
                }
                Section("Note pour le prochain essai") {
                    TextField("Distance, obstacle, conditions…", text: $model.note)
                }
                Section("Données") {
                    Text("Essais enregistrés : \(model.trials.count) / \(model.plan.count)")
                    ShareLink("Exporter le JSON", item: model.exportURL)
                    Button("Tout effacer", role: .destructive) { model.resetAll() }
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Viser") { dismiss() }
                }
            }
        }
    }
}
#endif
