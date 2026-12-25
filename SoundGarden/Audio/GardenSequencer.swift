import SwiftUI
import QuartzCore
import os

/// Holds a garden and sounds it against the musical clock.
///
/// Nothing here sweeps a playhead. Each flower has its own period — 16 beats low,
/// 8 mid, 4 high — so the patterns slide in and out of phase and the loop never
/// repeats exactly, while every onset still lands on the one shared grid.
final class GardenSequencer: ObservableObject {

    @Published private(set) var garden: Garden

    let clock: MusicalClock

    /// Both the note and the bloom are triggered from here, inside one
    /// synchronous call, which is the only reason they can be trusted to stay
    /// together. Phase 3's scene hangs the bloom on it; list playback leaves it nil.
    var onSounded: ((Flower) -> Void)?

    /// Raised whenever the garden changes, so the store can persist it. There is
    /// no save button in this app.
    var onChanged: ((Garden) -> Void)?

    var flowers: [Flower] { garden.flowers }

    private var displayLink: CADisplayLink?
    private var backgroundTimer: DispatchSourceTimer?

    /// Whichever sequencer is currently sounding. The app needs to reach it on a
    /// scene phase change without knowing whether the music is coming from the
    /// list or from an open garden.
    static weak var active: GardenSequencer?

    init(garden: Garden = .untitled()) {
        self.garden = garden
        self.clock = MusicalClock(engine: GardenAudio.shared.engine)
        clock.bpm = garden.bpm
    }

    deinit {
        displayLink?.invalidate()
        backgroundTimer?.cancel()
    }

    func load(_ garden: Garden) {
        self.garden = garden
        clock.bpm = garden.bpm
        clock.reset()
        GardenAudio.shared.setDensity(flowerCount: garden.flowers.count)
    }

    // MARK: Driving

    /// Called once per frame from `GardenScene.update(_:)` when a garden is open.
    func advance() {
        for beat in clock.beatsCrossed() {
            var sounded = 0
            for flower in garden.flowers where flower.sounds(onBeat: beat) {
                sound(flower)
                sounded += 1
            }
            if Self.tracing {
                // The only way to see that the garden is still playing once the
                // screen is locked and nothing is being drawn. Off unless asked for.
                // .notice, not .debug: debug-level entries are memory-only and
                // never reach the log store, which is the only place this can be
                // read from once the app is in the background.
                Self.log.notice("beat \(beat, privacy: .public) sounded \(sounded, privacy: .public)")
            }
        }
    }

    #if DEBUG
    private static let tracing = ProcessInfo.processInfo.environment["TRACE_BEATS"] != nil
    #else
    private static let tracing = false
    #endif
    private static let log = Logger(subsystem: "app.soundgarden", category: "sequencer")

    /// Used when a garden plays from the list, where there is no scene to drive
    /// it. The display link retains its target, so `stopSelfDriving` is not
    /// optional.
    func startSelfDriving() {
        guard displayLink == nil else { return }
        clock.reset()
        becomeActive()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stopSelfDriving() {
        displayLink?.invalidate()
        displayLink = nil
        endBackgroundDriving()
        GardenAudio.shared.allNotesOff()
        if Self.active === self {
            Self.active = nil
            NowPlaying.shared.ended()
        }
    }

    /// Marks this sequencer as the one making sound, and puts its garden on the
    /// Lock Screen.
    func becomeActive() {
        Self.active = self
        GardenAudio.shared.setDensity(flowerCount: garden.flowers.count)
        NowPlaying.shared.onPlay = { [weak self] in self?.resumeFromRemote() }
        NowPlaying.shared.onPause = { [weak self] in self?.pauseFromRemote() }
        NowPlaying.shared.began(garden: garden)
    }

    func resignActive() {
        endBackgroundDriving()
        if Self.active === self {
            Self.active = nil
            NowPlaying.shared.ended()
        }
    }

    // MARK: Playing on past the screen lock

    /// A display link stops when the screen locks, and so does `SKScene.update`.
    /// Either would take the music down with it, so once the app is no longer in
    /// front the beat is polled from a timer instead. The app keeps running
    /// because it has the audio background mode and is actually playing.
    func beginBackgroundDriving() {
        guard backgroundTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        // Nothing is being drawn, so this only has to be finer than a beat.
        timer.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(8))
        timer.setEventHandler { [weak self] in self?.advance() }
        timer.resume()
        backgroundTimer = timer
    }

    func endBackgroundDriving() {
        backgroundTimer?.cancel()
        backgroundTimer = nil
    }

    private func pauseFromRemote() {
        endBackgroundDriving()
        displayLink?.isPaused = true
        GardenAudio.shared.allNotesOff()
        NowPlaying.shared.paused()
    }

    private func resumeFromRemote() {
        GardenAudio.shared.resume()
        clock.reset()
        displayLink?.isPaused = false
        beginBackgroundDriving()
        NowPlaying.shared.began(garden: garden)
    }

    var isSelfDriving: Bool { displayLink != nil }

    @objc private func tick() { advance() }

    private func sound(_ flower: Flower) {
        GardenAudio.shared.play(species: flower.species,
                                row: flower.row,
                                velocity: flower.velocity,
                                mode: garden.scaleMode)
        onSounded?(flower)
    }

    // MARK: Editing

    /// One flower per cell. Planting on an occupied cell does nothing.
    @discardableResult
    func plant(column: Int, row: Int, species: Species) -> Flower? {
        guard (0..<Scale.columnCount).contains(column),
              (0..<Scale.rowCount).contains(row),
              !garden.flowers.contains(where: { $0.column == column && $0.row == row })
        else { return nil }

        // A little variation, so pile-ups on the downbeat do not add coherently.
        let flower = Flower(column: column, row: row, species: species,
                            velocity: UInt8.random(in: 68...92))
        garden.flowers.append(flower)
        commit()
        sound(flower)   // planting is immediate; it joins the loop from the next pass
        return flower
    }

    func remove(_ flower: Flower) {
        garden.flowers.removeAll { $0.id == flower.id }
        commit()
    }

    func flower(atColumn column: Int, row: Int) -> Flower? {
        garden.flowers.first { $0.column == column && $0.row == row }
    }

    func setStyle(_ style: GardenStyle) {
        guard garden.style != style else { return }
        garden.style = style
        commit()
    }

    func rename(to name: String) {
        garden.name = name
        commit()
    }

    private func commit() {
        garden.modifiedAt = Date()
        GardenAudio.shared.setDensity(flowerCount: garden.flowers.count)
        onChanged?(garden)
    }
}
