import MediaPlayer

/// Puts the garden's name on the Lock Screen and wires the transport buttons
/// there to the same playback the app is running.
///
/// Every caller is already on the main thread — the display link, the main-queue
/// background timer, and SwiftUI — so this is not actor-isolated. Isolating it
/// would only force hops that change nothing.
final class NowPlaying {

    static let shared = NowPlaying()

    private var wired = false
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?

    private init() {}

    /// Called once, the first time something plays.
    private func wireCommands() {
        guard !wired else { return }
        wired = true
        let centre = MPRemoteCommandCenter.shared()

        centre.playCommand.isEnabled = true
        centre.playCommand.addTarget { [weak self] _ in
            guard let onPlay = self?.onPlay else { return .noActionableNowPlayingItem }
            onPlay()
            return .success
        }

        centre.pauseCommand.isEnabled = true
        centre.pauseCommand.addTarget { [weak self] _ in
            guard let onPause = self?.onPause else { return .noActionableNowPlayingItem }
            onPause()
            return .success
        }

        centre.togglePlayPauseCommand.isEnabled = true
        centre.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else { return .noActionableNowPlayingItem }
            if isPlaying { onPause?() } else { onPlay?() }
            return .success
        }

        // A garden has no end and no scrubbable position, so nothing else is on.
        for command in [centre.nextTrackCommand, centre.previousTrackCommand,
                        centre.seekForwardCommand, centre.seekBackwardCommand,
                        centre.changePlaybackPositionCommand] {
            command.isEnabled = false
        }
    }

    private(set) var isPlaying = false

    func began(garden: Garden) {
        wireCommands()
        isPlaying = true
        var info: [String: Any] = [:]
        info[MPMediaItemPropertyTitle] = garden.name
        info[MPMediaItemPropertyArtist] = Bundle.main.localizedDisplayName
        // The loop never ends and cannot be scrubbed, which is exactly what a
        // live stream is. Marking it so keeps a stale timeline off the Lock Screen.
        info[MPNowPlayingInfoPropertyIsLiveStream] = true
        info[MPNowPlayingInfoPropertyPlaybackRate] = 1.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }

    func paused() {
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] = 0.0
        MPNowPlayingInfoCenter.default().playbackState = .paused
    }

    func ended() {
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }
}

private extension Bundle {
    /// `object(forInfoDictionaryKey:)` returns the base-language value, so it
    /// would put "Sound Garden" on a Chinese Lock Screen. The localized
    /// dictionary is where InfoPlist.strings actually lands.
    var localizedDisplayName: String {
        localizedInfoDictionary?["CFBundleDisplayName"] as? String
            ?? object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Sound Garden"
    }
}
