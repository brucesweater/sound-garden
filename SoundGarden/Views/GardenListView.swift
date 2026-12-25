import SwiftUI

/// The root: every saved garden, on a near-black ground.
struct GardenListView: View {

    @ObservedObject var store: GardenStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var player = ListPlayer()
    let open: (Garden) -> Void

    @State private var pendingUndo: (garden: Garden, index: Int)?
    @State private var undoTask: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .bottom) {
            AppTheme.listGround.ignoresSafeArea()

            if store.gardens.isEmpty {
                emptyState
            } else {
                list
            }

            VStack(spacing: 12) {
                if let pendingUndo { undoToast(for: pendingUndo) }
                newGardenButton
            }
            .padding(.bottom, 22)
        }
        .onAppear { store.flushThumbnails() }
        .onChange(of: scenePhase) { _, phase in
            player.handleScenePhase(active: phase == .active)
        }
        .onDisappear { player.stop() }
    }

    private var list: some View {
        List {
            ForEach(store.gardens) { garden in
                GardenRowView(
                    garden: garden,
                    thumbnail: store.thumbnail(for: garden),
                    isPlaying: player.playingID == garden.id,
                    onPlayToggle: { player.toggle(garden) },
                    onRename: { store.rename(garden, to: $0) }
                )
                .contentShape(Rectangle())
                .onTapGesture { open(garden) }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(Color.white.opacity(0.06))
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { delete(garden) } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 74) }
    }

    private var emptyState: some View {
        Text("list.empty", comment: "Shown when every garden has been deleted")
            .font(.system(size: 15, weight: .regular, design: .serif))
            .foregroundStyle(AppTheme.listInk.opacity(0.42))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 56)
    }

    private var newGardenButton: some View {
        Button {
            let garden = store.newGarden()
            open(garden)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 19, weight: .light))
                .foregroundStyle(AppTheme.listInk.opacity(0.55))
                .frame(width: 52, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("list.new", comment: "Create a new garden"))
    }

    private func undoToast(for pending: (garden: Garden, index: Int)) -> some View {
        HStack(spacing: 16) {
            Text("list.deleted", comment: "Confirms a garden was removed")
                .font(.system(size: 14, design: .serif))
                .foregroundStyle(AppTheme.listInk.opacity(0.7))
            Button {
                undoTask?.cancel()
                store.restore(pending.garden, at: pending.index)
                pendingUndo = nil
            } label: {
                Text("list.undo", comment: "Put the deleted garden back")
                    .font(.system(size: 14, weight: .medium, design: .serif))
                    .foregroundStyle(AppTheme.playGlow)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(
            Capsule().fill(AppTheme.toastBackground)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func delete(_ garden: Garden) {
        if player.playingID == garden.id { player.stop() }
        guard let index = store.delete(garden) else { return }
        undoTask?.cancel()
        withAnimation(.easeOut(duration: 0.25)) {
            pendingUndo = (garden, index)
        }
        undoTask = Task {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            // The window has closed; only now is the thumbnail really gone.
            store.discardThumbnail(for: garden)
            withAnimation(.easeOut(duration: 0.25)) { pendingUndo = nil }
        }
    }
}

/// Plays a garden from the list without opening it. One at a time.
@MainActor
final class ListPlayer: ObservableObject {
    @Published private(set) var playingID: UUID?
    private let sequencer = GardenSequencer()

    func toggle(_ garden: Garden) {
        if playingID == garden.id { stop() } else { start(garden) }
    }

    func start(_ garden: Garden) {
        sequencer.load(garden)
        sequencer.startSelfDriving()
        playingID = garden.id
    }

    func stop() {
        guard playingID != nil else { return }
        sequencer.stopSelfDriving()
        playingID = nil
    }

    /// The list's display link stops with the app, so hand over to the timer.
    func handleScenePhase(active: Bool) {
        guard playingID != nil else { return }
        if active { sequencer.endBackgroundDriving() }
        else { sequencer.beginBackgroundDriving() }
    }
}
