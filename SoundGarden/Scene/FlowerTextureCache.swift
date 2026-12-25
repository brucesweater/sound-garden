import SpriteKit
import UIKit

/// Flower heads, drawn once and kept.
///
/// A head used to be one to three live `SKShapeNode`s, re-rasterised every frame.
/// Here it is rendered once into a texture and drawn as a single sprite.
///
/// The trick that makes one texture serve every row: each part of a flower uses
/// the *same* tint at a different alpha, never a different colour. So the texture
/// is rendered in white, carrying only the alpha structure, and the sprite tints
/// it at draw time. One texture per species rather than one per species per row.
enum FlowerTextureCache {

    private struct Key: Hashable {
        let species: Species
        let variant: Int
        let style: GardenStyle
    }

    private static var heads: [Key: (texture: SKTexture, bounds: CGRect)] = [:]
    private static var outlines: [Key: (texture: SKTexture, bounds: CGRect)] = [:]
    private static var fades: [GardenStyle: SKTexture] = [:]
    private static var grain: SKTexture?

    /// Padding so antialiased edges are not clipped by the texture bounds.
    private static let padding: CGFloat = 2

    static func head(for species: Species, variant: Int = 0,
                     style: GardenStyle = .night) -> (texture: SKTexture, bounds: CGRect) {
        let key = Key(species: species, variant: variant, style: style)
        if let cached = heads[key] { return cached }

        // Every variant of a species shares one frame, so a flower does not shift
        // on its stem depending on which variant it drew.
        let bounds = FlowerGeometry.bounds(for: species).insetBy(dx: -padding, dy: -padding)
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        format.opaque = false

        let image = UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            let cg = context.cgContext
            // The renderer's y runs downward; the geometry is drawn y-up.
            cg.translateBy(x: -bounds.minX, y: bounds.maxY)
            cg.scaleBy(x: 1, y: -1)

            for part in FlowerGeometry.head(for: species, variant: variant) {
                fill(restyled(part, for: style), in: cg)

                let strokeAlpha = min(part.stroke * style.strokeAlphaScale, 1)
                if strokeAlpha > 0.01, style.strokeScale > 0 {
                    cg.addPath(part.path)
                    cg.setStrokeColor(UIColor(white: 1, alpha: strokeAlpha).cgColor)
                    cg.setLineWidth(part.lineWidth * style.strokeScale)
                    cg.setLineCap(.round)
                    cg.setLineJoin(.round)
                    cg.strokePath()
                }
            }
        }

        let entry = (SKTexture(image: image), bounds)
        heads[key] = entry
        return entry
    }

    /// Rewrites a part's shading for the chosen style. Every style still reads
    /// its depth out of alpha; what changes is the shape of the ramp.
    private static func restyled(_ part: FlowerGeometry.Part,
                                 for style: GardenStyle) -> FlowerGeometry.Part {
        var part = part
        switch style.fillTreatment {
        case .shaded:
            break

        case .wash:
            // Ink pools at the edge of a wet stroke and thins in the middle, so
            // the night's ramp is turned inside out and pulled far back.
            switch part.shading {
            case .radial(let inner, let outer, let radius):
                part.shading = .radial(inner: outer * 0.22, outer: inner * 0.62, radius: radius)
            case .flat(let a):
                part.shading = .flat(a * 0.34)
            case .vertical(let by, let ty, let ba, let ta):
                part.shading = .vertical(bottomY: by, topY: ty,
                                         bottomAlpha: ba * 0.30, topAlpha: ta * 0.30)
            case .none:
                break
            }

        case .flat:
            // Held back deliberately: these styles carry their definition in the
            // key line, and a fill pushed to full would swallow it.
            if case .none = part.shading { break }
            part.shading = .flat(min(part.fill * 0.95, 0.86))

        case .silhouette:
            // A photogram has no interior: the flower is simply where the light
            // was blocked.
            if case .none = part.shading { break }
            part.shading = .flat(0.90)
        }
        return part
    }

    /// Shading is carried in alpha, so a gradient here becomes depth once the
    /// sprite is tinted against the dark garden.
    private static func fill(_ part: FlowerGeometry.Part, in cg: CGContext) {
        switch part.shading {
        case .none:
            return

        case .flat(let alpha):
            cg.addPath(part.path)
            cg.setFillColor(UIColor(white: 1, alpha: alpha).cgColor)
            cg.fillPath()

        case .radial(let inner, let outer, let radius):
            guard let gradient = ramp(from: inner, to: outer) else { return }
            cg.saveGState()
            cg.addPath(part.path)
            cg.clip()
            cg.drawRadialGradient(gradient,
                                  startCenter: .zero, startRadius: 0,
                                  endCenter: .zero, endRadius: radius,
                                  options: [.drawsAfterEndLocation])
            cg.restoreGState()

        case .vertical(let bottomY, let topY, let bottomAlpha, let topAlpha):
            guard let gradient = ramp(from: bottomAlpha, to: topAlpha) else { return }
            cg.saveGState()
            cg.addPath(part.path)
            cg.clip()
            cg.drawLinearGradient(gradient,
                                  start: CGPoint(x: 0, y: bottomY),
                                  end: CGPoint(x: 0, y: topY),
                                  options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            cg.restoreGState()
        }
    }

    private static func ramp(from: CGFloat, to: CGFloat) -> CGGradient? {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                   colors: [UIColor(white: 1, alpha: from).cgColor,
                            UIColor(white: 1, alpha: to).cgColor] as CFArray,
                   locations: [0, 1])
    }

    /// A single vertical ramp shared by every stem in every garden: transparent
    /// at the ground, and never more than a third opaque at the flower. Multiplied
    /// by each stem's own colour at draw time.
    static func stemFade(for style: GardenStyle) -> SKTexture {
        if let cached = fades[style] { return cached }
        let boost = style.stemAlphaScale

        let height = 128
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false

        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: height),
                                            format: format).image { context in
            for y in 0..<height {
                // Row 0 is the top of the image, and SKTexture maps the top of the
                // image to the top of the shape — which is the flower end, where
                // the stem should be at its strongest. Getting this backwards
                // lights up the ground and leaves the flowers floating.
                let t = CGFloat(y) / CGFloat(height - 1)
                let alpha = min((0.04 + 0.30 * (1 - t) * (1 - t)) * boost, 1)
                context.cgContext.setFillColor(UIColor(white: 1, alpha: alpha).cgColor)
                context.cgContext.fill(CGRect(x: 0, y: CGFloat(y), width: 1, height: 1))
            }
        }
        let texture = SKTexture(image: image)
        fades[style] = texture
        return texture
    }

    /// Just the outlines, for the styles built around a key block.
    static func outline(for species: Species, variant: Int,
                        style: GardenStyle) -> (texture: SKTexture, bounds: CGRect)? {
        guard style.keyLineColor != nil else { return nil }
        let key = Key(species: species, variant: variant, style: style)
        if let cached = outlines[key] { return cached }

        let bounds = FlowerGeometry.bounds(for: species).insetBy(dx: -padding, dy: -padding)
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        format.opaque = false

        let image = UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: -bounds.minX, y: bounds.maxY)
            cg.scaleBy(x: 1, y: -1)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            for part in FlowerGeometry.head(for: species, variant: variant) {
                // Silhouette parts get an outline too, or a filled petal with no
                // stroke of its own would float free of the drawing.
                let alpha = part.stroke > 0 ? min(part.stroke * style.strokeAlphaScale, 1.0) : 0.85
                cg.addPath(part.path)
                cg.setStrokeColor(UIColor(white: 1, alpha: alpha).cgColor)
                cg.setLineWidth(max(part.lineWidth, 0.5) * style.strokeScale)
                cg.strokePath()
            }
        }
        let entry = (SKTexture(image: image), bounds)
        outlines[key] = entry
        return entry
    }

    /// A faint tooth for the paper styles. One tile, repeated.
    static var paperGrain: SKTexture {
        if let grain { return grain }
        let side = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side),
                                            format: format).image { context in
            var seed: UInt32 = 12345
            for y in 0..<side {
                for x in 0..<side {
                    seed = seed &* 1664525 &+ 1013904223
                    let n = CGFloat((seed >> 16) & 0xFF) / 255.0
                    guard n > 0.72 else { continue }
                    context.cgContext.setFillColor(UIColor(white: 0, alpha: (n - 0.72) * 0.22).cgColor)
                    context.cgContext.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        let texture = SKTexture(image: image)
        grain = texture
        return texture
    }

    /// Called when a style changes what a flower looks like.
    /// Called when a garden switches style: the other style's textures are dead
    /// weight, and only one style is ever on screen.
    static func invalidate() {
        heads.removeAll()
        outlines.removeAll()
        fades.removeAll()
    }

    static func discardHeads(except style: GardenStyle) {
        heads = heads.filter { $0.key.style == style }
        outlines = outlines.filter { $0.key.style == style }
    }
}
