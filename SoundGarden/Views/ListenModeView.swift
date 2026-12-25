import SwiftUI

/// Listen Mode has no interface of its own. It is the garden with everything
/// taken away — so this is an invisible layer that swallows one tap to leave,
/// plus the glyph that gets you in.
///
/// The scene is not rebuilt on the way in or out. Tearing down and recreating it
/// would restart the clock and cut the music, which is the one thing this mode
/// exists to avoid.
struct ListenModeOverlay: View {
    let onExit: () -> Void

    @State private var hintVisible = true

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: onExit)

            // A single line, shown once as you arrive and then gone. Without it
            // there is no way to discover that a tap gets you out.
            Text("listen.exit", comment: "Told once on entering Listen Mode")
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(AppTheme.listInk.opacity(0.30))
                .opacity(hintVisible ? 1 : 0)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 54)
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("listen.exit", comment: "Told once on entering Listen Mode"))
        .onAppear {
            withAnimation(.easeIn(duration: 0.8).delay(3.0)) { hintVisible = false }
        }
    }
}

/// The way in: one glyph, bottom right.
struct ListenGlyph: View {
    var tint: Color = AppTheme.Chrome.dim
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "moon")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("listen.enter", comment: "Enter Listen Mode"))
    }
}
