import Foundation
import SwiftVLC

// MARK: - AV1 Software Playback
extension ContentViewModel {
    var isUsingAV1SoftwarePlayback: Bool {
        av1SoftwarePlayer != nil && av1SoftwarePlaybackURL != nil
    }

    func configureAV1SoftwarePlaybackIfNeeded(
        metadata: VideoFileMetadata,
        sourceName: String
    ) {
        guard VideoPlaybackCodecRegistration.isAV1CodecLabel(metadata.details.codec),
              let sourceURL = selectedVideoURL else {
            clearAV1SoftwarePlayback()
            return
        }

        guard av1SoftwarePlaybackURL != sourceURL || av1SoftwarePlayer == nil else {
            return
        }

        clearAV1SoftwarePlayback()

        let softwarePlayer = SwiftVLC.Player()
        do {
            let media = try SwiftVLC.Media(url: sourceURL)
            softwarePlayer.load(media)
            try softwarePlayer.setAudioVolume(.muted)
            av1SoftwarePlaybackURL = sourceURL
            av1SoftwarePlayer = softwarePlayer
            seekAV1SoftwarePlayback(to: videoState.currentTime, exact: true)
            syncAV1SoftwarePlayback(playing: isPlaying)
            logAutomation(
                "av1_software_playback_enabled",
                fields: [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "hardware_av1": .bool(VideoPlaybackCodecRegistration.supportsHardwareAV1Decode()),
                    "status": .string("ok")
                ]
            )
        } catch {
            av1SoftwarePlaybackURL = nil
            av1SoftwarePlayer = nil
            logAutomation(
                "av1_software_playback_enabled",
                fields: [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "reason": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    func clearAV1SoftwarePlayback() {
        av1SoftwarePlayer?.stop()
        av1SoftwarePlayer = nil
        av1SoftwarePlaybackURL = nil
    }

    func syncAV1SoftwarePlayback(playing: Bool) {
        guard let softwarePlayer = av1SoftwarePlayer else { return }

        do {
            try softwarePlayer.setAudioVolume(.muted)
            if playing {
                if softwarePlayer.currentMedia == nil, let sourceURL = av1SoftwarePlaybackURL {
                    try softwarePlayer.play(url: sourceURL)
                } else {
                    try softwarePlayer.play()
                }
            } else {
                softwarePlayer.pause()
            }
        } catch {
            logAutomation(
                "av1_software_playback_sync_failed",
                fields: [
                    "is_playing": .bool(playing),
                    "reason": .string(String(describing: error))
                ]
            )
        }
    }

    func seekAV1SoftwarePlayback(to time: TimeInterval, exact: Bool) {
        guard let softwarePlayer = av1SoftwarePlayer,
              softwarePlayer.currentMedia != nil else { return }

        let milliseconds = Int64((max(0, time) * 1000).rounded())
        do {
            try softwarePlayer.seek(to: .milliseconds(milliseconds), fast: !exact)
        } catch {
            logAutomation(
                "av1_software_playback_seek_failed",
                fields: [
                    "target_sec": .double(time),
                    "exact": .bool(exact),
                    "reason": .string(String(describing: error))
                ]
            )
        }
    }
}
