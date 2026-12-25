import AVFoundation
import os

/// Additive stand-in for a real sampled instrument.
///
/// Placeholder in the sense that the *source material* is synthesised — but the
/// envelope and partial behaviour are the real thing, so tuning the timbres here
/// is not wasted work when samples arrive.
final class SynthInstrument: Instrument {

    private let core: SynthCore
    private let sourceNode: AVAudioSourceNode
    private let format: AVAudioFormat

    var node: AVAudioNode { sourceNode }
    var connectionFormat: AVAudioFormat? { format }

    init(timbre: Timbre, sampleRate: Double, maxVoices: Int = 64) {
        let core = SynthCore(timbre: timbre, sampleRate: sampleRate, maxVoices: maxVoices)
        self.core = core
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        // The block captures `core`, never `self` — no retain cycle through the node.
        self.sourceNode = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let raw = buffers[0].mData else { return noErr }
            let out = raw.assumingMemoryBound(to: Float.self)
            core.render(frames: Int(frameCount), into: out)
            // Mono source feeding a multi-channel buffer: copy across.
            for b in 1..<buffers.count {
                if let dst = buffers[b].mData {
                    dst.copyMemory(from: raw, byteCount: Int(buffers[0].mDataByteSize))
                }
            }
            return noErr
        }
    }

    func noteOn(_ note: UInt8, velocity: UInt8) { core.post(.noteOn, note: note, velocity: velocity) }
    func noteOff(_ note: UInt8) { core.post(.noteOff, note: note, velocity: 0) }
    func allNotesOff() { core.post(.allOff, note: 0, velocity: 0) }

    var diagnostics: (stolen: Int, peakVoices: Int, cap: Int) { (core.stolenVoices, core.peakActiveVoices, core.voiceCapacity) }
}

// MARK: -

/// The part that runs on the audio thread. Everything it touches is
/// pre-allocated; it never takes a blocking lock and never allocates.
final class SynthCore {

    enum EventKind: Int32 { case noteOn = 0, noteOff = 1, allOff = 2 }

    private struct Event {
        var kind: Int32 = 0
        var note: Int32 = 0
        var velocity: Int32 = 0
    }

    private let timbre: Timbre
    private let sampleRate: Double
    private let maxVoices: Int
    private let partialCount: Int
    private let maxFrames = 8192

    // Per voice.
    private let vActive: UnsafeMutablePointer<Bool>
    private let vNote: UnsafeMutablePointer<Int32>
    private let vOrder: UnsafeMutablePointer<UInt64>
    private let vEnv: UnsafeMutablePointer<Double>      // attack ramp, 0...1
    private let vEnvInc: UnsafeMutablePointer<Double>
    private let vReleased: UnsafeMutablePointer<Bool>

    // Per voice × partial, flattened.
    private let pPhase: UnsafeMutablePointer<Double>    // in table-index units
    private let pInc: UnsafeMutablePointer<Double>
    private let pAmp: UnsafeMutablePointer<Double>
    private let pDecay: UnsafeMutablePointer<Double>    // per-sample amplitude multiplier

    private let envScratch: UnsafeMutablePointer<Double>

    // Control thread → audio thread.
    private static let eventCapacity = 256
    private let events: UnsafeMutablePointer<Event>
    private var eventHead = 0
    private var eventTail = 0
    private let lock: UnsafeMutablePointer<os_unfair_lock>

    /// Per-voice trim. Chosen by measurement: a sixteen-flower garden peaks near
    /// -9 dBFS and a forty-flower one near -3 dBFS, so the limiter downstream
    /// stays a safety net and never becomes part of the mix.
    private static let voiceLevel = 0.26

    /// Diagnostics. Read from the offline harness to see whether density is
    /// costing us voices rather than only headroom.
    private(set) var stolenVoices = 0
    private(set) var peakActiveVoices = 0
    var voiceCapacity: Int { maxVoices }

    private var orderCounter: UInt64 = 0
    private let releaseFactor: Double

    init(timbre: Timbre, sampleRate: Double, maxVoices: Int) {
        self.timbre = timbre
        self.sampleRate = sampleRate
        self.maxVoices = maxVoices
        self.partialCount = timbre.partials.count

        let vc = maxVoices
        let pc = maxVoices * timbre.partials.count

        vActive = .allocate(capacity: vc);  vActive.initialize(repeating: false, count: vc)
        vNote = .allocate(capacity: vc);    vNote.initialize(repeating: -1, count: vc)
        vOrder = .allocate(capacity: vc);   vOrder.initialize(repeating: 0, count: vc)
        vEnv = .allocate(capacity: vc);     vEnv.initialize(repeating: 0, count: vc)
        vEnvInc = .allocate(capacity: vc);  vEnvInc.initialize(repeating: 1, count: vc)
        vReleased = .allocate(capacity: vc); vReleased.initialize(repeating: false, count: vc)

        pPhase = .allocate(capacity: pc);   pPhase.initialize(repeating: 0, count: pc)
        pInc = .allocate(capacity: pc);     pInc.initialize(repeating: 0, count: pc)
        pAmp = .allocate(capacity: pc);     pAmp.initialize(repeating: 0, count: pc)
        pDecay = .allocate(capacity: pc);   pDecay.initialize(repeating: 0, count: pc)

        envScratch = .allocate(capacity: maxFrames)
        envScratch.initialize(repeating: 0, count: maxFrames)

        events = .allocate(capacity: Self.eventCapacity)
        events.initialize(repeating: Event(), count: Self.eventCapacity)

        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())

        releaseFactor = exp(-1.0 / (timbre.releaseDecay * sampleRate))
    }

    deinit {
        vActive.deallocate(); vNote.deallocate(); vOrder.deallocate()
        vEnv.deallocate(); vEnvInc.deallocate(); vReleased.deallocate()
        pPhase.deallocate(); pInc.deallocate(); pAmp.deallocate(); pDecay.deallocate()
        envScratch.deallocate(); events.deallocate(); lock.deallocate()
    }

    // MARK: Control thread

    func post(_ kind: EventKind, note: UInt8, velocity: UInt8) {
        os_unfair_lock_lock(lock)
        let next = (eventTail + 1) % Self.eventCapacity
        if next != eventHead {
            events[eventTail] = Event(kind: kind.rawValue, note: Int32(note), velocity: Int32(velocity))
            eventTail = next
        }
        os_unfair_lock_unlock(lock)
    }

    // MARK: Audio thread

    func render(frames: Int, into out: UnsafeMutablePointer<Float>) {
        drainEvents()

        for i in 0..<frames { out[i] = 0 }
        guard frames <= maxFrames else { return }

        let table = SineTable.values
        let tableSize = Double(SineTable.size)

        for v in 0..<maxVoices {
            guard vActive[v] else { continue }
            let base = v * partialCount

            // Attack ramp, computed once for the whole voice.
            var env = vEnv[v]
            let inc = vEnvInc[v]
            for i in 0..<frames {
                if env < 1.0 { env = min(1.0, env + inc) }
                envScratch[i] = env
            }
            vEnv[v] = env

            var residual = 0.0
            for p in 0..<partialCount {
                let k = base + p
                var amp = pAmp[k]
                if amp <= 1e-5 { pAmp[k] = 0; continue }
                var phase = pPhase[k]
                let step = pInc[k]
                let decay = pDecay[k]

                for i in 0..<frames {
                    let idx = Int(phase)
                    let frac = phase - Double(idx)
                    let s = table[idx] + (table[idx + 1] - table[idx]) * frac
                    out[i] += Float(s * amp * envScratch[i])
                    amp *= decay
                    phase += step
                    if phase >= tableSize { phase -= tableSize }
                }

                pPhase[k] = phase
                pAmp[k] = amp
                residual += amp
            }

            if residual < 1e-4 {
                vActive[v] = false
                vNote[v] = -1
            }
        }
    }

    private func drainEvents() {
        // Never block the audio thread. Anything we miss is picked up one buffer later.
        guard os_unfair_lock_trylock(lock) else { return }
        while eventHead != eventTail {
            let e = events[eventHead]
            eventHead = (eventHead + 1) % Self.eventCapacity
            switch EventKind(rawValue: e.kind) {
            case .noteOn:  startVoice(note: UInt8(e.note), velocity: UInt8(e.velocity))
            case .noteOff: releaseVoices(note: UInt8(e.note))
            case .allOff:  for v in 0..<maxVoices where vActive[v] { release(voice: v) }
            case .none:    break
            }
        }
        os_unfair_lock_unlock(lock)
    }

    private func startVoice(note: UInt8, velocity: UInt8) {
        // Prefer a free voice. Failing that, take the quietest one rather than the
        // oldest: a voice that has almost faded can be replaced without a click,
        // where cutting off the oldest note can land in the middle of its body.
        var slot = -1
        var quietest = Double.greatestFiniteMagnitude
        for v in 0..<maxVoices {
            if !vActive[v] { slot = v; break }
            var remaining = 0.0
            let base = v * partialCount
            for p in 0..<partialCount { remaining += pAmp[base + p] }
            if remaining < quietest { quietest = remaining; slot = v }
        }
        guard slot >= 0 else { return }
        if vActive[slot] { stolenVoices += 1 }

        var active = 0
        for v in 0..<maxVoices where vActive[v] { active += 1 }
        peakActiveVoices = max(peakActiveVoices, active + (vActive[slot] ? 0 : 1))

        orderCounter &+= 1
        let f0 = Scale.frequency(midi: note)
        let velGain = pow(Double(velocity) / 127.0, 1.6)
        let level = Self.voiceLevel * timbre.gain * velGain

        vActive[slot] = true
        vNote[slot] = Int32(note)
        vOrder[slot] = orderCounter
        vEnv[slot] = 0
        vEnvInc[slot] = 1.0 / max(1.0, timbre.attack * sampleRate)
        vReleased[slot] = false

        let base = slot * partialCount
        for p in 0..<partialCount {
            let partial = timbre.partials[p]
            let freq = f0 * partial.ratio
            let k = base + p
            // Fold anything past Nyquist away rather than letting it alias.
            if freq >= sampleRate * 0.45 {
                pAmp[k] = 0
                pInc[k] = 0
                pPhase[k] = 0
                pDecay[k] = 0
                continue
            }
            pPhase[k] = 0
            pInc[k] = freq / sampleRate * Double(SineTable.size)
            pAmp[k] = partial.amplitude * level
            pDecay[k] = exp(-1.0 / (timbre.decayTime(forRatio: partial.ratio) * sampleRate))
        }
    }

    private func releaseVoices(note: UInt8) {
        for v in 0..<maxVoices where vActive[v] && vNote[v] == Int32(note) {
            release(voice: v)
        }
    }

    private func release(voice v: Int) {
        guard !vReleased[v] else { return }
        vReleased[v] = true
        let base = v * partialCount
        for p in 0..<partialCount {
            pDecay[base + p] *= releaseFactor
        }
    }
}
