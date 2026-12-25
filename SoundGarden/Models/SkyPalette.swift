import Foundation

/// The colour of the sky at a given hour, as plain numbers.
///
/// Kept free of UIKit so the wrap around midnight — the one piece of arithmetic
/// in the visuals that can be subtly wrong without ever looking wrong — can be
/// checked directly.
enum SkyPalette {

    struct Colour: Equatable {
        var red: Double
        var green: Double
        var blue: Double

        init(hex: UInt32) {
            red = Double((hex >> 16) & 0xFF) / 255.0
            green = Double((hex >> 8) & 0xFF) / 255.0
            blue = Double(hex & 0xFF) / 255.0
        }

        init(red: Double, green: Double, blue: Double) {
            self.red = red; self.green = green; self.blue = blue
        }

        func mixed(with other: Colour, amount t: Double) -> Colour {
            Colour(red: red + (other.red - red) * t,
                   green: green + (other.green - green) * t,
                   blue: blue + (other.blue - blue) * t)
        }

        /// Rough perceptual distance, only used for asserting continuity.
        func distance(to other: Colour) -> Double {
            let dr = red - other.red, dg = green - other.green, db = blue - other.blue
            return (dr * dr + dg * dg + db * db).squareRoot()
        }
    }

    /// Cooler through the morning, warmer after sunset, deepest in the small hours.
    private static let anchors: [(hour: Double, top: Colour, bottom: Colour)] = [
        (3,  Colour(hex: 0x090B1C), Colour(hex: 0x1A1518)),
        (8,  Colour(hex: 0x101733), Colour(hex: 0x232030)),
        (14, Colour(hex: 0x0E1228), Colour(hex: 0x262027)),
        (20, Colour(hex: 0x0D1024), Colour(hex: 0x2A2022))
    ]

    /// `hour` is a decimal hour in 0..<24.
    static func sky(atHour hour: Double) -> (top: Colour, bottom: Colour) {
        let h = hour.truncatingRemainder(dividingBy: 24)
        let wrapped = h < 0 ? h + 24 : h

        for i in 0..<anchors.count {
            let a = anchors[i]
            let b = anchors[(i + 1) % anchors.count]
            let span = b.hour > a.hour ? b.hour - a.hour : b.hour + 24 - a.hour
            let into = wrapped >= a.hour ? wrapped - a.hour : wrapped + 24 - a.hour
            if into >= 0, into < span {
                let t = span > 0 ? into / span : 0
                return (a.top.mixed(with: b.top, amount: t),
                        a.bottom.mixed(with: b.bottom, amount: t))
            }
        }
        // Unreachable: the anchors cover the whole circle.
        return (anchors[0].top, anchors[0].bottom)
    }

    static func isNight(hour: Int) -> Bool {
        hour >= 19 || hour < 6
    }
}
