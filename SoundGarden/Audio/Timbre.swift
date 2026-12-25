import Foundation

/// A struck/plucked voice described by its partials and how fast each one fades.
///
/// Every timbre in this app decays. Sustained tones (pads, strings, organs) turn
/// to mud the moment twenty flowers overlap; decaying tones stay legible at any
/// density. Do not add a drone here.
struct Timbre {
    struct Partial {
        let ratio: Double       // multiple of the fundamental — non-integer ratios ring like metal
        let amplitude: Double
    }

    let partials: [Partial]
    let attack: Double          // seconds to full level
    let bodyDecay: Double       // amplitude time constant of the fundamental, seconds
    let partialDamping: Double  // how much faster the upper partials fade — the source of natural darkening
    let releaseDecay: Double    // time constant once the note is released
    let gain: Double            // per-species trim

    /// Amplitude time constant for one partial.
    func decayTime(forRatio ratio: Double) -> Double {
        bodyDecay / (1.0 + max(0, ratio - 1.0) * partialDamping)
    }
}
