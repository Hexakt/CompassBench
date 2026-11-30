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
            MotionGuide(model: model)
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
                if let phase = model.currentPhase {
                    HStack(alignment: .firstTextBaseline) {
                        Text(phase.motion.title.uppercased())
                            .font(.headline)
                            .foregroundStyle(PhaseBar.color(phase.motion))
                        Spacer()
                        Text("\(Int(model.phaseRemaining.rounded(.up))) s")
                            .font(.title2.bold()).monospacedDigit()
                    }
                    Text(phase.motion.instruction).font(.footnote)
                } else {
                    Text("Appuyez sur « Lancer l'essai » : chaque phase est annoncée par un bip et une vibration.")
                        .font(.footnote)
                }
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
            if let gesture = model.current?.0 {
                PhaseBar(phases: gesture.phases, elapsed: model.elapsed)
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

#if canImport(SwiftUI) && canImport(UIKit)
extension BenchModel {
    /// Phase en cours de l'essai, nil hors essai.
    var currentPhase: Phase? {
        guard let i = phaseIndex, let gesture = current?.0, i < gesture.phases.count else { return nil }
        return gesture.phases[i]
    }
}

/// Barre d'avancement découpée par phases : chaque segment a la largeur de sa durée,
/// sa couleur indique s'il faut bouger (orange) ou rester immobile (vert).
struct PhaseBar: View {
    let phases: [Phase]
    let elapsed: Double

    static func color(_ motion: Motion) -> Color {
        if motion == .aim { return .green }
        if motion == .start { return .gray }
        return .orange
    }

    var body: some View {
        let total = max(0.001, phases.reduce(0) { $0 + $1.duration })
        let gap: CGFloat = 2
        GeometryReader { geo in
            let usable = max(0, geo.size.width - gap * CGFloat(max(0, phases.count - 1)))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: gap) {
                    ForEach(Array(phases.enumerated()), id: \.offset) { i, phase in
                        let begin = phases.prefix(i).reduce(0) { $0 + $1.duration }
                        let fill = min(1, max(0, (elapsed - begin) / phase.duration))
                        let width = usable * CGFloat(phase.duration / total)
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Self.color(phase.motion).opacity(0.3))
                            Rectangle().fill(Self.color(phase.motion)).frame(width: width * CGFloat(fill))
                        }
                        .frame(width: width, height: 10)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                HStack(spacing: gap) {
                    ForEach(Array(phases.enumerated()), id: \.offset) { _, phase in
                        Text("\(phase.motion.shortTitle) \(Int(phase.duration)) s")
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(width: usable * CGFloat(phase.duration / total), alignment: .leading)
                    }
                }
            }
        }
        .frame(height: 28)
    }
}

/// Guide visuel du mouvement, au centre de l'écran de visée.
/// Cercles : un point tourne dans le sens haut, droite, bas, gauche, au rythme demandé.
/// Huit : le point parcourt un huit couché. Les autres phases affichent une icône.
struct MotionGuide: View {
    @ObservedObject var model: BenchModel

    var body: some View {
        if model.running, let motion = model.currentPhase?.motion {
            Group {
                if let period = motion.guidePeriod {
                    TimelineView(.animation) { context in
                        let t = context.date.timeIntervalSinceReferenceDate
                        let point = Self.position(motion: motion, angle: 2 * Double.pi * t / period)
                        ZStack {
                            Self.track(motion: motion)
                                .stroke(Color.yellow.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            Circle()
                                .fill(Color.yellow)
                                .frame(width: 22, height: 22)
                                .shadow(radius: 3)
                                .offset(x: point.x, y: point.y)
                        }
                        .frame(width: 220, height: 220)
                    }
                } else if motion == .aim {
                    Circle().stroke(Color.green, lineWidth: 3).frame(width: 150, height: 150)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: motion == .ground ? "arrow.down.circle.fill" : "figure.stand")
                            .font(.system(size: 64))
                        Text(motion.title).font(.headline)
                    }
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
                    .offset(y: -150)
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// Position du point guide, relative au centre (y vers le bas à l'écran).
    static func position(motion: Motion, angle a: Double) -> CGPoint {
        if motion == .figure8 { return CGPoint(x: 90 * sin(a), y: 45 * sin(2 * a)) }
        return CGPoint(x: 70 * sin(a), y: -70 * cos(a))   // départ en haut, sens horaire
    }

    static func track(motion: Motion) -> Path {
        var path = Path()
        let center = CGPoint(x: 110, y: 110)
        for k in 0...120 {
            let p = position(motion: motion, angle: 2 * Double.pi * Double(k) / 120)
            let q = CGPoint(x: center.x + p.x, y: center.y + p.y)
            if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        return path
    }
}
#endif
