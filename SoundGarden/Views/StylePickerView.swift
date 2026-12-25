import SwiftUI

/// Five swatches, no words. Each shows its own ground with one flower standing
/// on it, which is the whole of what a style is.
struct StylePickerView: View {

    @Binding var selection: GardenStyle
    let onPick: (GardenStyle) -> Void

    var body: some View {
        HStack(spacing: 9) {
            ForEach(GardenStyle.allCases) { style in
                StyleSwatch(style: style, isSelected: style == selection)
                    .onTapGesture {
                        guard style != selection else { return }
                        withAnimation(.easeOut(duration: 0.3)) { selection = style }
                        onPick(style)
                    }
                    .accessibilityLabel(Text(styleName(style)))
                    .accessibilityAddTraits(style == selection ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            Capsule().fill(Color.black.opacity(0.28))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
        )
    }

    /// Spoken only. Nothing here is drawn as text.
    private func styleName(_ style: GardenStyle) -> LocalizedStringKey {
        LocalizedStringKey("style.\(style.rawValue)")
    }
}

private struct StyleSwatch: View {
    let style: GardenStyle
    let isSelected: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(style.sky().top), Color(style.sky().bottom)],
                           startPoint: .top, endPoint: .bottom)
            SpeciesGlyph(species: .camellia,
                         color: Color(style.flowerColor(row: 9, species: .camellia)))
                .frame(width: 17, height: 17)
                .offset(y: -1)
        }
        .frame(width: 34, height: 27)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(isSelected ? Color.white.opacity(0.85) : Color.white.opacity(0.14),
                              lineWidth: isSelected ? 1.4 : 0.5)
        )
        .scaleEffect(isSelected ? 1.0 : 0.9)
        .shadow(color: isSelected ? .white.opacity(0.3) : .clear, radius: 6)
    }
}

/// The way in: one glyph, bottom left, mirroring the listen glyph opposite.
struct StyleGlyph: View {
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("style.choose", comment: "Open the style picker"))
    }
}
