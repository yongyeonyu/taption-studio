import Foundation
import SwiftVLC

typealias AV1SoftwarePlaybackLogHandler = (String, [String: AutomationLogValue]) -> Void

@MainActor
final class AV1SoftwarePlaybackController {
    private(set) var player: SwiftVLC.Player?
    private(set) var sourceURL: URL?

    var isActive: Bool {
        player != nil && sourceURL != nil
    }

    func configureIfNeeded(
        metadata: VideoFileMetadata,
        sourceURL: URL?,
        sourceName: String,
        currentTime: TimeInterval,
        isPlaying: Bool,
        log: AV1SoftwarePlaybackLogHandler
    ) -> SwiftVLC.Player? {
        guard VideoPlaybackCodecRegistration.isAV1CodecLabel(metadata.details.codec),
              let sourceURL else {
            return clear()
        }

        guard self.sourceURL != sourceURL || player == nil else {
            return player
        }

        clear()

        let softwarePlayer = SwiftVLC.Player()
        do {
            let media = try SwiftVLC.Media(url: sourceURL)
            softwarePlayer.load(media)
            try softwarePlayer.setAudioVolume(.muted)
            self.sourceURL = sourceURL
            player = softwarePlayer
            seek(to: currentTime, exact: true, log: log)
            _ = sync(playing: isPlaying, log: log)
            log(
                "av1_software_playback_enabled",
                [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "hardware_av1": .bool(VideoPlaybackCodecRegistration.supportsHardwareAV1Decode()),
                    "status": .string("ok")
                ]
            )
        } catch {
            clear()
            log(
                "av1_software_playback_enabled",
                [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "reason": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }

        return player
    }

    @discardableResult
    func clear() -> SwiftVLC.Player? {
        player?.stop()
        player = nil
        sourceURL = nil
        return nil
    }

    func sync(
        playing: Bool,
        log: AV1SoftwarePlaybackLogHandler
    ) -> SwiftVLC.Player? {
        guard let softwarePlayer = player else { return nil }

        do {
            try softwarePlayer.setAudioVolume(.muted)
            if playing {
                if softwarePlayer.currentMedia == nil, let sourceURL {
                    try softwarePlayer.play(url: sourceURL)
                } else {
                    try softwarePlayer.play()
                }
            } else {
                softwarePlayer.pause()
            }
        } catch {
            log(
                "av1_software_playback_sync_failed",
                [
                    "is_playing": .bool(playing),
                    "reason": .string(String(describing: error))
                ]
            )
        }

        return player
    }

    func seek(
        to time: TimeInterval,
        exact: Bool,
        log: AV1SoftwarePlaybackLogHandler
    ) {
        guard let softwarePlayer = player else { return }

        if softwarePlayer.currentMedia == nil, let sourceURL {
            do {
                let media = try SwiftVLC.Media(url: sourceURL)
                softwarePlayer.load(media)
            } catch {
                log(
                    "av1_software_playback_seek_failed",
                    [
                        "target_sec": .double(time),
                        "exact": .bool(exact),
                        "reason": .string(String(describing: error))
                    ]
                )
                return
            }
        }

        let milliseconds = Int64((max(0, time) * 1000).rounded())
        do {
            try softwarePlayer.seek(to: .milliseconds(milliseconds), fast: !exact)
        } catch {
            log(
                "av1_software_playback_seek_failed",
                [
                    "target_sec": .double(time),
                    "exact": .bool(exact),
                    "reason": .string(String(describing: error))
                ]
            )
        }
    }
}
