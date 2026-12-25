import AVFoundation
import os

/// The garden's whole signal path.
///
///   [bellflower] ┐
///   [camellia]   │
///   [dandelion]  ├─→ voiceBus ─→ reverb (cathedral, 45% wet) ─→ limiter ─→ mainMixer
///   [reed]       │
///   [primrose]   ┘
///
final class GardenAudio {

    static let shared = GardenAudio()

    /// Structured rather than `print`: these fire on real device conditions —
    /// a session another app is holding, an engine that will not restart — and
    /// they need to be findable in a log taken from someone else's phone.
    private static let log = Logger(subsystem: "app.soundgarden", category: "audio")

    let engine = AVAudioEngine()
    private let voiceBus = AVAudioMixerNode()
    private let reverb = AVAudioUnitReverb()
    private let limiter: AVAudioUnitEffect

    private(set) var instruments: [Species: Instrument] = [:]
    /// Level for a garden at or below the reference size. Anything fuller is
    /// trimmed down from here.
    static let baseVoiceVolume = 0.85

    private(set) var densityTrim: Double = 1.0
    private(set) var sampleRate: Double = 44_100
    private(set) var isRunning = false

    /// Note-offs are scheduled here so they never contend with the audio thread.
    private let releaseQueue = DispatchQueue(label: "app.soundgarden.release")

    private init() {
        var desc = AudioComponentDescription()
        desc.componentType = kAudioUnitType_Effect
        desc.componentSubType = kAudioUnitSubType_PeakLimiter
        desc.componentManufacturer = kAudioUnitManufacturer_Apple
        limiter = AVAudioUnitEffect(audioComponentDescription: desc)
    }

    // MARK: Lifecycle

    func start() {
        guard !isRunning else { return }
        configureSession()
        buildGraphIfNeeded()
        observeSystemEvents()
        startEngine()
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // .playback keeps the garden singing with the screen locked.
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
        } catch {
            Self.log.error("session setup failed: \(error.localizedDescription, privacy: .public)")
        }
        sampleRate = session.sampleRate > 0 ? session.sampleRate : 44_100
    }

    private var graphBuilt = false

    private func buildGraphIfNeeded() {
        guard !graphBuilt else { return }
        graphBuilt = true

        engine.attach(voiceBus)
        engine.attach(reverb)
        engine.attach(limiter)

        reverb.loadFactoryPreset(.cathedral)
        reverb.wetDryMix = 45

        // Headroom, set by offline measurement of real gardens rather than by ear.
        // The density trim rides on top of this; see `setDensity`.
        voiceBus.outputVolume = Float(Self.baseVoiceVolume)

        let stereo = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        engine.connect(voiceBus, to: reverb, format: stereo)
        engine.connect(reverb, to: limiter, format: stereo)
        engine.connect(limiter, to: engine.mainMixerNode, format: stereo)

        for species in Species.allCases {
            let instrument = InstrumentFactory.make(for: species, sampleRate: sampleRate)
            engine.attach(instrument.node)
            engine.connect(instrument.node, to: voiceBus, format: instrument.connectionFormat)
            instruments[species] = instrument
        }
    }

    private func startEngine() {
        do {
            engine.prepare()
            try engine.start()
            isRunning = true
        } catch {
            isRunning = false
            Self.log.error("engine failed to start: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop() {
        guard isRunning else { return }
        allNotesOff()
        engine.pause()
        isRunning = false
    }

    func resume() {
        guard !isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            isRunning = true
        } catch {
            Self.log.error("resume failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Tells the engine how full the garden is. Applied on the bus rather than
    /// per note, so it works the same whether the voices are synthesised or
    /// sampled, and so the engine smooths the change for us.
    func setDensity(flowerCount: Int) {
        let trim = Loudness.trim(forFlowerCount: flowerCount)
        guard abs(trim - densityTrim) > 0.001 else { return }
        densityTrim = trim
        voiceBus.outputVolume = Float(Self.baseVoiceVolume * trim)
    }

    // MARK: Playing

    /// Sound a flower. `row` is a garden row, not a MIDI note — the caller never
    /// sees pitch numbers.
    func play(species: Species, row: Int, velocity: UInt8 = 80, mode: ScaleMode = .majorPentatonic) {
        guard let instrument = instruments[species] else { return }
        let note = Scale.midiNote(row: row, mode: mode)
        instrument.noteOn(note, velocity: velocity)
        releaseQueue.asyncAfter(deadline: .now() + species.noteLength) { [weak instrument] in
            instrument?.noteOff(note)
        }
    }

    func allNotesOff() {
        instruments.values.forEach { $0.allNotesOff() }
    }

    // MARK: System events

    private var observing = false

    private func observeSystemEvents() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default

        center.addObserver(forName: AVAudioSession.interruptionNotification,
                           object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                self.stop()
            case .ended:
                let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
                if options.contains(.shouldResume) { self.resume() }
            @unknown default:
                break
            }
        }

        center.addObserver(forName: AVAudioSession.routeChangeNotification,
                           object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            // Headphones pulled out: go quiet rather than blaring from the speaker.
            if reason == .oldDeviceUnavailable { self.stop() }
        }

        center.addObserver(forName: .AVAudioEngineConfigurationChange,
                           object: engine, queue: .main) { [weak self] _ in
            guard let self, self.isRunning else { return }
            self.isRunning = false
            self.resume()
        }
    }
}
