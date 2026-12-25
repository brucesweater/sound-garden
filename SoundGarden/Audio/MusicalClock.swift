import AVFoundation

/// The garden's sense of time, taken from the audio engine's own render clock.
///
/// Deliberately not a `Timer`, not `DispatchQueue.asyncAfter`, and not a frame
/// counter — every one of those drifts audibly against the audio within a minute,
/// because they are scheduled against a different clock than the one actually
/// producing samples. Reading `lastRenderTime` means the beat is defined by the
/// samples that have really been rendered, so it cannot drift by construction.
final class MusicalClock {

    /// Exposed nowhere in the UI. Changing it changes every existing garden.
    var bpm: Double = 64

    var beatDuration: Double { 60.0 / bpm }

    private unowned let engine: AVAudioEngine

    /// Sample position of the moment the clock first read a valid render time.
    /// Without this the beat would jump whenever the engine restarts.
    private var originSeconds: Double?
    private var lastWholeBeat: Int = -1

    /// If the app was suspended for a while, don't fire every beat we missed in
    /// one burst — skip forward silently instead.
    private let maxCatchUpBeats = 4

    /// The engine is injected rather than reached for through a singleton, so
    /// the clock can be exercised against a bare engine in a test harness.
    init(engine: AVAudioEngine) {
        self.engine = engine
    }

    /// Seconds of audio actually rendered since the clock started.
    private func renderedSeconds() -> Double? {
        guard let t = engine.outputNode.lastRenderTime, t.isSampleTimeValid else { return nil }
        let seconds = Double(t.sampleTime) / t.sampleRate
        guard let origin = originSeconds else {
            originSeconds = seconds
            return 0
        }
        // A restart resets sampleTime; re-anchor rather than jumping backwards.
        if seconds < origin {
            originSeconds = seconds
            return 0
        }
        return seconds - origin
    }

    /// Fractional position in the loop. Phase 3 uses this to place a playhead-free
    /// visual pulse; nothing musical should read it directly.
    func currentBeat() -> Double {
        guard let seconds = renderedSeconds() else { return 0 }
        return seconds / beatDuration
    }

    /// Every whole beat crossed since the previous call, in order.
    /// Returns an empty array on the vast majority of frames.
    func beatsCrossed() -> [Int] {
        guard let seconds = renderedSeconds() else { return [] }
        let whole = Int(floor(seconds / beatDuration))
        guard whole > lastWholeBeat else { return [] }

        if lastWholeBeat < 0 {
            lastWholeBeat = whole
            return [whole]
        }
        if whole - lastWholeBeat > maxCatchUpBeats {
            lastWholeBeat = whole
            return [whole]
        }
        let crossed = Array((lastWholeBeat + 1)...whole)
        lastWholeBeat = whole
        return crossed
    }

    /// Called when the engine stops and restarts, so the next read re-anchors.
    func reset() {
        originSeconds = nil
        lastWholeBeat = -1
    }
}
