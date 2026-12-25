import Foundation

/// Every pitch the app can produce belongs to a five-note scale.
/// This is the reason no arrangement of flowers can sound bad.
/// Never introduce chromatic notes anywhere.
enum ScaleMode: String, Codable, CaseIterable {
    case majorPentatonic    // C D E G A — bright, default
    case minorPentatonic    // A C D E G — warmer, wistful
    case hirajoshi          // D E F A A# — Japanese, melancholy

    /// Semitone offsets of the five degrees, measured from the mode's root.
    var degrees: [Int] {
        switch self {
        case .majorPentatonic: return [0, 2, 4, 7, 9]
        case .minorPentatonic: return [0, 3, 5, 7, 10]
        case .hirajoshi:       return [0, 2, 3, 7, 8]
        }
    }
}

/// Which third of the garden a row sits in. Determines how often a flower sings.
enum Register {
    case low, mid, high

    /// Loop length in beats. Sharing one beat grid but not one period is what
    /// makes the garden drift in and out of phase instead of repeating.
    var periodInBeats: Int {
        switch self {
        case .low:  return 16
        case .mid:  return 8
        case .high: return 4
        }
    }
}

enum Scale {
    static let rowsPerOctave = 5
    static let rowCount = 15          // three octaves of five notes
    static let columnCount = 16       // beats in the loop
    static let rootMIDI = 48          // C3

    /// Row 0 is the bottom of the garden and the bottom of the range.
    static func midiNote(row: Int, mode: ScaleMode = .majorPentatonic) -> UInt8 {
        let r = min(max(row, 0), rowCount - 1)
        let octave = r / rowsPerOctave
        let degree = r % rowsPerOctave
        return UInt8(rootMIDI + octave * 12 + mode.degrees[degree])
    }

    static func register(forRow row: Int) -> Register {
        switch row {
        case ..<5:  return .low
        case ..<10: return .mid
        default:    return .high
        }
    }

    static func frequency(midi: UInt8) -> Double {
        440.0 * pow(2.0, (Double(midi) - 69.0) / 12.0)
    }
}
