import SpriteKit

/// One flower: a stem and a head, three nodes in total.
///
/// The head is a sprite drawn from a cached texture and tinted; the stem is a
/// single filled ribbon whose fade comes from a shared gradient. Both used to be
/// live shape geometry — fifteen nodes a flower, which is what a full garden of
/// two hundred and forty could not afford once styles and richer petals arrive.
final class FlowerNode: SKNode {

    let flower: Flower

    private let stem = SKShapeNode()
    private let head = SKSpriteNode()
    private var keyLine: SKSpriteNode?
    private let tint: UIColor
    private let stemHeight: CGFloat
    private var listening = false

    private let style: GardenStyle

    init(flower: Flower, stemHeight: CGFloat, style: GardenStyle = .night) {
        self.flower = flower
        self.style = style
        self.stemHeight = max(stemHeight, 24)
        // A little colour drift per flower, so a bed of one species is not one
        // colour repeated.
        self.tint = style.flowerColor(
            row: flower.row, species: flower.species,
            drift: CGFloat(Self.stableUnit(flower.id, salt: 21)) * 2 - 1)
        super.init()

        buildStem()
        buildHead()

        addChild(stem)
        addChild(head)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Building

    private func buildStem() {
        // Lean comes from the flower's id, not from `random`, so a stem does not
        // jump to a different curve every time the scene is rebuilt.
        let lean = (CGFloat(Self.stableUnit(flower.id)) - 0.5) * 0.32 * stemHeight

        stem.path = StemPath.ribbon(height: stemHeight, lean: lean)
        stem.fillTexture = FlowerTextureCache.stemFade(for: style)
        stem.fillColor = tint
        stem.strokeColor = .clear
        stem.lineWidth = 0
        // Sits on the ground and grows upward, so scaling y is the growth.
        stem.position = CGPoint(x: 0, y: -stemHeight)
        stem.yScale = 0.001
    }

    private func buildHead() {
        // Which of the three shape variants this flower drew, fixed by its id.
        let variant = Int(Self.stableUnit(flower.id) * Double(FlowerGeometry.variantCount))
            % FlowerGeometry.variantCount
        let cached = FlowerTextureCache.head(for: flower.species, variant: variant, style: style)
        head.texture = cached.texture

        // Size jitter is baked into the sprite rather than applied as a scale,
        // because the bloom animates scale back to exactly 1.0 and would wipe it.
        let spread = CGFloat(Self.stableUnit(flower.id, salt: 11)) * 0.14 - 0.07
        head.size = CGSize(width: cached.bounds.width * (1 + spread),
                           height: cached.bounds.height * (1 + spread))
        head.zRotation = CGFloat(Self.stableUnit(flower.id, salt: 12)) * 0.30 - 0.15
        // Place the texture so the geometry's own origin lands on this node.
        head.anchorPoint = CGPoint(x: -cached.bounds.minX / cached.bounds.width,
                                   y: -cached.bounds.minY / cached.bounds.height)
        head.color = tint
        head.colorBlendFactor = 1.0   // keeps the texture's alpha, replaces its white
        head.alpha = 0
        head.setScale(0.3)

        // Print styles are defined by their outline, which cannot live inside a
        // uniformly tinted sprite. It gets its own, parented to the head so it
        // inherits every animation for free.
        if let keyColor = style.keyLineColor,
           let outline = FlowerTextureCache.outline(for: flower.species,
                                                    variant: variant, style: style) {
            let line = SKSpriteNode(texture: outline.texture)
            line.size = head.size
            line.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            line.position = CGPoint(x: head.size.width * (0.5 - head.anchorPoint.x),
                                    y: head.size.height * (0.5 - head.anchorPoint.y))
            line.color = keyColor
            line.colorBlendFactor = 1.0
            line.zPosition = 1
            head.addChild(line)
            keyLine = line
        }
    }

    // MARK: Animation

    /// Places an already-established flower without replaying its growth.
    func stemPivotToFullHeight() {
        stem.yScale = 1.0
        head.alpha = listening ? 0.26 : 1.0
        head.setScale(1.0)
    }

    /// Planting: the stem rises, then the flower opens.
    func grow() {
        stem.run(.scaleY(to: 1.0, duration: 0.6).eased())
        head.run(.sequence([
            .wait(forDuration: 0.55),
            .group([
                .fadeAlpha(to: listening ? 0.26 : 1.0, duration: 0.35),
                .scale(to: 1.0, duration: 0.4).eased()
            ])
        ]))
    }

    /// In Listen Mode the flowers fall back to faint silhouettes.
    func setListening(_ listening: Bool, animated: Bool = true) {
        self.listening = listening
        let duration = animated ? 1.1 : 0.0
        head.run(.fadeAlpha(to: listening ? 0.26 : 1.0, duration: duration))
        stem.run(.fadeAlpha(to: listening ? 0.35 : 1.0, duration: duration))
    }

    /// Sounding. Called from the same frame as the note attack — if this ever
    /// gets moved onto its own timer the whole app stops feeling made.
    func bloom() {
        if listening {
            emitRing(radius: 9, scale: 11, duration: 0.9, alpha: 0.40, width: 1.2)
            return
        }
        head.removeAction(forKey: "bloom")
        head.run(.sequence([
            .scale(to: 1.25, duration: 0.12).eased(),
            .scale(to: 1.00, duration: 0.28).eased()
        ]), withKey: "bloom")
        emitRing(radius: 6, scale: 7.0, duration: 0.5, alpha: 0.55, width: 1.6)
    }

    private func emitRing(radius: CGFloat, scale: CGFloat, duration: TimeInterval,
                          alpha: CGFloat, width: CGFloat) {
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.strokeColor = style.ringColor
        ring.lineWidth = width * style.ringWidthScale
        ring.fillColor = .clear
        ring.alpha = alpha
        ring.zPosition = 5
        ring.position = FlowerGeometry.headCentre(for: flower.species)
        addChild(ring)
        ring.run(.sequence([
            .group([.scale(to: scale, duration: duration), .fadeOut(withDuration: duration)]),
            .removeFromParent()
        ]))
    }

    /// Removal: the petals come apart and fall, each at its own speed, while the
    /// stem sinks back into the ground it grew out of.
    ///
    /// A single sprite cannot come apart, so the head is expanded back into live
    /// petals for the second or so this takes. The cost is paid by one flower at
    /// a time, only while it is leaving.
    func wither(completion: @escaping () -> Void) {
        let parts = explodeHead()
        var longest: TimeInterval = 0

        for (index, part) in parts.enumerated() {
            // Deterministic per part, so a flower always comes apart the same way.
            let sway = CGFloat((index % 5)) - 2.0
            let fall = 60.0 + CGFloat((index * 37) % 45)
            let duration = 0.9 + Double((index * 13) % 40) / 100.0
            longest = max(longest, duration)

            part.run(.group([
                .moveBy(x: sway * 7, y: -fall, duration: duration),
                .rotate(byAngle: sway * 0.5, duration: duration),
                .fadeOut(withDuration: duration),
                .scale(to: 0.72, duration: duration)
            ]))
        }

        stem.run(.group([
            .scaleY(to: 0.001, duration: 0.55).eased(),
            .fadeOut(withDuration: 0.55)
        ]))

        run(.sequence([
            .wait(forDuration: longest + 0.05),
            .removeFromParent(),
            .run(completion)
        ]))
    }

    /// Swaps the head sprite for the individual petals it was baked from.
    private func explodeHead() -> [SKNode] {
        let scale = head.xScale
        let alpha = head.alpha
        head.removeFromParent()

        var parts: [SKNode] = []
        let variant = Int(Self.stableUnit(flower.id) * Double(FlowerGeometry.variantCount))
            % FlowerGeometry.variantCount
        for part in FlowerGeometry.head(for: flower.species, variant: variant) {
            let node = SKShapeNode(path: part.path)
            node.fillColor = part.fill > 0 ? tint.withAlphaComponent(part.fill) : .clear
            node.strokeColor = part.stroke > 0 ? tint.withAlphaComponent(part.stroke) : .clear
            node.lineWidth = part.lineWidth
            node.lineCap = .round
            node.setScale(scale)
            node.alpha = alpha
            addChild(node)
            parts.append(node)
        }
        return parts
    }

    /// A stable 0...1 value from a UUID. `hashValue` is seeded per process, so it
    /// would give a flower a different stem on every launch.
    private static func stableUnit(_ id: UUID, salt: Int = 0) -> Double {
        let b = id.uuid
        var mixed = UInt32(b.0) << 24 | UInt32(b.1) << 16 | UInt32(b.2) << 8 | UInt32(b.3)
        mixed = mixed &+ UInt32(truncatingIfNeeded: salt &* 2654435761)
        mixed = mixed &* 2246822519
        mixed ^= mixed >> 13
        return Double(mixed) / Double(UInt32.max)
    }
}

private extension SKAction {
    func eased() -> SKAction {
        timingMode = .easeOut
        return self
    }
}
