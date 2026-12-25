import SpriteKit
import UIKit

/// The night the garden sits in: deep indigo at the top, warm charcoal at the
/// bottom. Drawn once into a texture rather than per frame — it changes at most
/// once a minute, and only in Phase 7 when it starts tracking time of day.
final class BackgroundNode: SKSpriteNode {

    private var renderedSize: CGSize = .zero
    private var renderedSky: (top: UIColor, bottom: UIColor)?
    private let breath = SKSpriteNode()
    private let grain = SKSpriteNode()
    private var style: GardenStyle = .night

    init(size: CGSize, style: GardenStyle = .night) {
        self.style = style
        super.init(texture: nil, color: .clear, size: size)
        anchorPoint = .zero
        zPosition = -100

        // A second, warmer wash laid over the gradient. Its alpha is what
        // breathes; the gradient underneath never moves.
        breath.anchorPoint = .zero
        breath.color = AppTheme.breathUI
        breath.colorBlendFactor = 1
        breath.alpha = 0
        breath.zPosition = 1
        addChild(breath)

        grain.anchorPoint = .zero
        grain.zPosition = 2
        grain.alpha = 0
        addChild(grain)

        resize(to: size)
        followTimeOfDay()
    }

    /// The sky shifts with the real hour, but never fast enough to catch it
    /// moving. Checked once a minute; redrawn only when the colours have actually
    /// changed, because regenerating a full-screen texture is not free.
    private func followTimeOfDay() {
        run(.repeatForever(.sequence([
            .wait(forDuration: 60),
            .run { [weak self] in self?.refreshSky() }
        ])), withKey: "timeOfDay")
    }

    /// Repaints for a new style. The time-of-day tint only applies to the night.
    func apply(style: GardenStyle) {
        self.style = style
        renderedSky = nil
        refreshSky()
        if style.hasGrain {
            grain.texture = FlowerTextureCache.paperGrain
            grain.texture?.filteringMode = .nearest
            grain.size = renderedSize
            grain.alpha = 0.5
        } else {
            grain.alpha = 0
        }
    }

    private func refreshSky() {
        guard style.followsTimeOfDay || renderedSky == nil else { return }
        let sky = style.sky()
        guard !matchesRendered(sky) else { return }
        renderedSky = sky
        texture = SKTexture(image: Self.gradient(size: renderedSize, sky: sky))
    }

    private func matchesRendered(_ sky: (top: UIColor, bottom: UIColor)) -> Bool {
        guard let rendered = renderedSky else { return false }
        return rendered.top == sky.top && rendered.bottom == sky.bottom
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func resize(to newSize: CGSize) {
        guard newSize.width > 0, newSize.height > 0 else { return }
        // Regenerating the texture is not free; skip sub-point jitter.
        guard abs(newSize.width - renderedSize.width) > 0.5
                || abs(newSize.height - renderedSize.height) > 0.5 else {
            size = newSize
            return
        }
        renderedSize = newSize
        size = newSize
        breath.size = newSize
        let sky = style.sky()
        renderedSky = sky
        grain.size = newSize
        texture = SKTexture(image: Self.gradient(size: newSize, sky: sky))
    }

    /// Slow enough that you notice it has changed rather than watching it change.
    func setBreathing(_ on: Bool) {
        breath.removeAllActions()
        if on {
            breath.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.16, duration: 5.5).eased(),
                .fadeAlpha(to: 0.02, duration: 5.5).eased()
            ])))
        } else {
            breath.run(.fadeAlpha(to: 0, duration: 1.2))
        }
    }

    private static func gradient(size: CGSize,
                                 sky: (top: UIColor, bottom: UIColor)) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let cg = context.cgContext
            let colors = [sky.top.cgColor, sky.bottom.cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors,
                                            locations: [0.0, 1.0]) else { return }
            // The renderer's origin is top-left, so this runs indigo → charcoal
            // downward, which is the way round the spec asks for.
            cg.drawLinearGradient(gradient,
                                  start: CGPoint(x: 0, y: 0),
                                  end: CGPoint(x: 0, y: size.height),
                                  options: [])
        }
    }
}

private extension SKAction {
    func eased() -> SKAction {
        timingMode = .easeInEaseOut
        return self
    }
}
