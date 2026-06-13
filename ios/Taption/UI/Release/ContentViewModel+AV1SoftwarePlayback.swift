import Foundation

// MARK: - AV1 Software Playback
extension ContentViewModel {
    var isUsingAV1SoftwarePlayback: Bool {
        av1SoftwarePlaybackController.isActive
    }

    func configureAV1SoftwarePlaybackIfNeeded(
        metadata: VideoFileMetadata,
        sourceName: String
    ) {
        av1SoftwarePlayer = av1SoftwarePlaybackController.configureIfNeeded(
            metadata: metadata,
            sourceURL: selectedVideoURL,
            sourceName: sourceName,
            currentTime: videoState.currentTime,
            isPlaying: isPlaying,
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            }
        )
    }

    func clearAV1SoftwarePlayback() {
        av1SoftwarePlayer = av1SoftwarePlaybackController.clear()
    }

    func syncAV1SoftwarePlayback(playing: Bool) {
        av1SoftwarePlayer = av1SoftwarePlaybackController.sync(
            playing: playing,
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            }
        )
    }

    func seekAV1SoftwarePlayback(to time: TimeInterval, exact: Bool) {
        av1SoftwarePlaybackController.seek(
            to: time,
            exact: exact,
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields)
            }
        )
    }
}
