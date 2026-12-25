import SpriteKit
import os

/// The garden canvas.
///
/// The scene owns no timing of its own. Every frame it asks the musical clock
/// which beats have passed and sounds the flowers that fall on them; the bloom
/// animation is triggered inside that same synchronous call, so the note and the
/// light cannot drift apart no matter how the frame rate behaves.
final class GardenScene: SKScene {

    /// Listen Mode is the same garden with everything taken away: the flowers
    /// fall back to silhouettes, the ground breathes, and only the light moves.
    enum Presentation { case editing, listening }

    let sequencer: GardenSequencer
    var selectedSpecies: Species = .bellflower

    private(set) var presentation: Presentation = .editing

    /// Raised on any touch, so the chrome knows the player is still here.
    var onInteraction: (() -> Void)?

    private let flowerLayer = SKNode()
    private let ambient = AmbientLife()
    private var background: BackgroundNode?
    private var nodes: [UUID: FlowerNode] = [:]
    private weak var longPress: UILongPressGestureRecognizer?

    private var grid: GardenGrid {
        GardenGrid(size: size,
                   yAxis: .upward,
                   insets: .init(top: 68,        // the status bar and the island
                                 bottom: 64,     // bells hang below their stem
                                 leading: 14,
                                 trailing: 46))  // reserved for the species strip
    }

    init(sequencer: GardenSequencer) {
        self.sequencer = sequencer
        // Size is a placeholder; .resizeFill hands us the view's real size.
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        anchorPoint = .zero
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Lifecycle

    override func didMove(to view: SKView) {
        backgroundColor = sequencer.garden.style.sky().bottom

        if background == nil {
            let node = BackgroundNode(size: size, style: sequencer.garden.style)
            addChild(node)
            background = node
        }
        if flowerLayer.parent == nil {
            addChild(flowerLayer)
        }
        if ambient.parent == nil {
            addChild(ambient)
        }
        // Only once the layers exist — this fills them.
        rebuildFlowers()

        sequencer.onSounded = { [weak self] flower in
            guard let self else { return }
            if let node = nodes[flower.id] {
                node.bloom()
                // Somewhere for the butterfly to go on a garden nobody is editing.
                ambient.flowerOpened(at: node.position, immediately: true)
            }
            ambient.pulse()
        }

        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        press.minimumPressDuration = 0.5
        press.isEnabled = presentation == .editing
        view.addGestureRecognizer(press)
        longPress = press

    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        background?.resize(to: size)
        layoutFlowers()
    }

    override func update(_ currentTime: TimeInterval) {
        sequencer.advance()
        if Self.tracingPerf { samplePerformance(at: currentTime) }

        // The hour only has to be consulted about as often as it changes.
        if currentTime - lastAmbientCheck > 30 {
            lastAmbientCheck = currentTime
            refreshAmbient()
        }
    }

    private var lastAmbientCheck: TimeInterval = 0

    // MARK: Performance tracing

    #if DEBUG
    private static let tracingPerf = ProcessInfo.processInfo.environment["TRACE_PERF"] != nil
    #else
    private static let tracingPerf = false
    #endif
    private static let perfLog = Logger(subsystem: "app.soundgarden", category: "perf")

    private var lastFrameTime: TimeInterval = 0
    private var frameSamples: [Double] = []
    private var lastPerfReport: TimeInterval = 0

    /// Counts every node in the tree, not just the direct children, because the
    /// cost being measured is per shape rather than per flower.
    private func totalNodeCount(_ node: SKNode) -> Int {
        node.children.reduce(1) { $0 + totalNodeCount($1) }
    }

    private func samplePerformance(at currentTime: TimeInterval) {
        if lastFrameTime > 0 {
            frameSamples.append(currentTime - lastFrameTime)
        }
        lastFrameTime = currentTime

        guard currentTime - lastPerfReport > 2.0, frameSamples.count > 10 else { return }
        lastPerfReport = currentTime

        let sorted = frameSamples.sorted()
        let median = sorted[sorted.count / 2]
        let worst = sorted[sorted.count - 1]
        let p95 = sorted[min(Int(0.95 * Double(sorted.count)), sorted.count - 1)]
        frameSamples.removeAll(keepingCapacity: true)

        Self.perfLog.notice("""
            flowers \(self.sequencer.flowers.count, privacy: .public)             nodes \(self.totalNodeCount(self), privacy: .public)             frame median \(median * 1000, format: .fixed(precision: 2), privacy: .public)ms             p95 \(p95 * 1000, format: .fixed(precision: 2), privacy: .public)ms             worst \(worst * 1000, format: .fixed(precision: 2), privacy: .public)ms
            """)
    }

    private func refreshAmbient() {
        ambient.update(flowerCount: sequencer.flowers.count, area: size,
                       style: sequencer.garden.style)
    }

    // MARK: Presentation

    func setPresentation(_ new: Presentation, animated: Bool = true) {
        guard new != presentation else { return }
        presentation = new
        let listening = new == .listening
        for node in nodes.values { node.setListening(listening, animated: animated) }
        background?.setBreathing(listening)
        longPress?.isEnabled = !listening
    }

    // MARK: Planting

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInteraction?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        plant(at: touch.location(in: self))
    }

    private func plant(at point: CGPoint) {
        // Listen Mode is for listening. Nothing on this screen edits anything.
        guard presentation == .editing else { return }

        let (column, row) = grid.cell(at: point)
        guard let flower = sequencer.plant(column: column, row: row, species: selectedSpecies) else {
            return   // the cell was taken; one flower per cell
        }
        let node = add(flower)
        node.grow()
        refreshAmbient()
        ambient.flowerOpened(at: node.position, immediately: true)
        // `plant` sounds the flower immediately, before the node existed, so the
        // first bloom is triggered here rather than through the callback.
        node.bloom()
    }

    @discardableResult
    private func add(_ flower: Flower) -> FlowerNode {
        let position = grid.point(column: flower.column, row: flower.row)
        let node = FlowerNode(flower: flower, stemHeight: position.y,
                              style: sequencer.garden.style)
        node.position = position
        node.setListening(presentation == .listening, animated: false)
        node.zPosition = CGFloat(flower.row)
        flowerLayer.addChild(node)
        nodes[flower.id] = node
        return node
    }

    // MARK: Removing

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let view else { return }
        let point = convertPoint(fromView: gesture.location(in: view))
        let (column, row) = grid.cell(at: point)
        guard let flower = sequencer.flower(atColumn: column, row: row),
              let node = nodes[flower.id] else { return }

        sequencer.remove(flower)
        nodes[flower.id] = nil
        node.wither { }
        refreshAmbient()
    }

    #if DEBUG
    /// Removes a flower on a timer so the wither animation can be watched
    /// without a long press. DEV_LAUNCH=wither only.
    func debugWitherOne(after delay: TimeInterval) {
        run(.sequence([
            .wait(forDuration: delay),
            .run { [weak self] in
                guard let self, let flower = sequencer.flowers.first(where: { $0.row > 8 }),
                      let node = nodes[flower.id] else { return }
                sequencer.remove(flower)
                nodes[flower.id] = nil
                node.wither { }
                refreshAmbient()
            }
        ]))
    }
    #endif

    // MARK: Layout

    /// Rebuilds positions after a rotation or resize. Stems are rebuilt because
    /// their length is a function of how high the flower sits.
    private func layoutFlowers() {
        rebuildFlowers()
    }

    /// Called when a different garden is loaded into the sequencer.
    func reloadGarden() {
        guard scene != nil else { return }
        applyStyle()
        rebuildFlowers()
    }

    /// Switching style repaints the ground and throws away the other style's
    /// flower textures, which are dead weight once they are off screen.
    func applyStyle() {
        let style = sequencer.garden.style
        FlowerTextureCache.discardHeads(except: style)
        background?.apply(style: style)
        backgroundColor = style.sky().bottom
    }

    /// Draws whatever the sequencer is currently holding, already grown. Used on
    /// first appearance and after a resize.
    private func rebuildFlowers() {
        for node in nodes.values { node.removeFromParent() }
        nodes.removeAll()
        for flower in sequencer.flowers {
            add(flower).stemPivotToFullHeight()
        }
        refreshAmbient()
    }
}
