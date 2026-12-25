import SwiftUI

/// One garden in the list: a picture of its own layout, its name, a soft cluster
/// standing in for how many flowers it holds, and a glyph that plays it where it
/// sits without going anywhere.
struct GardenRowView: View {

    let garden: Garden
    let thumbnail: UIImage?
    let isPlaying: Bool
    let onPlayToggle: () -> Void
    let onRename: (String) -> Void

    @State private var draftName: String = ""
    @State private var editing = false
    @FocusState private var nameFocused: Bool
    @State private var breathing = false

    var body: some View {
        HStack(spacing: 14) {
            thumbnailView
            VStack(alignment: .leading, spacing: 7) {
                name
                FlowerCluster(flowers: garden.flowers)
            }
            Spacer(minLength: 6)
            playGlyph
        }
        .padding(.vertical, 9)
        .onAppear { draftName = garden.name }
        .onChange(of: garden.name) { _, name in
            if !nameFocused { draftName = name }
        }
    }

    /// A plain label until it is tapped. As an always-live text field it filled
    /// the row's width and swallowed taps meant to open the garden, so a name is
    /// only editable once you have asked for it.
    @ViewBuilder
    private var name: some View {
        if editing {
            TextField("", text: $draftName)
                .font(.system(size: 17, design: .serif))
                .foregroundStyle(AppTheme.listInk)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { commitName() }
                .onChange(of: nameFocused) { _, focused in
                    if !focused { commitName() }
                }
        } else {
            Text(garden.name)
                .font(.system(size: 17, design: .serif))
                .foregroundStyle(AppTheme.listInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .contentShape(Rectangle())
                .onTapGesture {
                    draftName = garden.name
                    editing = true
                    nameFocused = true
                }
                .accessibilityHint(Text("garden.rename", comment: "Hint that tapping the name renames the garden"))
        }
    }

    private var thumbnailView: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail).resizable()
            } else {
                Rectangle().fill(AppTheme.skyBottom)
            }
        }
        .frame(width: 88, height: 59)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
        )
        // A garden that is sounding breathes, slowly, rather than flashing.
        .shadow(color: AppTheme.playGlow.opacity(isPlaying ? (breathing ? 0.55 : 0.14) : 0),
                radius: breathing ? 13 : 5)
        .animation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: breathing)
        .onChange(of: isPlaying) { _, playing in
            breathing = playing
        }
        .onAppear { breathing = isPlaying }
    }

    private var playGlyph: some View {
        Button(action: onPlayToggle) {
            Image(systemName: isPlaying ? "pause" : "play")
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(isPlaying ? AppTheme.playGlow : AppTheme.listInk.opacity(0.45))
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying
                            ? Text("list.stop", comment: "Stop playing this garden")
                            : Text("list.play", comment: "Play this garden without opening it"))
    }

    private func commitName() {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed != garden.name { onRename(trimmed) }
        draftName = trimmed.isEmpty ? garden.name : trimmed
        editing = false
    }
}

/// How full a garden is, without a numeral: one soft dot per flower, in that
/// flower's own colour, wrapping into a small cluster.
struct FlowerCluster: View {
    let flowers: [Flower]

    private let maximum = 18

    var body: some View {
        HStack(spacing: 3) {
            ForEach(flowers.prefix(maximum)) { flower in
                Circle()
                    .fill(AppTheme.hue(forRow: flower.row, species: flower.species))
                    .frame(width: 4, height: 4)
                    .opacity(0.75)
            }
            if flowers.count > maximum {
                Circle()
                    .fill(AppTheme.listInk)
                    .frame(width: 4, height: 4)
                    .opacity(0.30)
            }
        }
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityLabel(Text("list.flowers", comment: "Accessibility description of the flower cluster"))
        .accessibilityValue(Text(verbatim: "\(flowers.count)"))
    }
}
