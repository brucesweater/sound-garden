import UIKit

/// How a garden is drawn. Chosen per garden, and it changes everything visual:
/// the ground, how colour is derived, line weight, how petals are filled, and
/// what a bloom looks like.
enum GardenStyle: String, Codable, CaseIterable, Hashable, Identifiable {
    case night          // the original
    case inkWash        // 水墨 — Chinese ink and wash
    case woodblock      // 浮世絵 — Japanese woodblock print
    case cartoon
    case cyanotype      // 蓝晒 — Anna Atkins' sun prints, 1843

    var id: String { rawValue }
}

extension GardenStyle {

    /// How petals are filled. Step 4 carries all shading in alpha, so these are
    /// alpha treatments rather than colour ones.
    enum FillTreatment {
        case shaded      // gradients out from the throat
        case wash        // thin interior, ink pooling at the rim
        case flat        // one uniform alpha under a strong outline
        case silhouette  // near-solid, no interior detail at all
    }

    var fillTreatment: FillTreatment {
        switch self {
        case .night:     return .shaded
        case .inkWash:   return .wash
        case .woodblock: return .flat
        case .cartoon:   return .flat
        case .cyanotype: return .silhouette
        }
    }

    /// True when the ground is paper rather than night, which flips what colour
    /// a flower and the chrome have to be.
    var isLight: Bool {
        self == .inkWash || self == .woodblock
    }

    /// Only the original follows the real hour; the rest are their own world.
    var followsTimeOfDay: Bool { self == .night }

    func sky(at date: Date = Date()) -> (top: UIColor, bottom: UIColor) {
        switch self {
        case .night:
            return AppTheme.sky(at: date)
        case .inkWash:
            // Dim ivory, not white. This is still an app you open before sleep.
            return (UIColor(hex: 0xDCD5C6), UIColor(hex: 0xC6BDA9))
        case .woodblock:
            return (UIColor(hex: 0xD8C9A8), UIColor(hex: 0xB9A480))
        case .cartoon:
            return (UIColor(hex: 0x1B2A6B), UIColor(hex: 0x4A2B62))
        case .cyanotype:
            return (UIColor(hex: 0x0B2545), UIColor(hex: 0x123A63))
        }
    }

    /// Paper styles get a faint grain over the ground.
    var hasGrain: Bool { isLight }

    // MARK: Colour

    /// Each style reinterprets the species palette rather than replacing it, so
    /// a camellia still reads as a camellia in ink.
    func flowerColor(row: Int, species: Species, drift: CGFloat = 0) -> UIColor {
        let base = AppTheme.components(row: row, species: species)
        let hue = wrap(base.h + Double(drift) * 0.012)

        switch self {
        case .night:
            return UIColor(hue: hue,
                           saturation: clamp(base.s + Double(drift) * 0.05),
                           brightness: clamp(base.b + Double(drift) * 0.05),
                           alpha: 1)

        case .inkWash:
            // Ink is almost colourless. What little hue survives is a stain.
            return UIColor(hue: hue,
                           saturation: clamp(base.s * 0.34),
                           brightness: clamp(0.16 + base.b * 0.20 + Double(drift) * 0.03),
                           alpha: 1)

        case .woodblock:
            // Blocks print flat and strong, from a small number of inks.
            return UIColor(hue: hue,
                           saturation: clamp(0.38 + base.s * 0.55),
                           brightness: clamp(0.42 + base.b * 0.26),
                           alpha: 1)

        case .cartoon:
            return UIColor(hue: hue,
                           saturation: clamp(0.55 + base.s * 0.55),
                           brightness: clamp(0.72 + base.b * 0.28 + Double(drift) * 0.04),
                           alpha: 1)

        case .cyanotype:
            // A photogram: the flower is where light did not reach the paper, so
            // every species prints the same near-white. Only a trace of hue is
            // left, and only enough to tell one bed from another.
            return UIColor(hue: hue,
                           saturation: clamp(0.05 + base.s * 0.06),
                           brightness: clamp(0.93 + Double(drift) * 0.03),
                           alpha: 1)
        }
    }

    /// Ink and block prints are drawn with a line; the night is not.
    var strokeScale: CGFloat {
        switch self {
        case .night:     return 1.0
        case .inkWash:   return 1.9
        case .woodblock: return 2.4
        case .cartoon:   return 3.0
        case .cyanotype: return 0.0   // a photogram has no outline
        }
    }

    var strokeAlphaScale: CGFloat {
        switch self {
        case .night:     return 1.0
        case .inkWash:   return 2.1
        case .woodblock: return 2.4
        case .cartoon:   return 2.6
        case .cyanotype: return 0.0
        }
    }

    /// Stems are barely there at night and are a drawn line on paper.
    var stemAlphaScale: CGFloat {
        switch self {
        case .night:     return 1.0
        case .inkWash:   return 2.4
        case .woodblock: return 2.2
        case .cartoon:   return 1.8
        case .cyanotype: return 1.5
        }
    }

    /// The ring that opens when a flower sounds.
    /// The key block: the dark line a print is built around.
    ///
    /// A head is one sprite tinted from a white texture, so a stroke inside it
    /// can only be more opaque — never a different colour. Styles that are
    /// defined by their outline get a second sprite carrying just the lines, at
    /// the cost of one extra node per flower.
    var keyLineColor: UIColor? {
        switch self {
        case .woodblock: return UIColor(hex: 0x2E2114)
        case .cartoon:   return UIColor(hex: 0x120C22)
        default:         return nil
        }
    }

    var ringColor: UIColor {
        switch self {
        case .night:     return .white
        case .inkWash:   return UIColor(hex: 0x2A2521)
        case .woodblock: return UIColor(hex: 0x3A2A18)
        case .cartoon:   return .white
        case .cyanotype: return UIColor(hex: 0xE8F2FB)
        }
    }

    var ringWidthScale: CGFloat {
        switch self {
        case .cartoon: return 2.2
        case .inkWash: return 1.4
        default:       return 1.0
        }
    }

    /// Chrome has to invert on the paper styles or it disappears.
    var chromeColor: UIColor {
        isLight ? UIColor(hex: 0x2A2622).withAlphaComponent(0.62)
                : UIColor.white.withAlphaComponent(0.55)
    }

    var inkColor: UIColor {
        isLight ? UIColor(hex: 0x241F1B) : UIColor(hex: 0xE6E3F0)
    }

    private func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    private func wrap(_ v: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: 1)
        return r < 0 ? r + 1 : r
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0,
                  alpha: 1)
    }
}
