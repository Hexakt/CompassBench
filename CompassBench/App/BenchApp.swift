#if canImport(SwiftUI)
import SwiftUI
import CoreLocation

@main
struct CompassBenchApp: App {
    var body: some Scene { WindowGroup { BenchView() } }
}

/// Point de référence visé à chaque essai, fourni par Charles le 30/11/2026
/// (42°40'52.61"N 2°54'17.13"E).
enum ReferencePoint {
    static let name = "Château d'eau"
    static let lat = 42.681281
    static let lon = 2.904758
}

@MainActor
final class BenchModel: ObservableObject {
    @Published var plan = Battery.plan()
    @Published var position = 0
    @Published var trials: [Trial] = []
    @Published var targetKind: TargetKind = .landmark
    @Published var targetLatText = String(ReferencePoint.lat)
    @Published var targetLonText = String(ReferencePoint.lon)
    @Published var manualAzimuthText = ""
    @Published var note = ""
    @Published var countdown: Int?
    @Published var running = false
    @Published var progress = 0.0          // avancement de l'essai en cours, 0...1
    @Published var message = ""

    let sampler = Sampler()
    let camera = CameraService()

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("compassbench-trials.json")
    }

    init() { load(); sampler.start() }

    var current: (Gesture, Int)? { position < plan.count ? plan[position] : nil }

    /// Résumé de la cible, affiché sur l'écran de visée.
    var targetSummary: String {
        switch targetKind {
        case .landmark:
            if isReferencePoint { return "Cible : \(ReferencePoint.name)" }
            if let lat = parse(targetLatText), let lon = parse(targetLonText) {
                return String(format: "Cible : point %.5f, %.5f", lat, lon)
            }
            return "Cible : point à renseigner (⚙︎)"
        case .sun:
            return "Cible : soleil"
        case .manual:
            if let az = parse(manualAzimuthText) { return String(format: "Cible : azimut %.1f°", az) }
            return "Cible : azimut à renseigner (⚙︎)"
        }
    }

    /// Vrai si la cible saisie est le point de référence intégré.
    var isReferencePoint: Bool {
        guard targetKind == .landmark, let lat = parse(targetLatText), let lon = parse(targetLonText) else { return false }
        return abs(lat - ReferencePoint.lat) < 1e-6 && abs(lon - ReferencePoint.lon) < 1e-6
    }

    /// Coordonnées de la cible cartographiée, pour afficher la distance en direct.
    var landmarkCoordinates: (lat: Double, lon: Double)? {
        guard targetKind == .landmark, let lat = parse(targetLatText), let lon = parse(targetLonText) else { return nil }
        return (lat, lon)
    }

    func useReferencePoint() {
        targetKind = .landmark
        targetLatText = String(ReferencePoint.lat)
        targetLonText = String(ReferencePoint.lon)
    }

    var targetReady: Bool {
        switch targetKind {
        case .landmark: return parse(targetLatText) != nil && parse(targetLonText) != nil
        case .sun: return true
        case .manual: return parse(manualAzimuthText) != nil
        }
    }

    func runTrial() {
        guard let next = current, !running else { return }
        guard targetReady else { message = "Renseignez d'abord la cible (⚙︎)."; return }
        let (gesture, index) = next
        running = true
        progress = 0
        message = ""
        Task {
            for n in stride(from: 3, through: 1, by: -1) {
                countdown = n
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            countdown = nil
            sampler.beginTrial()
            let started = Date()
            let steps = Int(gesture.duration * 10)
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 100_000_000)
                progress = Double(step) / Double(steps)
            }
            let samples = sampler.endTrial()
            let loc = sampler.location
            let observer = loc.map { GeoPoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude,
                                              accuracy: $0.horizontalAccuracy) }
            let mid = samples.isEmpty ? nil : samples[samples.count / 2].unix
            let trial = Trial(
                gesture: gesture.rawValue, index: index, targetKind: targetKind.rawValue,
                observer: observer, target: targetPoint(), referenceAzimuth: manualAzimuth(),
                startedAt: started, midUnix: mid, note: note, samples: samples, zoom: camera.zoom,
                targetName: isReferencePoint ? ReferencePoint.name : nil)
            trials.append(trial)
            save()
            position += 1
            note = ""
            running = false
            progress = 0
            message = "Essai enregistré (\(samples.count) mesures)."
        }
    }

    private func targetPoint() -> GeoPoint? {
        guard targetKind == .landmark,
              let lat = parse(targetLatText), let lon = parse(targetLonText) else { return nil }
        return GeoPoint(lat: lat, lon: lon, accuracy: nil)
    }
    private func manualAzimuth() -> Double? {
        targetKind == .manual ? parse(manualAzimuthText) : nil
    }
    private func parse(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    func resetAll() { trials = []; position = 0; save() }

    func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        if let data = try? enc.encode(trials) { try? data.write(to: fileURL, options: .atomic) }
    }
    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        trials = (try? dec.decode([Trial].self, from: data)) ?? []
        position = min(trials.count, plan.count)
    }
    var exportURL: URL { fileURL }
}
#endif
