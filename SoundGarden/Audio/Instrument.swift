import AVFoundation

/// One voice of the garden. Either a real sampler or the built-in synthesis
/// stand-in — the rest of the app cannot tell the difference.
protocol Instrument: AnyObject {
    var node: AVAudioNode { get }
    /// The format the engine should use when connecting `node`. `nil` means "match the bus".
    var connectionFormat: AVAudioFormat? { get }
    func noteOn(_ note: UInt8, velocity: UInt8)
    func noteOff(_ note: UInt8)
    func allNotesOff()
}

enum InstrumentFactory {
    /// Drop `bellflower.sf2` (or `.wav` / `.aupreset`) into Resources/Audio and this
    /// species switches from synthesis to the real sampler. That is the whole swap.
    static func make(for species: Species, sampleRate: Double) -> Instrument {
        if let url = sampleURL(for: species) {
            return SamplerInstrument(url: url)
        }
        return SynthInstrument(timbre: species.timbre, sampleRate: sampleRate)
    }

    private static let sampleExtensions = ["sf2", "dls", "aupreset", "wav", "caf", "aif", "aiff"]

    private static func sampleURL(for species: Species) -> URL? {
        for ext in sampleExtensions {
            if let url = Bundle.main.url(forResource: species.rawValue, withExtension: ext) {
                return url
            }
        }
        return nil
    }
}

/// Real-sample path. Unused until sample files ship, but kept compiling so the
/// swap can never rot.
final class SamplerInstrument: Instrument {
    private let sampler = AVAudioUnitSampler()

    var node: AVAudioNode { sampler }
    var connectionFormat: AVAudioFormat? { nil }

    init(url: URL) {
        do {
            switch url.pathExtension.lowercased() {
            case "sf2", "dls":
                try sampler.loadSoundBankInstrument(at: url, program: 0,
                                                    bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                    bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            case "aupreset":
                try sampler.loadInstrument(at: url)
            default:
                try sampler.loadAudioFiles(at: [url])
            }
        } catch {
            assertionFailure("Could not load instrument at \(url.lastPathComponent): \(error)")
        }
    }

    func noteOn(_ note: UInt8, velocity: UInt8) { sampler.startNote(note, withVelocity: velocity, onChannel: 0) }
    func noteOff(_ note: UInt8) { sampler.stopNote(note, onChannel: 0) }
    func allNotesOff() { sampler.sendController(123, withValue: 0, onChannel: 0) }
}
