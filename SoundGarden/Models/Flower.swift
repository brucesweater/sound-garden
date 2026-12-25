import Foundation

/// One flower is one note. Its position in the loop is `column`, its pitch is
/// `row`, and how often it sings follows from the row's register.
struct Flower: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var column: Int          // 0..<16, position in the loop
    var row: Int             // 0..<15, pitch
    var species: Species
    var velocity: UInt8      // 60...100
    var plantedAt: Date = Date()

    var register: Register { Scale.register(forRow: row) }

    /// Whether this flower sounds on a given beat of the global grid.
    ///
    /// The spec writes this as `beat % period == column`, which only holds while
    /// `column < period`. A high-register flower in column 12 has period 4, so
    /// the column has to be folded into the period as well.
    func sounds(onBeat beat: Int) -> Bool {
        let period = register.periodInBeats
        return beat %% period == column %% period
    }
}

infix operator %%: MultiplicationPrecedence

/// Modulo that stays non-negative, so a beat count can never go negative on us.
func %% (lhs: Int, rhs: Int) -> Int {
    let r = lhs % rhs
    return r < 0 ? r + rhs : r
}
