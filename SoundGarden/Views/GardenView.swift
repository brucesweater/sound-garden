import SwiftUI
import SpriteKit

/// One garden, full screen. Saving is automatic and silent — there is no save
/// button here and there will never be one.
struct GardenView: View {

    let garden: Garden
    @ObservedObject var store: GardenStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var host = GardenHost()
    @State private var renaming = false
    @State private var listening = false
    @State private var chromeVisible = true
    @State private var pickingStyle = false
    @State private var idleTask: Task<Void, Never>?
    @State private var draftName = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            SpriteView(scene: host.scene, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()

            if !listening {
                Group {
                    chrome

                    SpeciesStripView(selection: $host.species, style: host.sequencer.garden.style)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 14)

                    ListenGlyph(tint: Color(host.sequencer.garden.style.chromeColor)) { enterListenMode() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 8)
                        .padding(.bottom, 8)

                    StyleGlyph(tint: Color(host.sequencer.garden.style.chromeColor)) {
                        wakeChrome()
                        withAnimation(.easeOut(duration: 0.28)) { pickingStyle.toggle() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 8)
                    .padding(.bottom, 8)

                    if pickingStyle {
                        StylePickerView(selection: $host.style) { style in
                            host.sequencer.setStyle(style)
                            host.scene.reloadGarden()
                            wakeChrome()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 62)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .opacity(chromeVisible ? 1 : 0)
                // Faded chrome is not just invisible, it is gone: a stray tap on
                // a control you cannot see would be worse than no fade at all.
                .allowsHitTesting(chromeVisible)
                .animation(.easeInOut(duration: 0.9), value: chromeVisible)
            } else {
                ListenModeOverlay { exitListenMode() }
            }
        }
        .background(AppTheme.skyBottom)
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            host.attach(to: garden, store: store)
            draftName = garden.name
            host.style = garden.style
            // This garden is what the Lock Screen should be showing from now on.
            host.sequencer.becomeActive()
            host.scene.onInteraction = { wakeChrome() }
            wakeChrome()
            #if DEBUG
            if ProcessInfo.processInfo.environment["DEV_LAUNCH"] == "styles" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { pickingStyle = true }
            }
            if ProcessInfo.processInfo.environment["DEV_LAUNCH"] == "wither" {
                host.scene.debugWitherOne(after: 3.0)
            }
            if ProcessInfo.processInfo.environment["DEV_LAUNCH"] == "listen" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { enterListenMode() }
            }
            #endif
        }
        .onDisappear {
            idleTask?.cancel()
            host.sequencer.resignActive()
        }
        .simultaneousGesture(
            // Touching the chrome itself should also count as still being here.
            DragGesture(minimumDistance: 0).onChanged { _ in wakeChrome() }
        )
        .onChange(of: host.species) { _, species in
            host.scene.selectedSpecies = species
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Back in front: the scene's own update loop takes over again.
                host.sequencer.endBackgroundDriving()
            } else {
                // SKScene.update stops the moment the app leaves the foreground,
                // so the beat has to be polled from somewhere that does not.
                host.sequencer.beginBackgroundDriving()
                // Belt and braces: every mutation already persists, but a garden
                // must survive being force-quit from the background too.
                store.save()
            }
        }
    }

    private var chrome: some View {
        HStack(alignment: .center, spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(Color(host.sequencer.garden.style.chromeColor))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("garden.back", comment: "Return to the list of gardens"))

            Spacer(minLength: 0)

            if renaming {
                TextField("", text: $draftName)
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Color(host.sequencer.garden.style.inkColor))
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.plain)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .frame(maxWidth: 220)
                    .onSubmit { commitName() }
                    .onChange(of: nameFocused) { _, focused in
                        if !focused { commitName() }
                    }
            } else {
                Text(host.sequencer.garden.name)
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Color(host.sequencer.garden.style.chromeColor))
                    .lineLimit(1)
                    .onTapGesture {
                        draftName = host.sequencer.garden.name
                        renaming = true
                        nameFocused = true
                    }
                    .accessibilityHint(Text("garden.rename", comment: "Hint that tapping the name renames the garden"))
            }

            Spacer(minLength: 0)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 6)
    }

    /// Chrome shows itself on any touch and fades again after four still seconds.
    private func wakeChrome() {
        idleTask?.cancel()
        if !chromeVisible { chromeVisible = true }
        guard !listening else { return }
        idleTask = Task {
            try? await Task.sleep(for: .seconds(AppTheme.Chrome.idleFadeDelay))
            guard !Task.isCancelled else { return }
            chromeVisible = false
        }
    }

    private func enterListenMode() {
        idleTask?.cancel()
        withAnimation(.easeInOut(duration: 0.6)) { listening = true }
        host.scene.setPresentation(.listening)
    }

    private func exitListenMode() {
        withAnimation(.easeInOut(duration: 0.5)) { listening = false }
        host.scene.setPresentation(.editing)
        wakeChrome()
    }

    private func commitName() {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { host.sequencer.rename(to: trimmed) }
        renaming = false
    }
}

/// Keeps the scene and the sequencer alive across SwiftUI's view rebuilds.
/// Without this the garden would be thrown away every time the layout changed.
@MainActor
final class GardenHost: ObservableObject {
    let sequencer = GardenSequencer()
    let scene: GardenScene

    @Published var species: Species = .bellflower
    @Published var style: GardenStyle = .night

    private var attached = false

    init() {
        scene = GardenScene(sequencer: sequencer)
        scene.selectedSpecies = species
    }

    /// Loads the garden and wires persistence. Called once, from `onAppear`.
    func attach(to garden: Garden, store: GardenStore) {
        guard !attached else { return }
        attached = true
        sequencer.load(garden)
        sequencer.onChanged = { [weak store] updated in
            store?.update(updated)
        }
        scene.reloadGarden()
    }
}
