import CoreGraphics

/// A stem, as a closed ribbon rather than a stroked line.
///
/// It used to be ten separate stroked segments, each at its own alpha, purely so
/// the line could fade toward the ground — ten nodes per flower, and the largest
/// single cost in a full garden. As a filled ribbon it is one node, and the fade
/// comes from a texture shared by every stem in the app.
enum StemPath {

    static let width: CGFloat = 1.5

    /// Cubic Bézier from the ground up to the flower.
    static func point(at t: CGFloat, height: CGFloat, lean: CGFloat) -> CGPoint {
        let p0 = CGPoint.zero
        let p1 = CGPoint(x: lean, y: height * 0.35)
        let p2 = CGPoint(x: lean * 0.4, y: height * 0.75)
        let p3 = CGPoint(x: 0, y: height)
        let u = 1 - t
        return CGPoint(
            x: u*u*u * p0.x + 3*u*u*t * p1.x + 3*u*t*t * p2.x + t*t*t * p3.x,
            y: u*u*u * p0.y + 3*u*u*t * p1.y + 3*u*t*t * p2.y + t*t*t * p3.y)
    }

    /// Walks up one side of the curve and back down the other.
    static func ribbon(height: CGFloat, lean: CGFloat, steps: Int = 24) -> CGPath {
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        let half = width / 2

        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let here = point(at: t, height: height, lean: lean)
            // Tangent by difference, which is stable enough at this scale and
            // avoids a derivative that would be zero at the ends.
            let ahead = point(at: min(t + 0.02, 1), height: height, lean: lean)
            let behind = point(at: max(t - 0.02, 0), height: height, lean: lean)
            var dx = ahead.x - behind.x
            var dy = ahead.y - behind.y
            let length = max((dx * dx + dy * dy).squareRoot(), 0.0001)
            dx /= length; dy /= length
            let normal = CGPoint(x: -dy * half, y: dx * half)
            left.append(CGPoint(x: here.x + normal.x, y: here.y + normal.y))
            right.append(CGPoint(x: here.x - normal.x, y: here.y - normal.y))
        }

        let path = CGMutablePath()
        path.move(to: left[0])
        for p in left.dropFirst() { path.addLine(to: p) }
        for p in right.reversed() { path.addLine(to: p) }
        path.closeSubpath()
        return path
    }
}
