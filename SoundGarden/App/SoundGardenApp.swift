import SwiftUI

@main
struct SoundGardenApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = GardenStore()
    @State private var path: [Garden] = []
    /// Cold launch only. Coming back from the background is not an arrival.
    @State private var showOpening = true

    init() {
        GardenAudio.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $path) {
                GardenListView(store: store) { garden in
                    path.append(garden)
                }
                .navigationDestination(for: Garden.self) { garden in
                    GardenView(garden: garden, store: store)
                }
            }
            .overlay {
                if showOpening {
                    OpeningView { showOpening = false }
                        .transition(.opacity)
                }
            }
            .preferredColorScheme(.dark)
            .statusBarHidden()
            #if DEBUG
            // Development aid. DEV_LAUNCH=garden opens the first garden,
            // =listen opens it already in Listen Mode, =wither removes a flower
            // after a moment so the petal fall can be watched. Nothing here
            // ships, and an ordinary run still starts on the list.
            .onAppear {
                let dev = ProcessInfo.processInfo.environment["DEV_LAUNCH"]
                if dev == "garden" || dev == "listen" || dev == "wither" || dev == "styles",
                   let first = store.gardens.first, path.isEmpty {
                    path.append(first)
                }
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: GardenAudio.shared.resume()
            default:
                store.flushThumbnails()
                store.save()
            }
        }
    }
}
