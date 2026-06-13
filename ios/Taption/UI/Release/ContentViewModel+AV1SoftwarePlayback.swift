import Foundation
import SwiftVLC
import UIKit

// MARK: - AV1 Software Playback
extension ContentViewModel {
    private static let av1SoftwarePreviewThumbnailWidth = 960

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
        requestAV1SoftwarePreviewThumbnail(
            at: videoState.currentTime,
            reason: "media_open",
            force: true
        )
    }

    func clearAV1SoftwarePlayback() {
        av1SoftwarePreviewTask?.cancel()
        av1SoftwarePreviewTask = nil
        av1SoftwarePreviewRequestID = nil
        av1SoftwarePreviewMilliseconds = nil
        av1SoftwarePreviewImage = nil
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

    func previewAV1SoftwarePlaybackIfNeeded(
        at time: TimeInterval,
        reason: String
    ) {
        guard isUsingAV1SoftwarePlayback else { return }
        seekAV1SoftwarePlayback(to: time, exact: false)
        guard !isPlaying else { return }
        requestAV1SoftwarePreviewThumbnail(at: time, reason: reason)
    }

    func requestAV1SoftwarePreviewThumbnail(
        at time: TimeInterval,
        reason: String,
        force: Bool = false
    ) {
        guard isUsingAV1SoftwarePlayback,
              !isPlaying,
              let sourceURL = selectedVideoURL else {
            return
        }

        let milliseconds = Int64((max(0, time) * 1000).rounded())
        let thumbnailWidth = Self.av1SoftwarePreviewThumbnailWidth
        if !force,
           av1SoftwarePreviewImage != nil,
           av1SoftwarePreviewMilliseconds == milliseconds {
            return
        }

        av1SoftwarePreviewTask?.cancel()
        let requestID = UUID()
        av1SoftwarePreviewRequestID = requestID
        av1SoftwarePreviewMilliseconds = milliseconds

        av1SoftwarePreviewTask = Task.detached(priority: .utility) { [weak self] in
            do {
                let media = try SwiftVLC.Media(url: sourceURL)
                let data = try await media.thumbnail(
                    at: .milliseconds(milliseconds),
                    width: thumbnailWidth,
                    height: 0,
                    crop: false,
                    seekMode: .precise,
                    timeout: .seconds(4)
                )
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self,
                          self.av1SoftwarePreviewRequestID == requestID,
                          self.selectedVideoURL == sourceURL,
                          let image = UIImage(data: data) else {
                        return
                    }
                    self.av1SoftwarePreviewImage = image
                    self.av1SoftwarePreviewTask = nil
                    self.logAutomation(
                        "av1_software_preview_thumbnail_ready",
                        fields: [
                            "target_ms": .int(Int(milliseconds)),
                            "reason": .string(reason)
                        ]
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self,
                          self.av1SoftwarePreviewRequestID == requestID else {
                        return
                    }
                    self.av1SoftwarePreviewTask = nil
                    self.logAutomation(
                        "av1_software_preview_thumbnail_failed",
                        fields: [
                            "target_ms": .int(Int(milliseconds)),
                            "reason": .string(reason),
                            "error": .string(String(describing: error))
                        ]
                    )
                }
            }
        }
    }
}
