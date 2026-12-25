import Foundation

/// Where the moon actually is tonight.
///
/// Kept free of SpriteKit so the arithmetic can be checked: a moon that is
/// merely decorative would be a waste of the one thing in the sky that is real.
enum MoonPhase {

    /// Mean length of a lunation, in days.
    static let synodicMonth = 29.530588853

    /// A known new moon: 6 January 2000, 18:14 UTC.
    private static let knownNewMoon = Date(timeIntervalSince1970: 947182440)

    /// 0 is new, 0.5 is full, and it wraps at 1.
    static func fraction(at date: Date) -> Double {
        let days = date.timeIntervalSince(knownNewMoon) / 86_400
        let cycles = days / synodicMonth
        let f = cycles - cycles.rounded(.down)
        return f < 0 ? f + 1 : f
    }

    /// How much of the disc is lit, 0 through 1.
    static func illumination(at date: Date) -> Double {
        (1 - cos(2 * .pi * fraction(at: date))) / 2
    }

    /// True while the moon is filling rather than emptying.
    static func isWaxing(at date: Date) -> Bool {
        fraction(at: date) < 0.5
    }

    /// Where the moon sits along its arc, 0 at moonrise through 1 at setting.
    /// Nil outside the hours the app calls night.
    static func arcPosition(hour: Double) -> Double? {
        guard SkyPalette.isNight(hour: Int(hour)) else { return nil }
        // Night runs 19:00 through 06:00 — eleven hours, wrapping past midnight.
        let since = hour >= 19 ? hour - 19 : hour + 5
        return min(max(since / 11.0, 0), 1)
    }
}
