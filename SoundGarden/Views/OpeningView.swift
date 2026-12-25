import SwiftUI
import os

/// What the app does, done once, before you do it: a point of light, a stem, a
/// flower opening. No words, no logo, no progress bar.
///
/// It covers the list rather than delaying it — everything behind is already
/// built and ready — and one touch anywhere ends it. Nobody should ever have to
/// sit through this twice.
struct OpeningView: View {

    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var spark = false
    @State private var stemGrowth: CGFloat = 0
    @State private var opened = false
    @State private var ring = false
    @State private var leaving = false
    /// Set when the view is created. A `static let` would have been initialised
    /// lazily on first touch — which was inside `finish()`, so it measured zero.
    @State private var startedAt = Date()

    private let style = GardenStyle.night
    private let species = Species.camellia
    private let row = 9

    var body: some View {
        GeometryReader { geo in
            let base = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.72)
            let tip = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.42)

            ZStack {
                LinearGradient(colors: [Color(style.sky().top), Color(style.sky().bottom)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                OpeningStem(base: base, tip: tip)
                    .trim(from: 0, to: stemGrowth)
                    .stroke(flowerColor.opacity(0.48),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                // The seed of light the whole thing grows out of.
                Circle()
                    .fill(flowerColor)
                    .frame(width: spark ? 5 : 0, height: spark ? 5 : 0)
                    .opacity(spark ? (opened ? 0 : 0.9) : 0)
                    .position(base)
                    .blur(radius: 1)

                Circle()
                    .strokeBorder(Color.white.opacity(ring ? 0 : 0.5), lineWidth: ring ? 0.5 : 1.6)
                    .frame(width: ring ? 260 : 14, height: ring ? 260 : 14)
                    .position(tip)

                SpeciesGlyph(species: species, color: flowerColor)
                    .frame(width: 74, height: 74)
                    .scaleEffect(opened ? 1 : 0.15)
                    .opacity(opened ? 1 : 0)
                    .position(tip)
            }
            .opacity(leaving ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture { finish() }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text("opening.skip", comment: "Skip the opening"))
            .task { await run() }
        }
        .ignoresSafeArea()
    }

    private var flowerColor: Color {
        Color(style.flowerColor(row: row, species: species))
    }

    private func run() async {
        guard !reduceMotion else {
            // Still an opening, just not a moving one.
            spark = true; stemGrowth = 1; opened = true
            try? await Task.sleep(for: .milliseconds(500))
            finish()
            return
        }

        withAnimation(.easeOut(duration: 0.34)) { spark = true }
        try? await Task.sleep(for: .milliseconds(220))
        guard !leaving else { return }

        withAnimation(.easeInOut(duration: 0.62)) { stemGrowth = 1 }
        try? await Task.sleep(for: .milliseconds(430))
        guard !leaving else { return }

        withAnimation(.easeOut(duration: 0.52)) { opened = true }
        withAnimation(.easeOut(duration: 0.85)) { ring = true }
        GardenAudio.shared.play(species: species, row: row, velocity: 74)

        try? await Task.sleep(for: .milliseconds(620))
        guard !leaving else { return }
        finish()
    }

    private func finish() {
        guard !leaving else { return }
        // The state change has to happen *inside* the animation block. Setting it
        // outside and animating nothing makes the opening snap away instead of
        // dissolving, which is worse than having no opening at all.
        withAnimation(.easeOut(duration: 0.42)) { leaving = true }
        #if DEBUG
        Self.log.notice("opening finished after \(Date().timeIntervalSince(startedAt) * 1000, format: .fixed(precision: 0), privacy: .public) ms")
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: onFinish)
    }

    private static let log = Logger(subsystem: "app.soundgarden", category: "opening")
}

/// A stem that leans slightly, so the opening is drawn rather than ruled.
private struct OpeningStem: Shape {
    let base: CGPoint
    let tip: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: base)
        let lean = (tip.y - base.y) * 0.16
        path.addCurve(to: tip,
                      control1: CGPoint(x: base.x + lean, y: base.y + (tip.y - base.y) * 0.35),
                      control2: CGPoint(x: base.x + lean * 0.4, y: base.y + (tip.y - base.y) * 0.75))
        return path
    }
}
