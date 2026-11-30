import Foundation

/// Un mouvement élémentaire, joué pendant une durée fixe à l'intérieur d'un essai.
public enum Motion: String, Codable, Sendable {
    case start        // position de départ commune, identique pour tous les essais
    case ground       // caméra vers le sol, téléphone à plat
    case slowCircles  // petits cercles lents, téléphone vertical, en suivant le point
    case fastCircles  // mêmes cercles, rapides (témoin négatif attendu)
    case figure8      // huit lent dans l'air
    case aim          // visée immobile sur la cible : la fenêtre analysée

    public var title: String {
        switch self {
        case .start: return "Position de départ"
        case .ground: return "Caméra vers le sol"
        case .slowCircles: return "Cercles lents"
        case .fastCircles: return "Cercles rapides"
        case .figure8: return "Huit lent"
        case .aim: return "Immobile sur la cible"
        }
    }

    public var shortTitle: String {
        switch self {
        case .start: return "Départ"
        case .ground: return "Sol"
        case .slowCircles: return "Cercles"
        case .fastCircles: return "Rapides"
        case .figure8: return "Huit"
        case .aim: return "Immobile"
        }
    }

    public var instruction: String {
        switch self {
        case .start:
            return "Bras le long du corps, écran contre la cuisse, sans bouger."
        case .ground:
            return "Téléphone à plat, écran vers le ciel, caméra vers le sol."
        case .slowCircles:
            return "Téléphone vertical vers la cible : faites de petits cercles en suivant le point (haut, droite, bas, gauche)."
        case .fastCircles:
            return "Même geste, mais rapide : suivez le point."
        case .figure8:
            return "Tracez un huit dans l'air en suivant le point, en faisant pivoter le poignet."
        case .aim:
            return "Posez le réticule sur la cible et ne bougez plus."
        }
    }

    /// Période du guide animé (s par tour), nil si le mouvement n'a pas de guide.
    public var guidePeriod: Double? {
        switch self {
        case .slowCircles: return 2
        case .fastCircles: return 0.5
        case .figure8: return 4
        default: return nil
        }
    }

    /// Vrai pour les phases où l'opérateur doit bouger.
    public var isMovement: Bool { self == .ground || guidePeriod != nil }
}

public struct Phase: Sendable {
    public let motion: Motion
    public let duration: Double
    public init(_ motion: Motion, _ duration: Double) { self.motion = motion; self.duration = duration }
}

/// Gestuelles comparées. Chacune commence par la même position de départ, pour
/// qu'un essai ne prépare pas le suivant, et finit par la même visée immobile.
/// Les variantes redondantes (visée 1 s / 3 s, trois sens de cercles) ont été
/// retirées : la durée de visée se compare hors ligne sur la phase immobile.
public enum Gesture: String, CaseIterable, Codable, Identifiable, Sendable {
    case fixed = "F"            // référence : visée directe
    case ground = "S"           // sol, puis visée
    case circles = "C"          // cercles lents, puis visée
    case groundCircles = "SC"   // sol puis cercles lents : la méthode actuelle de Charles
    case figure8 = "H"          // huit lent (calibration magnétomètre), puis visée
    case fastCircles = "R"      // cercles rapides, puis visée (témoin négatif)

    public var id: String { rawValue }

    public static let startDuration = 5.0
    public static let aimDuration = 10.0

    public var title: String {
        switch self {
        case .fixed: return "Visée directe"
        case .ground: return "Sol, puis visée"
        case .circles: return "Cercles lents, puis visée"
        case .groundCircles: return "Sol + cercles lents, puis visée"
        case .figure8: return "Huit lent, puis visée"
        case .fastCircles: return "Cercles rapides, puis visée"
        }
    }

    public var phases: [Phase] {
        let start = Phase(.start, Self.startDuration)
        let aim = Phase(.aim, Self.aimDuration)
        switch self {
        case .fixed: return [start, aim]
        case .ground: return [start, Phase(.ground, 3), aim]
        case .circles: return [start, Phase(.slowCircles, 12), aim]
        case .groundCircles: return [start, Phase(.ground, 3), Phase(.slowCircles, 12), aim]
        case .figure8: return [start, Phase(.figure8, 12), aim]
        case .fastCircles: return [start, Phase(.fastCircles, 4), aim]
        }
    }

    /// Durée totale, déduite des phases.
    public var duration: Double { phases.reduce(0) { $0 + $1.duration } }
}

public enum Battery {
    public static let repeats = 5
    /// Ordre mélangé mais reproductible, pour que la fatigue et la dérive ne biaisent pas
    /// systématiquement la même méthode.
    public static func plan(seed: UInt64 = 42) -> [(Gesture, Int)] {
        var items: [(Gesture, Int)] = []
        for g in Gesture.allCases { for i in 1...repeats { items.append((g, i)) } }
        var state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
        for i in stride(from: items.count - 1, to: 0, by: -1) {
            let j = Int(next() % UInt64(i + 1))
            items.swapAt(i, j)
        }
        return items
    }
}

/// Nature de la cible, qui détermine comment l'azimut de référence est calculé.
public enum TargetKind: String, Codable, Sendable {
    case landmark   // point cartographié : azimut géodésique observateur->cible
    case sun        // soleil : azimut solaire calculé hors ligne
    case manual     // azimut saisi à la main
}
