import CoreGraphics
import Foundation

/// Petal geometry for every species, drawn entirely in code.
///
/// Shared by two callers: the SpriteKit scene, which turns each part into a
/// shape node, and the species strip, which draws the same parts flat as a
/// silhouette. One definition means a flower and the glyph that plants it can
/// never drift apart.
///
/// Transforms are baked into the paths rather than carried alongside them, so a
/// whole flower is two or three nodes instead of forty.
enum FlowerGeometry {

    /// How a part is filled.
    ///
    /// Shading is carried in *alpha*, never in luminance. The head texture is
    /// rendered white and tinted at draw time, so lightness would be thrown away
    /// — but alpha survives, and against a near-black garden less alpha simply
    /// reads as darker. Depth for free.
    enum Shading {
        case none
        case flat(CGFloat)
        /// Rings out from the flower's centre: petals in shadow near the throat,
        /// catching the light at the tips. The natural shape for a rosette.
        case radial(inner: CGFloat, outer: CGFloat, radius: CGFloat)
        /// Runs up the part, for the flowers that hang or stand rather than radiate.
        case vertical(bottomY: CGFloat, topY: CGFloat, bottomAlpha: CGFloat, topAlpha: CGFloat)

        /// Used where a gradient cannot be drawn — the strip glyphs, the list
        /// thumbnails, and the loose petals of a flower being removed.
        var representativeAlpha: CGFloat {
            switch self {
            case .none: return 0
            case .flat(let a): return a
            case .radial(let inner, let outer, _): return (inner + outer) / 2
            case .vertical(_, _, let bottom, let top): return (bottom + top) / 2
            }
        }
    }

    struct Part {
        var path: CGPath
        var shading: Shading = .none
        var stroke: CGFloat = 0
        var lineWidth: CGFloat = 0.7

        var fill: CGFloat { shading.representativeAlpha }

        init(path: CGPath, shading: Shading, stroke: CGFloat = 0, lineWidth: CGFloat = 0.7) {
            self.path = path; self.shading = shading
            self.stroke = stroke; self.lineWidth = lineWidth
        }

        /// Flat fill, which most parts still use.
        init(path: CGPath, fill: CGFloat = 0, stroke: CGFloat = 0, lineWidth: CGFloat = 0.7) {
            self.path = path
            self.shading = fill > 0 ? .flat(fill) : .none
            self.stroke = stroke; self.lineWidth = lineWidth
        }
    }

    /// A deterministic wobble in -1...1. Two flowers of a species should differ,
    /// but the same flower must look the same every time it is drawn.
    static func wobble(variant: Int, index: Int, salt: Int) -> CGFloat {
        var h = UInt32(truncatingIfNeeded: variant &* 73856093)
        h ^= UInt32(truncatingIfNeeded: index &* 19349663)
        h ^= UInt32(truncatingIfNeeded: salt &* 83492791)
        h = h &* 2654435761
        return CGFloat(h % 20001) / 10000.0 - 1.0
    }

    /// How many shape variants each species has. Combined with per-flower
    /// rotation and scale, this is what stops a bed of one species looking
    /// stamped out.
    static let variantCount = 3

    static func head(for species: Species, variant: Int = 0) -> [Part] {
        let v = ((variant % variantCount) + variantCount) % variantCount
        switch species {
        case .bellflower: return bellflower(v)
        case .camellia:   return camellia(v)
        case .dandelion:  return dandelion(v)
        case .reed:       return reed(v)
        case .primrose:   return primrose(v)
        case .lotus:      return lotus(v)
        case .plum:       return plum(v)
        case .wisteria:   return wisteria(v)
        case .chrysanthemum: return chrysanthemum(v)
        case .iris:       return iris(v)
        case .osmanthus:  return osmanthus(v)
        case .peony:      return peony(v)
        }
    }

    /// Petal veins: faint lines running out from the throat. Cheap, and one of
    /// the strongest signals that something was drawn rather than plotted.
    private static func veins(count: Int, inner: CGFloat, outer: CGFloat,
                              variant: Int, offset: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<count {
            let a = CGFloat(i) * .pi * 2 / CGFloat(count) + offset
                + wobble(variant: variant, index: i, salt: 5) * 0.05
            let reach = outer * (1 + wobble(variant: variant, index: i, salt: 6) * 0.12)
            path.move(to: CGPoint(x: cos(a) * inner, y: sin(a) * inner))
            path.addLine(to: CGPoint(x: cos(a) * reach, y: sin(a) * reach))
        }
        return path
    }

    /// Where the flower visually sits relative to the top of its stem. Bells hang
    /// below it; a reed's plume rises above it; the rosettes sit on it.
    static func headCentre(for species: Species) -> CGPoint {
        switch species {
        case .bellflower: return CGPoint(x: 0, y: -16)
        case .reed:       return CGPoint(x: 0, y: 9)
        // A wisteria raceme hangs below where it is attached, like the bells do.
        case .wisteria:   return CGPoint(x: 0, y: -17)
        case .osmanthus:  return CGPoint(x: 0, y: -6)
        default:          return .zero
        }
    }

    // MARK: Species

    /// 铃兰 — lily of the valley. Bells hanging along the stem, alternating sides,
    /// largest lowest down, the way the real plant carries them.
    private static func bellflower(_ v: Int) -> [Part] {
        let body = CGMutablePath()
        let count = 5
        for i in 0..<count {
            let t = CGFloat(i) / CGFloat(count - 1)
            let bell = bellPath(width: 5.0 + 3.4 * t, height: 6.0 + 4.2 * t)
            add(bell, to: body,
                rotation: (i % 2 == 0 ? 1 : -1) * 0.16 + wobble(variant: v, index: i, salt: 1) * 0.10,
                at: CGPoint(x: (i % 2 == 0 ? -1 : 1) * (2.0 + 2.6 * t)
                               + wobble(variant: v, index: i, salt: 2) * 1.1,
                            y: -CGFloat(i) * 7.2 + wobble(variant: v, index: i, salt: 3) * 0.9))
        }
        // Bells catch the light at their mouths and fall away toward the stem.
        return [Part(path: body, shading: .vertical(bottomY: -32, topY: 2, bottomAlpha: 0.95, topAlpha: 0.62),
                     stroke: 0.50, lineWidth: 0.6)]
    }

    /// 山茶 — camellia. Eight rounded petals in an outer ring, a tighter inner
    /// layer offset between them, and a small close-packed centre.
    private static func camellia(_ v: Int) -> [Part] {
        let outer = CGMutablePath()
        for i in 0..<8 {
            let length = 11.5 * (1 + wobble(variant: v, index: i, salt: 1) * 0.12)
            add(roundPetal(length: length, width: 8.0, wobble: wobble(variant: v, index: i, salt: 2)),
                to: outer,
                rotation: CGFloat(i) * .pi * 2 / 8 + wobble(variant: v, index: i, salt: 3) * 0.09)
        }
        let inner = CGMutablePath()
        for i in 0..<5 {
            let length = 6.8 * (1 + wobble(variant: v, index: i, salt: 4) * 0.14)
            add(roundPetal(length: length, width: 5.4, wobble: wobble(variant: v, index: i, salt: 7)),
                to: inner,
                rotation: CGFloat(i) * .pi * 2 / 5 + .pi / 8 + wobble(variant: v, index: i, salt: 8) * 0.11)
        }
        let core = CGPath(ellipseIn: CGRect(x: -1.9, y: -1.9, width: 3.8, height: 3.8), transform: nil)
        return [
            Part(path: outer, shading: .radial(inner: 0.48, outer: 0.86, radius: 12.5),
                 stroke: 0.26, lineWidth: 0.5),
            Part(path: veins(count: 8, inner: 2.0, outer: 9.5, variant: v),
                 stroke: 0.20, lineWidth: 0.35),
            Part(path: inner, shading: .radial(inner: 0.66, outer: 0.98, radius: 7.5),
                 stroke: 0.26, lineWidth: 0.5),
            Part(path: core,  fill: 1.00)
        ]
    }

    /// 蒲公英 — dandelion clock. Thin spokes out to a sphere of seed tufts.
    /// The most translucent flower in the garden, matching its longest tail.
    private static func dandelion(_ v: Int) -> [Part] {
        let spokes = CGMutablePath()
        let tufts = CGMutablePath()
        let count = 22
        let radius: CGFloat = 12.5
        for i in 0..<count {
            let a = CGFloat(i) * .pi * 2 / CGFloat(count)
            // Slight length variation, deterministic, so the puff is not a wheel.
            let r = radius * (0.86 + 0.14 * CGFloat((i * 7) % 5) / 4.0)
            spokes.move(to: CGPoint(x: cos(a) * 2.4, y: sin(a) * 2.4))
            spokes.addLine(to: CGPoint(x: cos(a) * r, y: sin(a) * r))
            let tip = CGPoint(x: cos(a) * (r + 0.9), y: sin(a) * (r + 0.9))
            tufts.addEllipse(in: CGRect(x: tip.x - 1.1, y: tip.y - 1.1, width: 2.2, height: 2.2))
        }
        let core = CGPath(ellipseIn: CGRect(x: -2.2, y: -2.2, width: 4.4, height: 4.4), transform: nil)
        return [
            Part(path: spokes, stroke: 0.38, lineWidth: 0.6),
            Part(path: tufts,  fill: 0.46),
            Part(path: core,   fill: 0.66)
        ]
    }

    /// 芦苇 — reed. A narrow seed plume above three long, thin leaves.
    private static func reed(_ v: Int) -> [Part] {
        // Taller and narrower than the leaves, and carried at a higher alpha, so
        // the stalk reads as a stalk instead of merging into the blades.
        let plume = CGMutablePath()
        plume.move(to: CGPoint(x: 0, y: 27))
        plume.addCurve(to: CGPoint(x: 0, y: -2),
                       control1: CGPoint(x: -2.6, y: 18),
                       control2: CGPoint(x: -2.0, y: 3))
        plume.addCurve(to: CGPoint(x: 0, y: 27),
                       control1: CGPoint(x: 2.0, y: 3),
                       control2: CGPoint(x: 2.6, y: 18))
        plume.closeSubpath()

        let leaves = CGMutablePath()
        for (angle, length) in [(0.62, 15.0), (-0.50, 18.0), (0.30, 11.0)] {
            add(leafPath(length: CGFloat(length), width: 2.6), to: leaves,
                rotation: CGFloat(angle), at: CGPoint(x: 0, y: -4))
        }
        return [
            Part(path: leaves, fill: 0.42, stroke: 0.26, lineWidth: 0.5),
            Part(path: plume,  fill: 0.95, stroke: 0.55, lineWidth: 0.5)
        ]
    }

    /// 月见草 — evening primrose. Four wide, flat petals in a cross.
    private static func primrose(_ v: Int) -> [Part] {
        let petals = CGMutablePath()
        for i in 0..<4 {
            add(broadPetal(length: 11.0 * (1 + wobble(variant: v, index: i, salt: 1) * 0.10),
                           width: 12.0), to: petals,
                rotation: CGFloat(i) * .pi / 2 + .pi / 4 + wobble(variant: v, index: i, salt: 2) * 0.09)
        }
        let core = CGPath(ellipseIn: CGRect(x: -2.1, y: -2.1, width: 4.2, height: 4.2), transform: nil)
        return [
            Part(path: petals, shading: .radial(inner: 0.52, outer: 0.90, radius: 11.5),
                 stroke: 0.32, lineWidth: 0.5),
            Part(path: veins(count: 4, inner: 2.0, outer: 9.0, variant: v, offset: .pi / 4),
                 stroke: 0.22, lineWidth: 0.35),
            Part(path: core,   fill: 1.00)
        ]
    }

    /// 莲 — lotus. Eight broad pointed petals in two tiers around a seed pod.
    /// The widest flower in the garden, and the only one with a visible pod.
    private static func lotus(_ v: Int) -> [Part] {
        let outer = CGMutablePath()
        for i in 0..<8 {
            add(pointedPetal(length: 13.5 * (1 + wobble(variant: v, index: i, salt: 1) * 0.11),
                             width: 12.5, wobble: wobble(variant: v, index: i, salt: 2)), to: outer,
                rotation: CGFloat(i) * .pi * 2 / 8 + wobble(variant: v, index: i, salt: 3) * 0.08)
        }
        let inner = CGMutablePath()
        for i in 0..<6 {
            add(pointedPetal(length: 8.5, width: 9.5, wobble: wobble(variant: v, index: i, salt: 4)),
                to: inner,
                rotation: CGFloat(i) * .pi * 2 / 6 + .pi / 8 + wobble(variant: v, index: i, salt: 5) * 0.10)
        }
        // The seed pod: a flat disc with its holes showing.
        let pod = CGMutablePath()
        pod.addEllipse(in: CGRect(x: -3.4, y: -2.6, width: 6.8, height: 5.2))
        let holes = CGMutablePath()
        for i in 0..<5 {
            let a = CGFloat(i) * .pi * 2 / 5
            holes.addEllipse(in: CGRect(x: cos(a) * 1.7 - 0.5, y: sin(a) * 1.2 - 0.5,
                                        width: 1.0, height: 1.0))
        }
        return [
            Part(path: outer, shading: .radial(inner: 0.40, outer: 0.80, radius: 14.0),
                 stroke: 0.26, lineWidth: 0.5),
            Part(path: veins(count: 8, inner: 2.5, outer: 11.5, variant: v),
                 stroke: 0.18, lineWidth: 0.35),
            Part(path: inner, shading: .radial(inner: 0.62, outer: 0.94, radius: 9.0),
                 stroke: 0.26, lineWidth: 0.5),
            Part(path: pod,   fill: 0.95),
            Part(path: holes, fill: 0.30)
        ]
    }

    /// 梅 — plum blossom. Five small round petals and a spray of stamens; the
    /// stamens are what tell it apart from the primrose at a glance.
    private static func plum(_ v: Int) -> [Part] {
        let petals = CGMutablePath()
        for i in 0..<5 {
            add(roundPetal(length: 7.5 * (1 + wobble(variant: v, index: i, salt: 1) * 0.13),
                           width: 7.0, wobble: wobble(variant: v, index: i, salt: 2)), to: petals,
                rotation: CGFloat(i) * .pi * 2 / 5 + wobble(variant: v, index: i, salt: 3) * 0.12)
        }
        let stamens = CGMutablePath()
        for i in 0..<9 {
            let a = CGFloat(i) * .pi * 2 / 9 + 0.2
            stamens.move(to: .zero)
            stamens.addLine(to: CGPoint(x: cos(a) * 5.2, y: sin(a) * 5.2))
        }
        let tips = CGMutablePath()
        for i in 0..<9 {
            let a = CGFloat(i) * .pi * 2 / 9 + 0.2
            tips.addEllipse(in: CGRect(x: cos(a) * 5.6 - 0.7, y: sin(a) * 5.6 - 0.7,
                                       width: 1.4, height: 1.4))
        }
        return [
            Part(path: petals,  shading: .radial(inner: 0.58, outer: 0.94, radius: 8.0),
                 stroke: 0.30, lineWidth: 0.5),
            Part(path: stamens, stroke: 0.55, lineWidth: 0.45),
            Part(path: tips,    fill: 0.95)
        ]
    }

    /// 紫藤 — wisteria. A raceme hanging downward, widest at the top and
    /// tapering to a point. The only flower in the garden that reads as a cone.
    private static func wisteria(_ v: Int) -> [Part] {
        let florets = CGMutablePath()
        let rows = 7
        for row in 0..<rows {
            let t = CGFloat(row) / CGFloat(rows - 1)
            let y = -CGFloat(row) * 5.2
            let spread = 8.0 * (1 - t) + 1.4
            let size = 3.6 * (1 - t * 0.55)
            let perRow = row == rows - 1 ? 1 : 2
            for i in 0..<perRow {
                let x = perRow == 1 ? 0 : (i == 0 ? -spread * 0.55 : spread * 0.55)
                add(roundPetal(length: size, width: size * 1.5), to: florets,
                    rotation: .pi, at: CGPoint(x: x, y: y))
            }
        }
        return [Part(path: florets, fill: 0.82, stroke: 0.34, lineWidth: 0.5)]
    }

    /// 菊 — chrysanthemum. Two dozen narrow straps, dense enough to read as a
    /// disc. Solid petals, unlike the dandelion's thin spokes and seed tufts.
    private static func chrysanthemum(_ v: Int) -> [Part] {
        let outer = CGMutablePath()
        for i in 0..<24 {
            add(strapPetal(length: 12.5 * (1 + wobble(variant: v, index: i, salt: 1) * 0.16),
                           width: 2.6), to: outer,
                rotation: CGFloat(i) * .pi * 2 / 24 + wobble(variant: v, index: i, salt: 2) * 0.06)
        }
        let inner = CGMutablePath()
        for i in 0..<14 {
            add(strapPetal(length: 7.0, width: 2.2), to: inner,
                rotation: CGFloat(i) * .pi * 2 / 14 + .pi / 24)
        }
        let core = CGPath(ellipseIn: CGRect(x: -2.0, y: -2.0, width: 4.0, height: 4.0), transform: nil)
        return [
            Part(path: outer, shading: .radial(inner: 0.44, outer: 0.84, radius: 13.5),
                 stroke: 0.24, lineWidth: 0.4),
            Part(path: inner, shading: .radial(inner: 0.70, outer: 0.96, radius: 7.5),
                 stroke: 0.24, lineWidth: 0.4),
            Part(path: core,  fill: 1.00)
        ]
    }

    /// 鸢尾 — iris. Three standards up, three falls down. Nothing else in the
    /// garden has an axis.
    private static func iris(_ v: Int) -> [Part] {
        let standards = CGMutablePath()
        for angle in [CGFloat(0), 0.85, -0.85] {
            add(pointedPetal(length: 13.0, width: 6.5), to: standards, rotation: angle)
        }
        let falls = CGMutablePath()
        for angle in [CGFloat.pi, .pi - 0.75, .pi + 0.75] {
            add(broadPetal(length: 11.5, width: 9.0), to: falls, rotation: angle)
        }
        let heart = CGPath(ellipseIn: CGRect(x: -1.6, y: -1.6, width: 3.2, height: 3.2), transform: nil)
        return [
            Part(path: falls,     shading: .radial(inner: 0.34, outer: 0.74, radius: 12.5),
                 stroke: 0.24, lineWidth: 0.5),
            Part(path: veins(count: 3, inner: 2.0, outer: 9.5, variant: v, offset: .pi),
                 stroke: 0.24, lineWidth: 0.4),
            Part(path: standards, shading: .radial(inner: 0.66, outer: 0.96, radius: 13.5),
                 stroke: 0.30, lineWidth: 0.5),
            Part(path: heart,     fill: 1.00)
        ]
    }

    /// 桂花 — osmanthus. A crowd of tiny four-petalled florets. Small and
    /// granular, matching the shortest sound in the garden.
    private static func osmanthus(_ v: Int) -> [Part] {
        let florets = CGMutablePath()
        let places: [(CGFloat, CGFloat)] = [
            (0, 2), (-5.0, -1), (5.0, -1), (-2.6, -6), (2.6, -6), (0, -11)
        ]
        for (index, place) in places.enumerated() {
            let size: CGFloat = index == 0 ? 3.1 : 2.6
            for petal in 0..<4 {
                add(roundPetal(length: size, width: size * 1.4), to: florets,
                    rotation: CGFloat(petal) * .pi / 2 + CGFloat(index) * 0.3,
                    at: CGPoint(x: place.0, y: place.1))
            }
        }
        return [Part(path: florets, fill: 0.84, stroke: 0.30, lineWidth: 0.4)]
    }

    /// 牡丹 — peony. Sixteen ruffled petals in three tiers: the fullest flower
    /// here, and the one the camellia has to be told apart from by density.
    private static func peony(_ v: Int) -> [Part] {
        let outer = CGMutablePath()
        for i in 0..<9 {
            add(ruffledPetal(length: 14.0 * (1 + wobble(variant: v, index: i, salt: 1) * 0.13),
                             width: 10.0, wobble: wobble(variant: v, index: i, salt: 2)), to: outer,
                rotation: CGFloat(i) * .pi * 2 / 9 + wobble(variant: v, index: i, salt: 3) * 0.10)
        }
        let middle = CGMutablePath()
        for i in 0..<7 {
            add(ruffledPetal(length: 9.5 * (1 + wobble(variant: v, index: i, salt: 4) * 0.14),
                             width: 8.0, wobble: wobble(variant: v, index: i, salt: 7)), to: middle,
                rotation: CGFloat(i) * .pi * 2 / 7 + .pi / 9 + wobble(variant: v, index: i, salt: 8) * 0.12)
        }
        let heart = CGMutablePath()
        for i in 0..<5 {
            add(ruffledPetal(length: 5.4, width: 5.0, wobble: wobble(variant: v, index: i, salt: 9)), to: heart,
                rotation: CGFloat(i) * .pi * 2 / 5 + .pi / 7 + wobble(variant: v, index: i, salt: 10) * 0.14)
        }
        return [
            Part(path: outer,  shading: .radial(inner: 0.36, outer: 0.78, radius: 15.0),
                 stroke: 0.22, lineWidth: 0.5),
            Part(path: veins(count: 9, inner: 3.0, outer: 12.0, variant: v),
                 stroke: 0.16, lineWidth: 0.35),
            Part(path: middle, shading: .radial(inner: 0.58, outer: 0.92, radius: 10.5),
                 stroke: 0.22, lineWidth: 0.5),
            Part(path: heart,  shading: .radial(inner: 0.90, outer: 1.00, radius: 6.0),
                 stroke: 0.22, lineWidth: 0.4)
        ]
    }

    // MARK: Shapes

    /// A drooping bell: narrow throat flaring into a three-lobed mouth.
    private static func bellPath(width w: CGFloat, height h: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: -w * 0.50, y: -h * 0.74),
                   control1: CGPoint(x: -w * 0.42, y: -h * 0.10),
                   control2: CGPoint(x: -w * 0.56, y: -h * 0.44))
        p.addQuadCurve(to: CGPoint(x: -w * 0.17, y: -h * 0.84), control: CGPoint(x: -w * 0.34, y: -h * 1.02))
        p.addQuadCurve(to: CGPoint(x:  w * 0.17, y: -h * 0.84), control: CGPoint(x: 0, y: -h * 1.06))
        p.addQuadCurve(to: CGPoint(x:  w * 0.50, y: -h * 0.74), control: CGPoint(x:  w * 0.34, y: -h * 1.02))
        p.addCurve(to: .zero,
                   control1: CGPoint(x: w * 0.56, y: -h * 0.44),
                   control2: CGPoint(x: w * 0.42, y: -h * 0.10))
        p.closeSubpath()
        return p
    }

    /// A petal pointing along +y, rounded and slightly cupped.
    private static func roundPetal(length l: CGFloat, width w: CGFloat,
                                   wobble k: CGFloat = 0) -> CGPath {
        // The two sides are pulled apart slightly and unevenly. Perfect mirror
        // symmetry is most of what makes a drawn shape look plotted instead.
        let left = 1 + k * 0.16
        let right = 1 - k * 0.16
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: k * l * 0.05, y: l),
                   control1: CGPoint(x: -w * 0.60 * left, y: l * 0.26),
                   control2: CGPoint(x: -w * 0.48 * left, y: l * 0.94))
        p.addCurve(to: .zero,
                   control1: CGPoint(x:  w * 0.48 * right, y: l * 0.94),
                   control2: CGPoint(x:  w * 0.60 * right, y: l * 0.26))
        p.closeSubpath()
        return p
    }

    /// Wider than it is long, with a shallow notch at the tip.
    private static func broadPetal(length l: CGFloat, width w: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: -w * 0.10, y: l),
                   control1: CGPoint(x: -w * 0.52, y: l * 0.30),
                   control2: CGPoint(x: -w * 0.50, y: l * 0.95))
        p.addQuadCurve(to: CGPoint(x: w * 0.10, y: l), control: CGPoint(x: 0, y: l * 0.84))
        p.addCurve(to: .zero,
                   control1: CGPoint(x: w * 0.50, y: l * 0.95),
                   control2: CGPoint(x: w * 0.52, y: l * 0.30))
        p.closeSubpath()
        return p
    }

    /// A petal that comes to a point rather than a round tip.
    private static func pointedPetal(length l: CGFloat, width w: CGFloat,
                                     wobble k: CGFloat = 0) -> CGPath {
        let left = 1 + k * 0.15
        let right = 1 - k * 0.15
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: k * l * 0.06, y: l),
                   control1: CGPoint(x: -w * 0.58 * left, y: l * 0.30),
                   control2: CGPoint(x: -w * 0.22 * left, y: l * 0.80))
        p.addCurve(to: .zero,
                   control1: CGPoint(x:  w * 0.22 * right, y: l * 0.80),
                   control2: CGPoint(x:  w * 0.58 * right, y: l * 0.30))
        p.closeSubpath()
        return p
    }

    /// A long, narrow strap, barely wider than a line.
    private static func strapPetal(length l: CGFloat, width w: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 0, y: l),
                   control1: CGPoint(x: -w * 0.9, y: l * 0.45),
                   control2: CGPoint(x: -w * 0.5, y: l * 0.95))
        p.addCurve(to: .zero,
                   control1: CGPoint(x:  w * 0.5, y: l * 0.95),
                   control2: CGPoint(x:  w * 0.9, y: l * 0.45))
        p.closeSubpath()
        return p
    }

    /// A broad petal with a wavy edge, for the fuller flowers.
    private static func ruffledPetal(length l: CGFloat, width w: CGFloat,
                                     wobble k: CGFloat = 0) -> CGPath {
        let l = l
        let w = w * (1 + k * 0.10)
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: -w * 0.30, y: l * 0.86),
                   control1: CGPoint(x: -w * 0.60, y: l * 0.26),
                   control2: CGPoint(x: -w * 0.62, y: l * 0.66))
        // The notches along the top edge are what make a peony read as ruffled;
        // shifting them per petal keeps the tiers from looking stamped.
        p.addQuadCurve(to: CGPoint(x: -w * 0.06, y: l * (0.94 + k * 0.03)),
                       control: CGPoint(x: -w * 0.24, y: l * 1.02))
        p.addQuadCurve(to: CGPoint(x:  w * 0.14, y: l * (0.90 - k * 0.04)),
                       control: CGPoint(x:  w * 0.06, y: l * (1.00 + k * 0.03)))
        p.addQuadCurve(to: CGPoint(x:  w * 0.34, y: l * 0.84),
                       control: CGPoint(x:  w * 0.30, y: l * 0.98))
        p.addCurve(to: .zero,
                   control1: CGPoint(x: w * 0.62, y: l * 0.62),
                   control2: CGPoint(x: w * 0.60, y: l * 0.26))
        p.closeSubpath()
        return p
    }

    /// A long, narrow blade tapering to a point.
    private static func leafPath(length l: CGFloat, width w: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: w * 0.35, y: l), control: CGPoint(x: -w * 0.9, y: l * 0.55))
        p.addQuadCurve(to: .zero, control: CGPoint(x: w * 0.75, y: l * 0.5))
        p.closeSubpath()
        return p
    }

    private static func add(_ path: CGPath, to target: CGMutablePath,
                            rotation: CGFloat = 0, at translation: CGPoint = .zero) {
        let t = CGAffineTransform(translationX: translation.x, y: translation.y)
            .rotated(by: rotation)
        target.addPath(path, transform: t)
    }

    /// Bounding box of a whole head, used to size the strip glyphs.
    /// The union across every variant, so one frame fits them all and a flower
    /// never shifts on its stem depending on which variant it drew.
    static func bounds(for species: Species) -> CGRect {
        (0..<variantCount).reduce(CGRect.null) { box, variant in
            head(for: species, variant: variant)
                .reduce(box) { $0.union($1.path.boundingBoxOfPath) }
        }
    }
}
