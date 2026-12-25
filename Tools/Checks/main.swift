import AVFoundation
import CoreGraphics

// Drives MusicalClock against a real running engine and checks that every beat
// is reported exactly once, in order, with bounded arrival jitter.

let seconds = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1])! : 60.0

// ---- Period logic: which flowers sound on which beat ----
// Runs before the timing test because a perfect clock firing the wrong flowers
// is worse than a sloppy one firing the right ones.
var logicFailures: [String] = []

var checksRun = 0

func expect(_ condition: Bool, _ what: String) {
    checksRun += 1
    if !condition { logicFailures.append(what) }
}

// Register assignment follows the spec's row bands.
expect(Scale.register(forRow: 0)  .periodInBeats == 16, "row 0 is low (16 beats)")
expect(Scale.register(forRow: 4)  .periodInBeats == 16, "row 4 is low (16 beats)")
expect(Scale.register(forRow: 5)  .periodInBeats == 8,  "row 5 is mid (8 beats)")
expect(Scale.register(forRow: 9)  .periodInBeats == 8,  "row 9 is mid (8 beats)")
expect(Scale.register(forRow: 10) .periodInBeats == 4,  "row 10 is high (4 beats)")
expect(Scale.register(forRow: 14) .periodInBeats == 4,  "row 14 is high (4 beats)")

// A low flower sounds once per sixteen beats, on its own column.
let low = Flower(column: 6, row: 2, species: .reed, velocity: 80)
expect(low.sounds(onBeat: 6),  "low flower sounds on its column")
expect(!low.sounds(onBeat: 7), "low flower stays silent off its column")
expect(low.sounds(onBeat: 22), "low flower repeats after 16 beats")
expect((0..<16).filter(low.sounds(onBeat:)).count == 1, "low flower sounds once per 16 beats")

// A high flower in a column past its period folds into it rather than going silent.
let high = Flower(column: 12, row: 13, species: .bellflower, velocity: 80)
expect(high.sounds(onBeat: 12), "high flower sounds on its column")
expect(high.sounds(onBeat: 0),  "column 12 folds onto beat 0 at period 4")
expect((0..<16).filter(high.sounds(onBeat:)).count == 4, "high flower sounds four times per 16 beats")

let mid = Flower(column: 13, row: 7, species: .camellia, velocity: 80)
expect((0..<16).filter(mid.sounds(onBeat:)).count == 2, "mid flower sounds twice per 16 beats")

// Beat counts never go negative, but the modulo must not blow up if one did.
expect(low.sounds(onBeat: -10), "negative beats fold correctly")

// ---- Grid mapping ----
// The gesture path is the one thing a headless harness cannot press, so the
// arithmetic behind it is checked directly instead.
let screen = CGSize(width: 393, height: 852)   // iPhone 17 Pro, points

for axis in [GardenGrid.YAxis.downward, .upward] {
    let g = GardenGrid(size: screen, yAxis: axis)
    let name = axis == .downward ? "SwiftUI" : "SpriteKit"

    // Every cell centre must map back to the cell it came from.
    var roundTripped = true
    for c in 0..<Scale.columnCount {
        for r in 0..<Scale.rowCount {
            let back = g.cell(at: g.point(column: c, row: r))
            if back.column != c || back.row != r { roundTripped = false }
        }
    }
    expect(roundTripped, "\(name): every cell centre round-trips")

    // Row 0 is the lowest pitch and belongs at the bottom of the screen.
    let bottom = g.point(column: 0, row: 0)
    let top = g.point(column: 0, row: Scale.rowCount - 1)
    let bottomIsLower = axis == .downward ? bottom.y > top.y : bottom.y < top.y
    expect(bottomIsLower, "\(name): row 0 sits at the bottom of the screen")

    // Touches outside the garden clamp rather than crashing or wrapping.
    let over = g.cell(at: CGPoint(x: screen.width + 200, y: -200))
    let under = g.cell(at: CGPoint(x: -50, y: screen.height + 50))
    expect(over.column == Scale.columnCount - 1, "\(name): x past the right edge clamps")
    expect(under.column == 0, "\(name): x past the left edge clamps")
    expect((0..<Scale.rowCount).contains(over.row) && (0..<Scale.rowCount).contains(under.row),
           "\(name): y outside the screen stays in range")

    // Corners land in the corner cells.
    let topLeft = g.cell(at: CGPoint(x: 1, y: axis == .downward ? 1 : screen.height - 1))
    expect(topLeft.column == 0 && topLeft.row == Scale.rowCount - 1,
           "\(name): the top-left corner is the highest note of column 0")
}

// ---- Flower geometry ----
// An empty CGPath draws nothing and raises no error, so a species could vanish
// from the canvas and the strip at once with a perfectly green build.
for species in Species.allCases {
    let parts = FlowerGeometry.head(for: species)
    let name = species.rawValue

    expect(!parts.isEmpty, "\(name): has drawable parts")
    expect(parts.allSatisfy { !$0.path.isEmpty }, "\(name): no part is an empty path")
    expect(parts.allSatisfy { $0.fill > 0 || $0.stroke > 0 },
           "\(name): every part is either filled or stroked")

    let bounds = FlowerGeometry.bounds(for: species)
    expect(!bounds.isNull && bounds.width > 4 && bounds.height > 4,
           "\(name): head has a real bounding box")
    expect(bounds.width < 120 && bounds.height < 120,
           "\(name): head is not absurdly large")

    // The bloom ring opens from the head's centre, so it has to be on the flower.
    let centre = FlowerGeometry.headCentre(for: species)
    expect(bounds.insetBy(dx: -6, dy: -6).contains(centre),
           "\(name): head centre sits on the flower, not off in space")
}

// ---- Scale modes ----
// Only major pentatonic is reachable in the app today, but all three are
// persisted, so a garden written with another mode must still play in tune.
for mode in ScaleMode.allCases {
    let name = mode.rawValue
    let notes = (0..<Scale.rowCount).map { Scale.midiNote(row: $0, mode: mode) }

    expect(notes == notes.sorted(), "\(name): pitch rises with the row")
    expect(Set(notes).count == Scale.rowCount, "\(name): no two rows share a pitch")
    expect(notes.first == UInt8(Scale.rootMIDI), "\(name): row 0 is the root")
    expect(Int(notes.last!) - Scale.rootMIDI == 24 + mode.degrees[4],
           "\(name): the range spans three octaves")

    // Every note must belong to the mode. This is the property the whole design
    // rests on: if it ever fails, arrangements can sound wrong.
    let allowed = Set(mode.degrees.map { ($0 + Scale.rootMIDI) % 12 })
    expect(notes.allSatisfy { allowed.contains(Int($0) % 12) },
           "\(name): every pitch belongs to the scale")
    expect(mode.degrees.count == 5, "\(name): five degrees, never more")
}

// ---- Stem ribbon ----
// The stem became a filled ribbon rather than ten stroked segments. If the
// outline were malformed it would still draw, just wrongly.
do {
    for (height, lean) in [(700.0, 0.0), (400.0, 60.0), (120.0, -45.0), (24.0, 3.0)] {
        let path = StemPath.ribbon(height: CGFloat(height), lean: CGFloat(lean))
        let box = path.boundingBoxOfPath
        let label = "stem h\(Int(height)) lean\(Int(lean))"

        expect(!path.isEmpty, "\(label): ribbon is drawable")
        expect(abs(box.height - CGFloat(height)) < StemPath.width + 1,
               "\(label): ribbon spans the stem's height")
        expect(box.width >= StemPath.width - 0.01,
               "\(label): ribbon is at least as wide as the stem")
        expect(box.width < abs(CGFloat(lean)) + StemPath.width * 3 + 1,
               "\(label): ribbon does not billow out sideways")

        // The ribbon must actually wrap the curve it was built from.
        for t in [0.1, 0.35, 0.6, 0.9] {
            let on = StemPath.point(at: CGFloat(t), height: CGFloat(height), lean: CGFloat(lean))
            expect(path.contains(on), "\(label): the curve at t=\(t) lies inside the ribbon")
        }
    }

    // Ends should sit on the ground and at the flower.
    let ends = StemPath.ribbon(height: 500, lean: 20).boundingBoxOfPath
    expect(ends.minY < StemPath.width, "stem: starts at the ground")
    expect(ends.maxY > 500 - StemPath.width, "stem: reaches the flower")
}

// ---- Loudness ----
// The trim is what stops a full garden from pinning the limiter. If it ever
// regressed, the symptom would be a slow loss of dynamics rather than an error.
do {
    expect(Loudness.trim(forFlowerCount: 1) == 1.0, "loudness: a single flower plays at full level")
    expect(Loudness.trim(forFlowerCount: Loudness.referenceFlowerCount) == 1.0,
           "loudness: the reference garden is untrimmed")
    expect(Loudness.trim(forFlowerCount: 0) == 1.0, "loudness: an empty garden does not divide by zero")

    // Square root, not linear: four times the flowers is half the level.
    let quarter = Loudness.trim(forFlowerCount: Loudness.referenceFlowerCount * 4)
    expect(abs(quarter - 0.5) < 1e-9, "loudness: four times the flowers halves the level")

    var previous = 1.0
    for n in stride(from: 16, through: 240, by: 8) {
        let t = Loudness.trim(forFlowerCount: n)
        expect(t > 0, "loudness: trim stays positive at \(n)")
        expect(t <= previous + 1e-9, "loudness: trim never rises as flowers are added (\(n))")
        previous = t
    }

    // A completely full grid is the worst case the app can ever reach.
    let full = Scale.columnCount * Scale.rowCount
    expect(abs(Loudness.trimDecibels(forFlowerCount: full) + 11.76) < 0.1,
           "loudness: a full garden is trimmed by about 11.8 dB")
}

// ---- Moon ----
// The moon is the one thing on screen that is not invented, so it is worth
// checking against the sky rather than against itself.
do {
    func date(_ iso: String) -> Date {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        return f.date(from: iso)!
    }

    // Real new moons and full moons, from the almanac.
    let newMoons = ["2024-01-11T11:57:00Z", "2024-06-06T12:38:00Z", "2025-03-29T10:58:00Z"]
    for iso in newMoons {
        let f = MoonPhase.fraction(at: date(iso))
        let distance = min(f, 1 - f)   // nearness to new, either side of the wrap
        expect(distance < 0.035, "moon: \(iso) reads as new (fraction \(String(format: "%.3f", f)))")
        expect(MoonPhase.illumination(at: date(iso)) < 0.03,
               "moon: \(iso) is dark")
    }

    let fullMoons = ["2024-01-25T17:54:00Z", "2024-06-22T01:08:00Z", "2025-03-14T06:55:00Z"]
    for iso in fullMoons {
        let f = MoonPhase.fraction(at: date(iso))
        expect(abs(f - 0.5) < 0.035, "moon: \(iso) reads as full (fraction \(String(format: "%.3f", f)))")
        expect(MoonPhase.illumination(at: date(iso)) > 0.97, "moon: \(iso) is lit")
    }

    // Waxing between new and full, waning after.
    let newMoon = date("2024-01-11T11:57:00Z")
    expect(MoonPhase.isWaxing(at: newMoon.addingTimeInterval(5 * 86400)), "moon: waxes after new")
    expect(!MoonPhase.isWaxing(at: newMoon.addingTimeInterval(20 * 86400)), "moon: wanes after full")

    // One synodic month returns to the same phase.
    let later = newMoon.addingTimeInterval(MoonPhase.synodicMonth * 86400)
    expect(abs(MoonPhase.fraction(at: newMoon) - MoonPhase.fraction(at: later)) < 1e-6,
           "moon: a full lunation returns to the same phase")

    // The arc only exists at night, and crosses the sky once.
    expect(MoonPhase.arcPosition(hour: 12) == nil, "moon: no arc at midday")
    expect(MoonPhase.arcPosition(hour: 19) != nil, "moon: rises in the evening")
    var previous = -1.0
    var climbs = true
    for h in stride(from: 19.0, through: 29.5, by: 0.5) {
        let hour = h >= 24 ? h - 24 : h
        guard let t = MoonPhase.arcPosition(hour: hour) else { continue }
        if t < previous - 1e-9 { climbs = false }
        previous = t
        expect(t >= 0 && t <= 1, "moon: arc stays on the sky at hour \(hour)")
    }
    expect(climbs, "moon: crosses the sky in one direction, wrapping past midnight")
}

// ---- Sky, around the clock ----
// The interpolation wraps past midnight, which is easy to get subtly wrong in a
// way that only shows up as a seam once a day.
do {
    let midnight = SkyPalette.sky(atHour: 0)
    let justBefore = SkyPalette.sky(atHour: 23.98)
    let justAfter = SkyPalette.sky(atHour: 0.02)
    expect(justBefore.top.distance(to: midnight.top) < 0.01
           && justAfter.top.distance(to: midnight.top) < 0.01,
           "sky: no seam at midnight")

    expect(SkyPalette.sky(atHour: 8).top != SkyPalette.sky(atHour: 20).top,
           "sky: morning and evening differ")
    expect(SkyPalette.sky(atHour: 3).top.red < SkyPalette.sky(atHour: 20).bottom.red,
           "sky: the small hours are deeper than after sunset")

    // Walking the whole day must never jump.
    var worstStep = 0.0
    var previous = SkyPalette.sky(atHour: 0)
    for step in 1...(24 * 12) {
        let next = SkyPalette.sky(atHour: Double(step) / 12.0)
        worstStep = max(worstStep, previous.top.distance(to: next.top))
        previous = next
    }
    expect(worstStep < 0.02, "sky: changes continuously all day (worst step \(worstStep))")

    expect(SkyPalette.isNight(hour: 22) && SkyPalette.isNight(hour: 2)
           && !SkyPalette.isNight(hour: 12) && !SkyPalette.isNight(hour: 18),
           "night falls at the right hours")
}

// The dandelion is mostly spokes; if its stroke-only parts were ever dropped it
// would render as a bare dot in the garden and an empty circle in the strip.
expect(FlowerGeometry.head(for: .dandelion).contains { $0.stroke > 0 && $0.fill == 0 },
       "dandelion keeps its stroke-only spokes")

if logicFailures.isEmpty {
    print("logic checks: \(checksRun) passed (period, grid, geometry, scale, sky, loudness, stem, moon)")
} else {
    print("logic checks FAILED:")
    logicFailures.forEach { print("  - \($0)") }
    exit(1)
}

let engine = AVAudioEngine()
let silence = AVAudioSourceNode { isSilence, _, _, _ in
    isSilence.pointee = true
    return noErr
}
engine.attach(silence)
engine.connect(silence, to: engine.mainMixerNode,
               format: AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
engine.mainMixerNode.outputVolume = 0
try engine.start()

let clock = MusicalClock(engine: engine)

var seen: [Int] = []
/// How late, in seconds of audio time, we noticed each beat crossing.
/// This is the number Phase 3's bloom sync depends on.
var lateness: [(beat: Int, late: Double)] = []
/// How often this harness asks the clock. The app uses a display link, which
/// polls two to eight times more often, so these figures are a pessimistic bound
/// on what ships.
let pollInterval = 0.016
let wallStart = CFAbsoluteTimeGetCurrent()

// Poll at roughly display-link rate, the same as the app does.
while CFAbsoluteTimeGetCurrent() - wallStart < seconds {
    let crossed = clock.beatsCrossed()
    if !crossed.isEmpty {
        let now = clock.currentBeat()
        for beat in crossed {
            seen.append(beat)
            lateness.append((beat, (now - Double(beat)) * clock.beatDuration))
        }
    }
    usleep(UInt32(pollInterval * 1_000_000))
}
engine.stop()

guard let first = seen.first, let last = seen.last else {
    print("FAIL: no beats reported"); exit(1)
}

var duplicates = 0, gaps = 0
var previous = first - 1
for b in seen {
    if b == previous { duplicates += 1 }
    else if b > previous + 1 { gaps += b - previous - 1 }
    previous = max(previous, b)
}

// The first report is the clock's anchor, not a measured crossing.
let measured = lateness.dropFirst()
let lates = measured.map(\.late)
let mean = lates.reduce(0, +) / Double(max(lates.count, 1))
let sorted = lates.sorted()
func percentile(_ p: Double) -> Double {
    guard !sorted.isEmpty else { return 0 }
    return sorted[min(Int(p * Double(sorted.count)), sorted.count - 1)]
}
let median = percentile(0.50)
// p95, not p99: at a few hundred samples p99 collapses onto the maximum and
// stops describing typical behaviour at all.
let p95 = percentile(0.95)
let worst = sorted.last ?? 0

// Accumulation check: if lateness in the second half matches the first half,
// nothing is drifting — the beat is pinned to rendered samples, not to a counter.
// Compared on medians, not means: a handful of scheduler hiccups move a mean by
// milliseconds and say nothing about whether the clock is drifting.
func medianOf(_ xs: ArraySlice<Double>) -> Double {
    let s = xs.sorted()
    guard !s.isEmpty else { return 0 }
    return s[s.count / 2]
}
let half = lates.count / 2
let medianA = medianOf(lates.prefix(half))
let medianB = medianOf(lates.suffix(from: half))

// A beat can only be noticed once the buffer containing it has rendered and the
// next poll comes round, so lateness is budgeted rather than compared to zero.
// The typical case must sit inside that budget; a single scheduler hiccup may
// exceed it, an accumulating trend may not.
let bufferAllowance = 0.012
let budget = pollInterval + bufferAllowance

print(String(format: "ran %.0fs   beats %d…%d (%d reported, %d expected)",
             seconds, first, last, seen.count, last - first + 1))
print(String(format: "duplicates %d   skipped %d", duplicates, gaps))
print(String(format: "notification lateness  median %.1f  mean %.1f  p95 %.1f  worst %.1f ms",
             median * 1000, mean * 1000, p95 * 1000, worst * 1000))
print(String(format: "budget %.1f ms (poll %.0f + buffer %.0f)",
             budget * 1000, pollInterval * 1000, bufferAllowance * 1000))
print(String(format: "median lateness, first half %.1f ms  vs  second half %.1f ms   (accumulation %+.2f ms)",
             medianA * 1000, medianB * 1000, (medianB - medianA) * 1000))
// The poll interval does not divide the beat evenly, so which part of the buffer
// a beat lands in precesses slowly. Lateness therefore wanders by a few ms over
// a short run and only settles once the precession has gone round several times.
// Below that, the accumulation figure is noise and is not gated on.
let accumulationMinimumBeats = 300
if seen.count < accumulationMinimumBeats {
    print("note: \(seen.count) beats — too few to judge accumulation "
          + "(needs \(accumulationMinimumBeats), about \(Int(Double(accumulationMinimumBeats) * clock.beatDuration / 60)) minutes)")
}

var failures: [String] = []
if duplicates != 0 { failures.append("\(duplicates) duplicate beats") }
if gaps != 0 { failures.append("\(gaps) skipped beats") }
if p95 >= budget { failures.append(String(format: "p95 lateness %.1f ms exceeds the %.1f ms budget", p95 * 1000, budget * 1000)) }
if worst >= budget * 2 { failures.append(String(format: "worst lateness %.1f ms is more than twice the budget", worst * 1000)) }
if seen.count >= accumulationMinimumBeats, abs(medianB - medianA) >= 0.002 { failures.append(String(format: "median lateness accumulated %+.2f ms between halves", (medianB - medianA) * 1000)) }

let ok = failures.isEmpty
if !ok { failures.forEach { print("  ✗ \($0)") } }
print(ok ? "PASS" : "FAIL")
exit(ok ? 0 : 1)
