import SwiftUI
import UIKit

enum AppTheme {

    // Night, top to bottom. Nothing in this app is a pure colour.
    static let skyTop = Color(hex: 0x0D1024)
    static let skyBottom = Color(hex: 0x241E22)

    /// The night the garden sits in, tinted by the real hour. The arithmetic
    /// lives in `SkyPalette`, which knows nothing about UIKit and can be tested.
    static func sky(at date: Date = Date(),
                    calendar: Calendar = .current) -> (top: UIColor, bottom: UIColor) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = Double(parts.hour ?? 22) + Double(parts.minute ?? 0) / 60.0
        let sky = SkyPalette.sky(atHour: hour)
        return (UIColor(sky.top), UIColor(sky.bottom))
    }

    /// True when the fireflies are allowed out.
    static func isNight(at date: Date = Date(), calendar: Calendar = .current) -> Bool {
        SkyPalette.isNight(hour: calendar.component(.hour, from: date))
    }

    static let breathUI = UIColor(red: 0x3A/255.0, green: 0x2C/255.0, blue: 0x44/255.0, alpha: 1)
    static let skyTopUI = UIColor(red: 0x0D/255.0, green: 0x10/255.0, blue: 0x24/255.0, alpha: 1)
    static let skyBottomUI = UIColor(red: 0x24/255.0, green: 0x1E/255.0, blue: 0x22/255.0, alpha: 1)

    static var nightSky: LinearGradient {
        LinearGradient(colors: [skyTop, skyBottom], startPoint: .top, endPoint: .bottom)
    }

    /// The species owns the hue; the row decides how deep or how pale it is.
    ///
    /// The spec describes hue as a pure function of row (violet at the bottom,
    /// gold at the top) and separately gives each species its own palette. Taken
    /// literally together those fight: rotating a gold high row toward a blue
    /// bellflower passes through green, and the flower comes out the wrong colour
    /// entirely. Species wins the hue, row keeps its job of low-is-deep,
    /// high-is-pale, and both readings survive.
    static func components(row: Int, species: Species) -> (h: Double, s: Double, b: Double) {
        let t = Double(min(max(row, 0), Scale.rowCount - 1)) / Double(Scale.rowCount - 1)
        let hue = (species.hueDegrees + (t - 0.5) * 24.0)
            .truncatingRemainder(dividingBy: 360.0) / 360.0
        // Saturation stays under 45% everywhere; nothing here is a pure colour.
        let saturation = (0.42 - 0.20 * t) * species.saturationScale
        let brightness = 0.55 + 0.40 * t
        return (hue < 0 ? hue + 1 : hue, saturation, brightness)
    }

    static func hue(forRow row: Int, species: Species) -> Color {
        let c = components(row: row, species: species)
        return Color(hue: c.h, saturation: c.s, brightness: c.b)
    }

    /// SpriteKit side of the same palette.
    /// `drift` in -1...1 nudges one flower off its species' exact colour, so a
    /// row of the same species does not read as one swatch repeated.
    static func flowerColor(row: Int, species: Species, drift: CGFloat = 0) -> UIColor {
        let c = components(row: row, species: species)
        let hue = (c.h + Double(drift) * 0.012).truncatingRemainder(dividingBy: 1.0)
        return UIColor(hue: hue < 0 ? hue + 1 : hue,
                       saturation: max(0, min(1, c.s + Double(drift) * 0.05)),
                       brightness: max(0, min(1, c.b + Double(drift) * 0.05)),
                       alpha: 1.0)
    }

    // The list sits on near-black, a shade off the canvas so opening a garden
    // reads as going somewhere rather than as the same screen gaining flowers.
    static let listGround = Color(hex: 0x0A0912)
    static let listInk = Color(hex: 0xE6E3F0)
    static let playGlow = Color(hex: 0xAE9FE0)
    static let toastBackground = Color(hex: 0x1B1930).opacity(0.94)

    enum Chrome {
        static let idleFadeDelay: TimeInterval = 4.0
        static let dim = Color.white.opacity(0.55)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

extension UIColor {
    convenience init(_ colour: SkyPalette.Colour) {
        self.init(red: colour.red, green: colour.green, blue: colour.blue, alpha: 1)
    }
}
