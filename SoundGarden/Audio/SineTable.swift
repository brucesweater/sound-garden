import Foundation

/// One shared, interpolated sine table. Cheaper than calling `sin()` a few
/// million times a second, and the render thread never allocates.
enum SineTable {
    static let size = 4096

    /// `size + 1` entries so linear interpolation can read `[i + 1]` without wrapping.
    static let values: UnsafeMutablePointer<Double> = {
        let p = UnsafeMutablePointer<Double>.allocate(capacity: size + 1)
        for i in 0...size {
            p[i] = sin(2.0 * Double.pi * Double(i) / Double(size))
        }
        return p
    }()
}
