import Foundation

/// How loud one flower should be, given how many others there are.
///
/// Every note used to play at a fixed level, so the sum grew with the garden:
/// past roughly a hundred flowers the limiter stopped being a safety net and
/// became the mix, flattening every transient. Measured peaks were −2.6 dBFS at
/// forty flowers and +1.9 dBFS at a hundred and twenty with the limiter bypassed.
///
/// The trim falls as the *square root* of the count, not linearly. Linear would
/// hold the sum perfectly constant and make a full garden inaudible; loudness
/// roughly follows the square root of the number of sources, so this keeps a
/// dense garden sounding about as loud as a sparse one while the peaks stop
/// climbing.
enum Loudness {

    /// Gardens at or below this size play at full level. Chosen to match the
    /// sixteen-flower garden the timbres were originally tuned against.
    static let referenceFlowerCount = 16

    /// Multiplier applied to the whole voice bus, 0 < trim ≤ 1.
    static func trim(forFlowerCount count: Int) -> Double {
        guard count > referenceFlowerCount else { return 1.0 }
        return (Double(referenceFlowerCount) / Double(count)).squareRoot()
    }

    /// The same figure in decibels, for reading in logs and tests.
    static func trimDecibels(forFlowerCount count: Int) -> Double {
        20.0 * log10(trim(forFlowerCount: count))
    }
}
