import Foundation

/// One garden: a name, a set of flowers, and the two musical settings that are
/// deliberately exposed nowhere in the interface.
struct Garden: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var flowers: [Flower] = []
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var scaleMode: ScaleMode = .majorPentatonic
    var bpm: Double = 64
    var style: GardenStyle = .night

    /// Decoded field by field rather than by the synthesised initialiser.
    ///
    /// A garden saved before a field existed has no key for it, and the
    /// synthesised decoder treats that as a hard failure — which would send
    /// every existing garden down the corrupt-file path and reseed it. Anything
    /// added from here on must be optional on the way in.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        flowers = try c.decodeIfPresent([Flower].self, forKey: .flowers) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? Date()
        scaleMode = try c.decodeIfPresent(ScaleMode.self, forKey: .scaleMode) ?? .majorPentatonic
        bpm = try c.decodeIfPresent(Double.self, forKey: .bpm) ?? 64
        style = try c.decodeIfPresent(GardenStyle.self, forKey: .style) ?? .night
    }

    init(id: UUID = UUID(), name: String, flowers: [Flower] = [],
         createdAt: Date = Date(), modifiedAt: Date = Date(),
         scaleMode: ScaleMode = .majorPentatonic, bpm: Double = 64,
         style: GardenStyle = .night) {
        self.id = id; self.name = name; self.flowers = flowers
        self.createdAt = createdAt; self.modifiedAt = modifiedAt
        self.scaleMode = scaleMode; self.bpm = bpm; self.style = style
    }

    static func untitled() -> Garden {
        Garden(name: NSLocalizedString("garden.untitled", comment: "Name given to a new garden"))
    }

    /// Planted for the player before they arrive, so the app is never blank on a
    /// first launch. Low reeds underneath, a body of camellia and primrose, a
    /// scatter of bellflower and dandelion on top.
    static func example() -> Garden {
        let layout: [(Int, Int, Species)] = [
            (0, 0, .reed),        (4, 1, .reed),        (6, 2, .primrose),  (11, 3, .reed),
            (0, 7, .primrose),    (3, 5, .camellia),    (5, 9, .camellia),  (8, 6, .primrose),
            (10, 8, .camellia),   (13, 5, .reed),
            (1, 12, .bellflower), (4, 14, .bellflower), (6, 10, .dandelion),
            (9, 13, .bellflower), (12, 11, .dandelion), (14, 14, .dandelion)
        ]
        var garden = Garden(name: NSLocalizedString("garden.example", comment: "Name of the garden pre-planted on first launch"))
        garden.flowers = layout.map { column, row, species in
            Flower(column: column, row: row, species: species,
                   velocity: UInt8.random(in: 68...92))
        }
        return garden
    }
}
