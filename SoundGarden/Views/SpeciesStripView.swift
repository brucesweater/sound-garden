import SwiftUI

/// Five flower silhouettes down the right edge. The selected one glows.
/// No labels, no text, no numerals — the shape is the whole affordance.
struct SpeciesStripView: View {

    @Binding var selection: Species
    var style: GardenStyle = .night

    // Sized so all twelve fit down one edge without scrolling. A picker that
    // hides half its options behind a scroll is worse than smaller glyphs.
    private let glyphHeight: CGFloat = 21
    private let spacing: CGFloat = 11

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(Species.allCases) { species in
                let isSelected = species == selection
                SpeciesGlyph(species: species, color: glyphColor(species))
                    .frame(width: glyphHeight, height: glyphHeight)
                    .opacity(isSelected ? 1.0 : 0.44)
                    .scaleEffect(isSelected ? 1.0 : 0.82)
                    .shadow(color: isSelected ? glyphColor(species).opacity(style.isLight ? 0.0 : 0.65) : .clear, radius: 7)
                    .accessibilityLabel(species.localizedName)
                    .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .gesture(
            // A drag runs through the strip, so the whole set can be auditioned
            // in one movement rather than five taps.
            DragGesture(minimumDistance: 0)
                .onChanged { select(atY: $0.location.y) }
        )
        .animation(.easeOut(duration: 0.22), value: selection)
    }

    /// The strip previews the species, not a particular row, so it uses the
    /// species hue at a fixed brightness. Reading it off a real row made the
    /// paler species glow and the deeper ones vanish into the background.
    private func glyphColor(_ species: Species) -> Color {
        // On paper the glyphs have to darken, or the strip disappears into it.
        Color(hue: species.hueDegrees / 360.0,
              saturation: style.isLight ? 0.42 * species.saturationScale + 0.22
                                        : 0.30 * species.saturationScale + 0.10,
              brightness: style.isLight ? 0.42 : 0.93)
    }

    private func select(atY y: CGFloat) {
        let step = glyphHeight + spacing
        let index = Int((y - 10) / step)
        let clamped = min(max(index, 0), Species.allCases.count - 1)
        let species = Species.allCases[clamped]
        if species != selection { selection = species }
    }
}

/// One flower's head, scaled to fit. Filled parts and stroke-only parts are
/// drawn as two shapes, because a dandelion is mostly spokes and would come out
/// an empty ring if only its fills were rendered.
struct SpeciesGlyph: View {
    let species: Species
    let color: Color

    var body: some View {
        ZStack {
            HeadShape(species: species, filledParts: true).fill(color)
            HeadShape(species: species, filledParts: false)
                .stroke(color, style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        }
    }
}

private struct HeadShape: Shape {
    let species: Species
    let filledParts: Bool

    func path(in rect: CGRect) -> Path {
        let parts = FlowerGeometry.head(for: species)
            .filter { filledParts ? $0.fill > 0 : $0.fill == 0 }
        guard !parts.isEmpty else { return Path() }

        // Fit the whole head, not just this half of it, so the filled and stroked
        // layers land on top of each other.
        let bounds = FlowerGeometry.bounds(for: species)
        guard bounds.width > 0, bounds.height > 0 else { return Path() }

        let scale = min(rect.width / bounds.width, rect.height / bounds.height) * 0.92
        // SwiftUI's y runs downward and the geometry is drawn y-up, so flip here.
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: -scale)
            .translatedBy(x: -bounds.midX, y: -bounds.midY)

        let combined = CGMutablePath()
        for part in parts { combined.addPath(part.path, transform: transform) }
        return Path(combined)
    }
}
