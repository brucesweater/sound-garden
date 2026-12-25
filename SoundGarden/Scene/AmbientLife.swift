import SpriteKit

/// Things that live in the garden but are not part of it.
///
/// Deliberately the last thing built and the first thing that should be cut if
/// it ever costs frames: none of it makes a sound, and none of it can be
/// interacted with. It arrives only once a garden is full enough to feel like a
/// place — a butterfly past ten flowers, fireflies past twenty-five, and only
/// after dark.
final class AmbientLife: SKNode {

    static let butterflyThreshold = 10
    static let fireflyThreshold = 25
    static let birdThreshold = 12

    private var butterfly: Butterfly?
    private var moon: Moon?
    private var birdsFlying = false
    private var fireflies: [Firefly] = []
    private var area: CGSize = .zero
    private var style: GardenStyle = .night

    /// Called whenever the garden's population or the hour changes.
    func update(flowerCount: Int, area: CGSize, style: GardenStyle = .night,
                night: Bool = AppTheme.isNight()) {
        self.area = area
        self.style = style
        butterfly?.recolour(for: style)

        if flowerCount >= Self.butterflyThreshold {
            if butterfly == nil {
                let new = Butterfly(style: style)
                // Drifts in from off the edge rather than appearing.
                new.position = CGPoint(x: -30, y: area.height * 0.55)
                new.alpha = 0
                addChild(new)
                new.run(.fadeAlpha(to: 0.75, duration: 2.0))
                butterfly = new
            }
        } else {
            butterfly?.leave()
            butterfly = nil
        }

        // The moon is the one thing on screen that is not invented: it sits where
        // tonight's hour puts it, in tonight's phase.
        if night, style.followsTimeOfDay || style == .cyanotype {
            if moon == nil {
                let new = Moon(style: style)
                addChild(new)
                moon = new
            }
            moon?.place(in: area)
        } else {
            moon?.removeFromParent()
            moon = nil
        }

        if flowerCount >= Self.birdThreshold {
            scheduleBirds()
        } else {
            removeAction(forKey: "birds")
            birdsFlying = false
        }

        let wantFireflies = night && flowerCount >= Self.fireflyThreshold
        if wantFireflies, fireflies.isEmpty {
            for i in 0..<7 {
                let fly = Firefly(seed: i)
                fly.position = CGPoint(x: area.width * CGFloat((i * 37 % 100)) / 100.0,
                                       y: area.height * (0.18 + CGFloat((i * 53) % 55) / 100.0))
                addChild(fly)
                fly.wander(in: area)
                fireflies.append(fly)
            }
        } else if !wantFireflies, !fireflies.isEmpty {
            for fly in fireflies {
                fly.run(.sequence([.fadeOut(withDuration: 2.0), .removeFromParent()]))
            }
            fireflies.removeAll()
        }
    }

    private var lastSettle: Date = .distantPast

    /// The butterfly settles on whichever flower opened most recently.
    ///
    /// Blooms happen several times a second, so following every one would make
    /// it twitch. Planting re-targets straight away; a bloom only does so if the
    /// butterfly has been sitting a while.
    func flowerOpened(at point: CGPoint, immediately: Bool = false) {
        guard butterfly != nil else { return }
        let now = Date()
        guard immediately || now.timeIntervalSince(lastSettle) > 12 else { return }
        lastSettle = now
        butterfly?.settle(near: point)
    }

    /// Fireflies pulse on the beat. Nothing else in the garden does.
    func pulse() {
        for fly in fireflies { fly.pulse() }
    }

    /// A dandelion sometimes loses a seed when it sounds. Only sometimes — a
    /// garden that shed on every note would be snowing.
    func seedReleased(at point: CGPoint) {
        guard Int.random(in: 0..<4) == 0 else { return }
        let seed = Seed(style: style)
        seed.position = point
        addChild(seed)
        seed.drift(in: area)
    }

    /// Birds cross rarely, and high up. Often enough to notice once; never often
    /// enough to become a feature.
    private func scheduleBirds() {
        guard !birdsFlying else { return }
        birdsFlying = true
        // Birds are deliberately rare, which makes them impossible to look at
        // while working. DEV_BIRDS=1 sends them constantly; it ships as nothing.
        var wait = SKAction.wait(forDuration: 55, withRange: 40)
        #if DEBUG
        if ProcessInfo.processInfo.environment["DEV_BIRDS"] != nil {
            wait = .wait(forDuration: 3, withRange: 1)
        }
        #endif
        run(.repeatForever(.sequence([
            wait,
            .run { [weak self] in self?.sendSkein() }
        ])), withKey: "birds")
    }

    private func sendSkein() {
        guard area.width > 0 else { return }
        let count = Int.random(in: 2...4)
        let rightToLeft = Bool.random()
        let baseY = area.height * CGFloat.random(in: 0.78...0.93)

        for i in 0..<count {
            let bird = Bird(style: style)
            let lag = Double(i) * 0.45
            let offsetY = CGFloat(i) * -7 + CGFloat.random(in: -3...3)
            let startX: CGFloat = rightToLeft ? area.width + 40 : -40
            let endX: CGFloat = rightToLeft ? -40 : area.width + 40
            bird.position = CGPoint(x: startX, y: baseY + offsetY)
            bird.xScale = rightToLeft ? -1 : 1
            addChild(bird)
            bird.run(.sequence([
                .wait(forDuration: lag),
                .move(to: CGPoint(x: endX, y: baseY + offsetY + CGFloat.random(in: -20...20)),
                      duration: 15 + Double.random(in: -2...2)),
                .removeFromParent()
            ]))
        }
    }
}

// MARK: -

/// Tonight's moon, in tonight's phase, at tonight's hour.
private final class Moon: SKNode {

    private let disc = SKShapeNode()
    private let radius: CGFloat = 15

    init(style: GardenStyle) {
        super.init()
        let phase = MoonPhase.fraction(at: Date())
        disc.path = Moon.path(radius: radius, phase: phase)
        disc.fillColor = style.isLight ? UIColor(hex: 0x6B6154) : UIColor(hex: 0xE9E4D6)
        disc.strokeColor = .clear
        disc.alpha = style.isLight ? 0.30 : 0.60

        // A flat disc at five percent has a hard edge, which reads as a rendering
        // artefact rather than as light. SpriteKit's own glow falls off softly.
        disc.glowWidth = style.isLight ? 0 : 9

        zPosition = -50   // behind everything that grows
        addChild(disc)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func place(in area: CGSize) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let hour = Double(parts.hour ?? 22) + Double(parts.minute ?? 0) / 60
        guard let t = MoonPhase.arcPosition(hour: hour), area.width > 0 else {
            isHidden = true
            return
        }
        isHidden = false
        // Rises in the east, crosses high, sets in the west.
        position = CGPoint(x: area.width * CGFloat(0.86 - 0.72 * t),
                           y: area.height * CGFloat(0.70 + 0.19 * sin(.pi * t)))
    }

    /// The lit part of the disc: a semicircular limb closed by the terminator,
    /// which is an ellipse whose width is the cosine of the phase. At full the
    /// ellipse inverts and the two halves make a circle.
    static func path(radius r: CGFloat, phase p: Double) -> CGPath {
        let path = CGMutablePath()
        let k = CGFloat(cos(2 * Double.pi * p))
        path.addArc(center: .zero, radius: r, startAngle: -.pi / 2, endAngle: .pi / 2,
                    clockwise: false)
        let terminator = CGAffineTransform(scaleX: k, y: 1)
        path.addArc(center: .zero, radius: r, startAngle: .pi / 2, endAngle: -.pi / 2,
                    clockwise: true, transform: terminator)
        path.closeSubpath()

        // Waning moons are lit on the other side.
        guard p > 0.5 else { return path }
        var flip = CGAffineTransform(scaleX: -1, y: 1)
        return path.copy(using: &flip) ?? path
    }
}

// MARK: -

private final class Bird: SKNode {

    init(style: GardenStyle) {
        super.init()
        let wing = SKShapeNode(path: Bird.silhouette())
        wing.strokeColor = style.isLight ? UIColor(hex: 0x3A332B) : UIColor(hex: 0xB9B4C4)
        wing.lineWidth = 1.3
        wing.lineCap = .round
        wing.fillColor = .clear
        wing.alpha = 0.5
        addChild(wing)
        zPosition = 48

        // Slow, shallow beats. Anything faster reads as a moth.
        wing.run(.repeatForever(.sequence([
            .scaleY(to: 0.35, duration: 0.42),
            .scaleY(to: 1.0, duration: 0.42)
        ])))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private static func silhouette() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -5.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: -1.4), control: CGPoint(x: -2.6, y: 3.0))
        p.addQuadCurve(to: CGPoint(x: 5.5, y: 0), control: CGPoint(x: 2.6, y: 3.0))
        return p
    }
}

// MARK: -

private final class Seed: SKShapeNode {

    init(style: GardenStyle) {
        super.init()
        path = CGPath(ellipseIn: CGRect(x: -1.2, y: -1.2, width: 2.4, height: 2.4), transform: nil)
        fillColor = style.isLight ? UIColor(hex: 0x6A6255) : UIColor(hex: 0xDDD6C4)
        strokeColor = .clear
        alpha = 0.0
        zPosition = 42
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Lifts, wanders sideways, and is gone. Never lands.
    func drift(in area: CGSize) {
        let rise = CGFloat.random(in: 90...190)
        let sideways = CGFloat.random(in: -70...70)
        let duration = Double.random(in: 4.5...7.5)
        let wander = SKAction.moveBy(x: sideways, y: rise, duration: duration)
        wander.timingMode = .easeOut
        run(.sequence([
            .group([
                .sequence([.fadeAlpha(to: 0.55, duration: 0.6),
                           .wait(forDuration: duration - 2.0),
                           .fadeOut(withDuration: 1.4)]),
                wander
            ]),
            .removeFromParent()
        ]))
    }
}

// MARK: -

private final class Butterfly: SKNode {

    private let leftWing = SKShapeNode()
    private let rightWing = SKShapeNode()
    private var resting = false

    init(style: GardenStyle) {
        super.init()
        let path = Butterfly.wingPath()
        for (wing, sign) in [(leftWing, CGFloat(-1)), (rightWing, CGFloat(1))] {
            wing.path = path
            wing.xScale = sign
            wing.fillColor = Butterfly.colour(for: style)
            wing.strokeColor = .clear
            wing.alpha = 0.85
            addChild(wing)
        }
        zPosition = 40
        flap()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// A pale moth vanishes on paper; on paper it has to be a dark one.
    static func colour(for style: GardenStyle) -> UIColor {
        style.isLight
            ? UIColor(hue: 0.07, saturation: 0.34, brightness: 0.34, alpha: 1)
            : UIColor(hue: 0.09, saturation: 0.22, brightness: 0.92, alpha: 1)
    }

    func recolour(for style: GardenStyle) {
        let colour = Butterfly.colour(for: style)
        leftWing.fillColor = colour
        rightWing.fillColor = colour
    }

    private static func wingPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 9.0, y: 2.0),
                   control1: CGPoint(x: 3.5, y: 8.4), control2: CGPoint(x: 9.0, y: 7.7))
        p.addCurve(to: .zero,
                   control1: CGPoint(x: 9.0, y: -5.6), control2: CGPoint(x: 2.8, y: -4.2))
        p.closeSubpath()
        return p
    }

    /// Wings keep moving even at rest, just more slowly.
    private func flap() {
        let speed: TimeInterval = resting ? 0.42 : 0.16
        let close: CGFloat = resting ? 0.55 : 0.18
        leftWing.removeAllActions(); rightWing.removeAllActions()
        for (wing, sign) in [(leftWing, CGFloat(-1)), (rightWing, CGFloat(1))] {
            wing.run(.repeatForever(.sequence([
                .scaleX(to: sign * close, duration: speed),
                .scaleX(to: sign * 1.0, duration: speed)
            ])))
        }
    }

    func settle(near point: CGPoint) {
        removeAction(forKey: "travel")
        resting = false
        flap()
        // Comes to rest just beside the flower, never on top of it.
        let target = CGPoint(x: point.x + 11, y: point.y + 7)
        let travel = SKAction.move(to: target, duration: 2.6)
        travel.timingMode = .easeInEaseOut
        run(.sequence([
            travel,
            .run { [weak self] in
                self?.resting = true
                self?.flap()
            }
        ]), withKey: "travel")
    }

    func leave() {
        removeAllActions()
        run(.sequence([
            .group([.moveBy(x: 60, y: 90, duration: 2.4), .fadeOut(withDuration: 2.4)]),
            .removeFromParent()
        ]))
    }
}

// MARK: -

private final class Firefly: SKShapeNode {

    private let seed: Int

    init(seed: Int) {
        self.seed = seed
        super.init()
        path = CGPath(ellipseIn: CGRect(x: -1.6, y: -1.6, width: 3.2, height: 3.2), transform: nil)
        fillColor = UIColor(hue: 0.13, saturation: 0.35, brightness: 1.0, alpha: 1)
        strokeColor = .clear
        alpha = 0.12
        zPosition = 45
        glowWidth = 3.0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func wander(in area: CGSize) {
        let drift = SKAction.sequence([
            .move(by: CGVector(dx: CGFloat((seed * 29) % 60) - 30,
                               dy: CGFloat((seed * 17) % 40) - 20), duration: 6.0 + Double(seed % 4)),
            .move(by: CGVector(dx: CGFloat((seed * 13) % 60) - 30,
                               dy: CGFloat((seed * 41) % 40) - 20), duration: 6.0 + Double(seed % 3))
        ])
        drift.timingMode = .easeInEaseOut
        run(.repeatForever(drift))
    }

    func pulse() {
        removeAction(forKey: "pulse")
        run(.sequence([
            .fadeAlpha(to: 0.85, duration: 0.10),
            .fadeAlpha(to: 0.12, duration: 0.75)
        ]), withKey: "pulse")
    }
}
