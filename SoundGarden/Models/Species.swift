import Foundation

/// A species is a shape and an instrument at the same time. The player is never
/// shown the word "instrument" — they only ever choose a flower.
enum Species: String, Codable, CaseIterable, Identifiable {
    case bellflower     // 铃兰 — music box
    case camellia       // 山茶 — marimba
    case dandelion      // 蒲公英 — glass
    case reed           // 芦苇 — nylon plucked string
    case primrose       // 月见草 — felt piano
    case lotus          // 莲   — struck bronze bowl
    case plum           // 梅   — plucked silk string
    case wisteria       // 紫藤 — celesta
    case chrysanthemum  // 菊   — koto
    case iris           // 鸢尾 — vibraphone
    case osmanthus      // 桂花 — tiny high music box
    case peony          // 牡丹 — warm wooden mallet

    var id: String { rawValue }

    /// Used for accessibility only. No visible label appears anywhere in the app.
    var localizedName: String {
        NSLocalizedString("species.\(rawValue)", comment: "Flower species name")
    }

    /// How long a note is held before release. Decay does most of the work;
    /// this just stops voices from lingering forever.
    var noteLength: Double {
        switch self {
        case .bellflower: return 1.4
        case .camellia:   return 1.2
        case .dandelion:  return 2.0
        case .reed:       return 1.5
        case .primrose:   return 1.8
        case .lotus:      return 2.6
        case .plum:       return 1.2
        case .wisteria:   return 2.0
        case .chrysanthemum: return 1.6
        case .iris:       return 2.2
        case .osmanthus:  return 0.9
        case .peony:      return 1.3
        }
    }

    /// Rows this species prefers when the app plants for itself (example gardens).
    var favouredRows: ClosedRange<Int> {
        switch self {
        case .bellflower: return 8...14
        case .camellia:   return 0...14
        case .dandelion:  return 4...14
        case .reed:       return 0...7
        case .primrose:   return 2...12
        case .lotus:      return 0...6
        case .plum:       return 4...12
        case .wisteria:   return 8...14
        case .chrysanthemum: return 2...11
        case .iris:       return 3...12
        case .osmanthus:  return 10...14
        case .peony:      return 0...8
        }
    }

    /// Where this species pulls the flower's colour. Blended with the row's own
    /// hue rather than replacing it, so a low bellflower still reads as low.
    var hueDegrees: Double {
        switch self {
        case .bellflower: return 210   // pale white-blue
        case .camellia:   return 8     // dusty rose to coral
        case .dandelion:  return 45    // pale gold
        case .reed:       return 100   // sage
        case .primrose:   return 275   // lavender to soft violet
        case .lotus:      return 345   // pale waxy pink
        case .plum:       return 355   // warm crimson
        case .wisteria:   return 268   // violet blue
        case .chrysanthemum: return 38 // amber
        case .iris:       return 252   // deep blue violet
        case .osmanthus:  return 32    // pale apricot
        case .peony:      return 330   // deep rose
        }
    }

    /// Nothing in this app is a pure colour; some species are paler than others.
    var saturationScale: Double {
        switch self {
        case .bellflower: return 0.45
        case .camellia:   return 1.00
        case .dandelion:  return 0.55
        case .reed:       return 0.80
        case .primrose:   return 0.90
        case .lotus:      return 0.42
        case .plum:       return 0.90
        case .wisteria:   return 0.70
        case .chrysanthemum: return 0.88
        case .iris:       return 0.95
        case .osmanthus:  return 0.55
        case .peony:      return 1.00
        }
    }

    var timbre: Timbre {
        switch self {
        case .bellflower:
            // Music box: a struck metal tine. Inharmonic upper partials, quick body.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.42),
                    .init(ratio: 3.01, amplitude: 0.20),
                    .init(ratio: 5.43, amplitude: 0.11),
                    .init(ratio: 8.21, amplitude: 0.05)
                ],
                attack: 0.003, bodyDecay: 1.10, partialDamping: 0.30,
                releaseDecay: 0.30, gain: 0.90)

        case .camellia:
            // Marimba: strong 4th and 10th partials, wooden and short.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 3.93, amplitude: 0.34),
                    .init(ratio: 9.20, amplitude: 0.09)
                ],
                attack: 0.002, bodyDecay: 0.70, partialDamping: 0.34,
                releaseDecay: 0.25, gain: 1.00)

        case .dandelion:
            // Bowed/rubbed glass: slow to speak, longest release tail in the garden.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.26),
                    .init(ratio: 3.00, amplitude: 0.13),
                    .init(ratio: 4.51, amplitude: 0.06)
                ],
                attack: 0.090, bodyDecay: 3.20, partialDamping: 0.16,
                releaseDecay: 0.90, gain: 0.72)

        case .reed:
            // Nylon string, plucked near the bridge: dense low partials, gentle.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.50),
                    .init(ratio: 3.00, amplitude: 0.30),
                    .init(ratio: 4.00, amplitude: 0.16),
                    .init(ratio: 5.00, amplitude: 0.08)
                ],
                attack: 0.004, bodyDecay: 1.40, partialDamping: 0.42,
                releaseDecay: 0.35, gain: 0.85)

        case .primrose:
            // Felt-damped piano: soft hammer, slightly longer decay, few partials.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.38),
                    .init(ratio: 3.00, amplitude: 0.16),
                    .init(ratio: 4.02, amplitude: 0.05)
                ],
                attack: 0.012, bodyDecay: 1.80, partialDamping: 0.50,
                releaseDecay: 0.45, gain: 0.95)

        case .lotus:
            // A struck bronze bowl. Inharmonic and slow — the longest body in the
            // garden, but still decaying: a true sustain would fill the mix.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.31, amplitude: 0.38),
                    .init(ratio: 3.68, amplitude: 0.19),
                    .init(ratio: 5.18, amplitude: 0.09)
                ],
                attack: 0.020, bodyDecay: 4.50, partialDamping: 0.22,
                releaseDecay: 1.20, gain: 0.78)

        case .plum:
            // Silk string, plucked close to the bridge: bright, quick, harmonic.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.58),
                    .init(ratio: 3.00, amplitude: 0.34),
                    .init(ratio: 4.00, amplitude: 0.18),
                    .init(ratio: 5.00, amplitude: 0.09)
                ],
                attack: 0.002, bodyDecay: 1.10, partialDamping: 0.55,
                releaseDecay: 0.30, gain: 0.88)

        case .wisteria:
            // Celesta: struck metal over a wooden resonator, hanging in the air.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.30),
                    .init(ratio: 4.00, amplitude: 0.16),
                    .init(ratio: 6.20, amplitude: 0.07)
                ],
                attack: 0.004, bodyDecay: 2.20, partialDamping: 0.35,
                releaseDecay: 0.50, gain: 0.84)

        case .chrysanthemum:
            // Koto. The slightly detuned upper partials are the buzz of the
            // string against the bridge.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 2.00, amplitude: 0.46),
                    .init(ratio: 3.00, amplitude: 0.26),
                    .init(ratio: 4.05, amplitude: 0.15),
                    .init(ratio: 7.20, amplitude: 0.06)
                ],
                attack: 0.003, bodyDecay: 1.60, partialDamping: 0.40,
                releaseDecay: 0.35, gain: 0.86)

        case .iris:
            // Vibraphone: a strong fourth partial and almost nothing between.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 4.00, amplitude: 0.30),
                    .init(ratio: 9.60, amplitude: 0.07)
                ],
                attack: 0.002, bodyDecay: 2.40, partialDamping: 0.28,
                releaseDecay: 0.60, gain: 0.92)

        case .osmanthus:
            // The smallest sound in the garden: a struck pin, gone almost at once.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 3.00, amplitude: 0.32),
                    .init(ratio: 5.40, amplitude: 0.15),
                    .init(ratio: 8.10, amplitude: 0.06)
                ],
                attack: 0.001, bodyDecay: 0.55, partialDamping: 0.30,
                releaseDecay: 0.20, gain: 0.72)

        case .peony:
            // A soft mallet on thick wood — round and close, with no shimmer.
            return Timbre(
                partials: [
                    .init(ratio: 1.00, amplitude: 1.00),
                    .init(ratio: 3.90, amplitude: 0.22),
                    .init(ratio: 6.80, amplitude: 0.06)
                ],
                attack: 0.004, bodyDecay: 1.00, partialDamping: 0.38,
                releaseDecay: 0.28, gain: 1.00)
        }
    }
}
