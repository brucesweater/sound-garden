import UIKit

/// Draws a garden's layout as a small still image, cached to disk beside the
/// JSON and keyed by garden id.
///
/// Uses the same `FlowerGeometry` and the same `GardenGrid` as the canvas, so a
/// thumbnail is genuinely a picture of that garden rather than a decoration that
/// happens to sit next to its name.
struct ThumbnailRenderer {

    static let size = CGSize(width: 132, height: 88)

    private let directory: URL
    private let scale: CGFloat = 2

    init(directory: URL) {
        self.directory = directory
    }

    private func url(for id: UUID) -> URL {
        directory.appendingPathComponent("thumb-\(id.uuidString).png")
    }

    func image(for garden: Garden) -> UIImage? {
        if let data = try? Data(contentsOf: url(for: garden.id)),
           let image = UIImage(data: data) {
            return image
        }
        // Missing or evicted: draw it now rather than showing an empty slot.
        return render(garden)
    }

    @discardableResult
    func render(_ garden: Garden) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let image = UIGraphicsImageRenderer(size: Self.size, format: format).image { context in
            draw(garden, in: context.cgContext)
        }
        if let data = image.pngData() {
            try? data.write(to: url(for: garden.id), options: .atomic)
        }
        return image
    }

    func discard(for id: UUID) {
        try? FileManager.default.removeItem(at: url(for: id))
    }

    // MARK: Drawing

    private func draw(_ garden: Garden, in cg: CGContext) {
        let bounds = CGRect(origin: .zero, size: Self.size)

        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [garden.style.sky().top.cgColor,
                                              garden.style.sky().bottom.cgColor] as CFArray,
                                     locations: [0, 1]) {
            cg.drawLinearGradient(gradient,
                                  start: .zero,
                                  end: CGPoint(x: 0, y: bounds.height),
                                  options: [])
        }

        // The renderer's y runs downward; flip so the garden's own upward axis
        // and all the shared geometry apply unchanged.
        cg.translateBy(x: 0, y: bounds.height)
        cg.scaleBy(x: 1, y: -1)

        let grid = GardenGrid(size: Self.size,
                              yAxis: .upward,
                              insets: .init(top: 8, bottom: 7, leading: 5, trailing: 5))

        for flower in garden.flowers {
            let point = grid.point(column: flower.column, row: flower.row)
            let tint = garden.style.flowerColor(row: flower.row, species: flower.species)

            // Stem: a hairline, fading toward the ground exactly as on the canvas.
            cg.saveGState()
            cg.setStrokeColor(tint.withAlphaComponent(min(0.22 * garden.style.stemAlphaScale, 0.7)).cgColor)
            cg.setLineWidth(0.5)
            cg.move(to: CGPoint(x: point.x, y: 0))
            cg.addLine(to: point)
            cg.strokePath()
            cg.restoreGState()

            // Head: the real petals, shrunk. At this size the whole point is the
            // shape of the layout, so the flowers are drawn small and soft.
            cg.saveGState()
            cg.translateBy(x: point.x, y: point.y)
            cg.scaleBy(x: 0.22, y: 0.22)
            for part in FlowerGeometry.head(for: flower.species) {
                if part.fill > 0 {
                    cg.addPath(part.path)
                    cg.setFillColor(tint.withAlphaComponent(part.fill).cgColor)
                    cg.fillPath()
                }
                if part.stroke > 0 {
                    cg.addPath(part.path)
                    cg.setStrokeColor(tint.withAlphaComponent(part.stroke).cgColor)
                    cg.setLineWidth(part.lineWidth / 0.22)
                    cg.strokePath()
                }
            }
            cg.restoreGState()
        }
    }
}
