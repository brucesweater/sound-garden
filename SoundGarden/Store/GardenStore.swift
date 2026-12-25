import Foundation
import SwiftUI
import os

/// Every garden, in one JSON file in Documents.
///
/// Not SwiftData, not Core Data: the data is a few kilobytes, and a flat file is
/// far easier to migrate, back up, and read with your own eyes when something
/// looks wrong.
@MainActor
final class GardenStore: ObservableObject {

    @Published private(set) var gardens: [Garden] = []

    private static let log = Logger(subsystem: "app.soundgarden", category: "store")

    private let fileURL: URL
    private let thumbnails: ThumbnailRenderer

    /// Planting fires a mutation per tap, and redrawing a thumbnail on each one
    /// would put image rendering on the main thread in the middle of the canvas
    /// animating. Coalesce instead: the list is not on screen while planting.
    private var pendingThumbnails: Set<UUID> = []
    private var thumbnailTask: Task<Void, Never>?

    init(directory: URL? = nil) {
        let root = directory ?? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = root.appendingPathComponent("gardens.json")
        thumbnails = ThumbnailRenderer(directory: root)
        load()
    }

    // MARK: Reading

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            seedFirstLaunch()
            return
        }
        do {
            gardens = try decoder.decode([Garden].self, from: data)
        } catch {
            // A corrupt file must not brick the app. Keep the bad copy so it can
            // be looked at, and carry on with a fresh garden.
            Self.log.error("could not read gardens.json: \(error.localizedDescription, privacy: .public)")
            try? FileManager.default.moveItem(
                at: fileURL,
                to: fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))"))
            seedFirstLaunch()
        }
    }

    private func seedFirstLaunch() {
        gardens = [.example()]
        save()
    }

    // MARK: Writing

    /// Called on every mutation and on scene phase changes. There is no save
    /// button anywhere in this app and there never will be.
    func save() {
        do {
            let data = try encoder.encode(gardens)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.log.error("could not write gardens.json: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Mutating

    @discardableResult
    func newGarden() -> Garden {
        let garden = Garden.untitled()
        gardens.insert(garden, at: 0)
        save()
        refreshThumbnail(for: garden)
        return garden
    }

    func update(_ garden: Garden) {
        guard let index = gardens.firstIndex(where: { $0.id == garden.id }) else { return }
        var updated = garden
        updated.modifiedAt = Date()
        gardens[index] = updated
        save()
        refreshThumbnail(for: updated)
    }

    func rename(_ garden: Garden, to name: String) {
        guard let index = gardens.firstIndex(where: { $0.id == garden.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        gardens[index].name = trimmed.isEmpty ? Garden.untitled().name : trimmed
        gardens[index].modifiedAt = Date()
        save()
    }

    /// Deletion keeps the index so an undo can put the garden back where it was
    /// rather than at the top of the list.
    @discardableResult
    func delete(_ garden: Garden) -> Int? {
        guard let index = gardens.firstIndex(where: { $0.id == garden.id }) else { return nil }
        gardens.remove(at: index)
        save()
        return index
    }

    func restore(_ garden: Garden, at index: Int) {
        gardens.insert(garden, at: min(index, gardens.count))
        save()
    }

    /// Called once a deletion can no longer be undone.
    func discardThumbnail(for garden: Garden) {
        thumbnails.discard(for: garden.id)
    }

    // MARK: Thumbnails

    func thumbnail(for garden: Garden) -> UIImage? {
        thumbnails.image(for: garden)
    }

    private func refreshThumbnail(for garden: Garden) {
        pendingThumbnails.insert(garden.id)
        thumbnailTask?.cancel()
        thumbnailTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.flushThumbnails()
        }
    }

    /// Draws any thumbnail that a mutation has left stale.
    ///
    /// Deliberately not called from `save()`: saving happens on every single
    /// plant, so flushing there would render on every tap and undo the whole
    /// point of coalescing. It runs on a pause in editing, when the list appears,
    /// and when the app leaves the foreground — the only moments a thumbnail is
    /// about to be looked at.
    func flushThumbnails() {
        thumbnailTask?.cancel()
        thumbnailTask = nil
        guard !pendingThumbnails.isEmpty else { return }
        let ids = pendingThumbnails
        pendingThumbnails.removeAll()
        for garden in gardens where ids.contains(garden.id) {
            thumbnails.render(garden)
        }
    }

    // MARK: Coding

    private var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]   // readable when something looks wrong
        return e
    }

    private var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
