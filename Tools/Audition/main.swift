import AVFoundation

// Offline audition harness. Not part of the app target.
// Renders the real graph (synth voices → reverb → limiter) so timbre and gain
// staging can be judged before any graphics exist.
//
//   audition <out.wav> [busVolume] [--no-limiter] [--dense] [--quiet]

let sampleRate = 44_100.0
let bpm: Double = {
    if let i = CommandLine.arguments.firstIndex(of: "--bpm"),
       i + 1 < CommandLine.arguments.count,
       let v = Double(CommandLine.arguments[i + 1]) { return v }
    return 64.0
}()
let beatDuration = 60.0 / bpm

let outURL = URL(fileURLWithPath: CommandLine.arguments[1])
let busVolume = CommandLine.arguments.count > 2 ? Float(CommandLine.arguments[2]) ?? 0.85 : 0.85
let useLimiter = !CommandLine.arguments.contains("--no-limiter")
let dense = CommandLine.arguments.contains("--dense")
let flowerCount: Int = {
    if let i = CommandLine.arguments.firstIndex(of: "--count"),
       i + 1 < CommandLine.arguments.count,
       let v = Int(CommandLine.arguments[i + 1]) { return v }
    return 40
}()
let quiet = CommandLine.arguments.contains("--quiet")
let sweep = CommandLine.arguments.contains("--sweep")



/// A garden someone might actually plant: sparse low foundation, a mid body,
/// a scatter of high sparkle.
let calmGarden: [Flower] = [
    Flower(column: 0,  row: 0,  species: .reed,       velocity: 74),
    Flower(column: 6,  row: 2,  species: .reed,       velocity: 66),
    Flower(column: 11, row: 3,  species: .reed,       velocity: 70),
    Flower(column: 4,  row: 1,  species: .primrose,   velocity: 62),
    Flower(column: 0,  row: 7,  species: .primrose,   velocity: 84),
    Flower(column: 3,  row: 5,  species: .camellia,   velocity: 72),
    Flower(column: 5,  row: 9,  species: .camellia,   velocity: 78),
    Flower(column: 8,  row: 6,  species: .primrose,   velocity: 68),
    Flower(column: 10, row: 8,  species: .camellia,   velocity: 80),
    Flower(column: 13, row: 5,  species: .primrose,   velocity: 64),
    Flower(column: 1,  row: 12, species: .bellflower, velocity: 88),
    Flower(column: 4,  row: 14, species: .bellflower, velocity: 70),
    Flower(column: 6,  row: 10, species: .dandelion,  velocity: 76),
    Flower(column: 9,  row: 13, species: .bellflower, velocity: 82),
    Flower(column: 12, row: 11, species: .dandelion,  velocity: 66),
    Flower(column: 14, row: 14, species: .dandelion,  velocity: 90),
]

/// Forty flowers — the density the acceptance criteria name.
// One flower per cell, so a garden cannot exceed the grid. Without this bound the
// search for a free cell never terminates.
let gridCapacity = Scale.columnCount * Scale.rowCount
var denseGarden: [Flower] = []
do {
    var seed: UInt64 = 20260830
    func rnd(_ n: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int((seed >> 33) % UInt64(n))
    }
    let target = min(flowerCount, gridCapacity)
    var taken = Set<Int>()
    while denseGarden.count < target {
        let c = rnd(Scale.columnCount), r = rnd(Scale.rowCount)
        let key = c * 100 + r
        if taken.contains(key) { continue }
        taken.insert(key)
        let species = Species.allCases[rnd(Species.allCases.count)]
        denseGarden.append(Flower(column: c, row: r, species: species,
                                 velocity: UInt8(60 + rnd(41))))
    }
}

let garden = dense ? denseGarden : calmGarden

let engine = AVAudioEngine()
let bus = AVAudioMixerNode()
let reverb = AVAudioUnitReverb()
var ldesc = AudioComponentDescription()
ldesc.componentType = kAudioUnitType_Effect
ldesc.componentSubType = kAudioUnitSubType_PeakLimiter
ldesc.componentManufacturer = kAudioUnitManufacturer_Apple
let limiter = AVAudioUnitEffect(audioComponentDescription: ldesc)

engine.attach(bus); engine.attach(reverb); engine.attach(limiter)
reverb.loadFactoryPreset(.cathedral)
reverb.wetDryMix = 45
// Exactly what the app does: base level, trimmed by how full the garden is.
let densityTrim = Loudness.trim(forFlowerCount: garden.count)
bus.outputVolume = busVolume * Float(densityTrim)

let stereo = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
engine.connect(bus, to: reverb, format: stereo)
if useLimiter {
    engine.connect(reverb, to: limiter, format: stereo)
    engine.connect(limiter, to: engine.mainMixerNode, format: stereo)
} else {
    engine.connect(reverb, to: engine.mainMixerNode, format: stereo)
}

var instruments: [Species: SynthInstrument] = [:]
for s in Species.allCases {
    let i = SynthInstrument(timbre: s.timbre, sampleRate: sampleRate)
    engine.attach(i.node)
    engine.connect(i.node, to: bus, format: i.connectionFormat)
    instruments[s] = i
}

try engine.enableManualRenderingMode(.offline, format: stereo, maximumFrameCount: 1024)
try engine.start()

var file: AVAudioFile? = try AVAudioFile(forWriting: outURL, settings: [
    AVFormatIDKey: kAudioFormatLinearPCM,
    AVSampleRateKey: sampleRate,
    AVNumberOfChannelsKey: 2,
    AVLinearPCMBitDepthKey: 16,
    AVLinearPCMIsFloatKey: false,
    AVLinearPCMIsBigEndianKey: false
])

let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                              frameCapacity: engine.manualRenderingMaximumFrameCount)!

let totalSeconds: Double = {
    if let i = CommandLine.arguments.firstIndex(of: "--minutes"),
       i + 1 < CommandLine.arguments.count,
       let v = Double(CommandLine.arguments[i + 1]) { return v * 60.0 }
    return sweep ? Double(Species.allCases.count) * 15.0 * 0.42 : 64.0
}()
var beatFired = -1
var peak: Float = 0
var sumSq = 0.0, sampleCount = 0.0
var maxOnsetsInOneBeat = 0
var pending: [(deadline: Double, species: Species, note: UInt8)] = []

var rendered: AVAudioFramePosition = 0
let totalFrames = AVAudioFramePosition(totalSeconds * sampleRate)

while rendered < totalFrames {
    let now = Double(rendered) / sampleRate
    let whole = Int(floor(now / beatDuration))

    if sweep {
        // Each species climbs the full three-octave range, one after another,
        // so the timbres can be judged on their own.
        let step = 0.42
        let index = Int(now / step)
        if index > beatFired {
            beatFired = index
            let speciesIndex = index / Scale.rowCount
            if speciesIndex < Species.allCases.count {
                let s = Species.allCases[speciesIndex]
                let row = index % Scale.rowCount
                let note = Scale.midiNote(row: row)
                instruments[s]?.noteOn(note, velocity: 84)
                pending.append((now + s.noteLength, s, note))
            }
        }
    } else if whole > beatFired {
        beatFired = whole
        var onsets = 0
        for f in garden {
            // The app's own firing rule, not a copy of it.
            if f.sounds(onBeat: whole) {
                let note = Scale.midiNote(row: f.row)
                instruments[f.species]?.noteOn(note, velocity: f.velocity)
                pending.append((now + f.species.noteLength, f.species, note))
                onsets += 1
            }
        }
        maxOnsetsInOneBeat = max(maxOnsetsInOneBeat, onsets)
    }

    pending.removeAll { e in
        if now >= e.deadline { instruments[e.species]?.noteOff(e.note); return true }
        return false
    }

    let frames = AVAudioFrameCount(min(1024, totalFrames - rendered))
    guard (try engine.renderOffline(frames, to: buffer)) == .success else { break }
    try file?.write(from: buffer)

    if let ch = buffer.floatChannelData {
        for c in 0..<Int(buffer.format.channelCount) {
            for i in 0..<Int(buffer.frameLength) {
                let v = abs(ch[c][i])
                if v > peak { peak = v }
                sumSq += Double(v) * Double(v); sampleCount += 1
            }
        }
    }
    rendered += AVAudioFramePosition(frames)
}
engine.stop()
file = nil   // AVAudioFile only writes its final header on dealloc

if !quiet {
    let db = { (x: Double) in 20 * log10(max(x, 1e-9)) }
    if flowerCount > gridCapacity {
        print("  note: asked for \(flowerCount) but the grid holds \(gridCapacity); measuring a full garden")
    }
    print(String(format: "  density trim %.3f (%.1f dB) for %d flowers",
                 densityTrim, Loudness.trimDecibels(forFlowerCount: garden.count), garden.count))
    print(String(format: "%@ | bus %.2f | limiter %@", dense ? "\(flowerCount) flowers" : "16 flowers",
                 busVolume, useLimiter ? "on " : "off"))
    var totalStolen = 0, worstVoices = 0, cap = 0
    for (_, inst) in instruments {
        totalStolen += inst.diagnostics.stolen
        worstVoices = max(worstVoices, inst.diagnostics.peakVoices)
        cap = inst.diagnostics.cap
    }
    print(String(format: "  voices: %d stolen, %d concurrent at peak (cap %d per species)",
                 totalStolen, worstVoices, cap))
    print(String(format: "  peak %7.2f dBFS   rms %7.2f dBFS   busiest beat: %d onsets   clipped: %@",
                 db(Double(peak)),
                 db(sqrt(sumSq / max(sampleCount, 1))),
                 maxOnsetsInOneBeat,
                 peak >= 1.0 ? "YES" : "no"))
}
