import Foundation
import SwiftVLC
import UIKit

// MARK: - AV1 Software Playback
extension ContentViewModel {
    private static let av1SoftwarePreviewThumbnailWidth = 960
    private static let av1SoftwarePreviewThumbnailFallbackMilliseconds: Int64 = 100

    var isUsingAV1SoftwarePlayback: Bool {
        av1SoftwarePlaybackController.isActive
    }

    private func av1SoftwarePlaybackLogger() -> AV1SoftwarePlaybackLogHandler {
        let automationLogger = self.automationLogger
        return { event, fields in
            Task { @MainActor in
                automationLogger(event, fields)
            }
        }
    }

    func configureAV1SoftwarePlaybackIfNeeded(
        metadata: VideoFileMetadata,
        sourceName: String
    ) {
        clearAV1SoftwarePreviewThumbnail()
        av1SoftwarePlayer = av1SoftwarePlaybackController.configureIfNeeded(
            metadata: metadata,
            sourceURL: selectedVideoURL,
            sourceName: sourceName,
            currentTime: videoState.currentTime,
            isPlaying: isPlaying,
            log: av1SoftwarePlaybackLogger()
        )
        if !isPlaying, let url = av1SoftwarePlaybackController.localSourceURL ?? selectedVideoURL {
            av1SoftwarePreviewMedia = try? SwiftVLC.Media(url: url)
        }
        requestAV1SoftwarePreviewThumbnail(
            at: videoState.currentTime,
            reason: "media_open",
            force: true
        )
    }

    func clearAV1SoftwarePlayback() {
        clearAV1SoftwarePreviewThumbnail()
        av1SoftwarePreviewMedia = nil
        av1SoftwarePlayer = av1SoftwarePlaybackController.clear()
    }

    func syncAV1SoftwarePlayback(playing: Bool) {
        if playing {
            clearAV1SoftwarePreviewThumbnail()
            av1SoftwarePreviewMedia = nil
        }
        av1SoftwarePlayer = av1SoftwarePlaybackController.sync(
            playing: playing,
            log: av1SoftwarePlaybackLogger()
        )
    }

    func seekAV1SoftwarePlayback(
        to time: TimeInterval,
        exact: Bool,
        renderPausedFrame: Bool = false
    ) {
        clearAV1SoftwarePreviewThumbnail()
        av1SoftwarePlaybackController.seek(
            to: time,
            exact: exact,
            renderPausedFrame: renderPausedFrame,
            log: av1SoftwarePlaybackLogger()
        )
        if !isPlaying {
            requestAV1SoftwarePreviewThumbnail(at: time, reason: "seek_paused")
        }
    }

    func previewAV1SoftwarePlaybackIfNeeded(
        at time: TimeInterval,
        reason: String
    ) {
        guard isUsingAV1SoftwarePlayback else { return }
        seekAV1SoftwarePlayback(
            to: time,
            exact: true,
            renderPausedFrame: PlaybackSeekPolicy.shouldRenderPausedAV1PreviewFrame(
                isUsingAV1SoftwarePlayback: isUsingAV1SoftwarePlayback,
                isPlaying: isPlaying
            )
        )
    }

    func refreshPausedAV1FrameAfterLayoutChange() {
        guard isUsingAV1SoftwarePlayback, !isPlaying else { return }
        av1SoftwarePlaybackController.seek(
            to: videoState.currentTime,
            exact: true,
            renderPausedFrame: true,
            debounce: false,
            log: av1SoftwarePlaybackLogger()
        )
    }

    func clearAV1SoftwarePreviewThumbnail() {
        av1SoftwarePreviewTask?.cancel()
        av1SoftwarePreviewTask = nil
        av1SoftwarePreviewRequestID = nil
        av1SoftwarePreviewMilliseconds = nil
        av1SoftwarePreviewImage = nil
    }

    func requestAV1SoftwarePreviewThumbnail(
        at time: TimeInterval,
        reason: String,
        force: Bool = false
    ) {
        guard isUsingAV1SoftwarePlayback,
              !isPlaying,
              let sourceURL = selectedVideoURL else {
            clearAV1SoftwarePreviewThumbnail()
            av1SoftwarePreviewMedia = nil
            return
        }

        let milliseconds = Int64((max(0, time) * 1000).rounded())
        let candidateMilliseconds = Self.av1SoftwarePreviewThumbnailCandidateMilliseconds(
            requestedMilliseconds: milliseconds,
            fps: videoState.normalizedFPS,
            duration: videoState.durationFrameTime
        )
        let thumbnailWidth = Self.av1SoftwarePreviewThumbnailWidth
        if !force,
           av1SoftwarePreviewImage != nil,
           av1SoftwarePreviewMilliseconds == milliseconds {
            return
        }

        if av1SoftwarePreviewMedia == nil {
            let mediaURL = av1SoftwarePlaybackController.localSourceURL ?? sourceURL
            av1SoftwarePreviewMedia = try? SwiftVLC.Media(url: mediaURL)
        }

        av1SoftwarePreviewTask?.cancel()
        let requestID = UUID()
        av1SoftwarePreviewRequestID = requestID
        av1SoftwarePreviewMilliseconds = milliseconds

        let previewMedia = av1SoftwarePreviewMedia
        av1SoftwarePreviewTask = Task.detached(priority: .utility) { [weak self] in
            do {
                guard let previewMedia else {
                    throw NSError(domain: "Taption.AV1SoftwarePreviewThumbnail", code: -2, userInfo: [NSLocalizedDescriptionKey: "No cached AV1 media available."])
                }
                let result = try await Self.makeAV1SoftwarePreviewThumbnail(
                    media: previewMedia,
                    candidateMilliseconds: candidateMilliseconds,
                    width: thumbnailWidth
                )
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self,
                          self.av1SoftwarePreviewRequestID == requestID,
                          self.selectedVideoURL == sourceURL,
                          let image = UIImage(data: result.data) else {
                        return
                    }
                    self.av1SoftwarePreviewImage = image
                    self.av1SoftwarePreviewTask = nil
                    self.logAutomation(
                        "av1_software_preview_thumbnail_ready",
                        fields: [
                            "target_ms": .int(Int(milliseconds)),
                            "rendered_ms": .int(Int(result.milliseconds)),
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
                    self.av1SoftwarePreviewImage = nil // 실패했을 경우 오버레이를 지워 플레이어 캔버스를 보게 함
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



    static func av1SoftwarePreviewThumbnailCandidateMilliseconds(
        requestedMilliseconds: Int64,
        fps: Double,
        duration: TimeInterval
    ) -> [Int64] {
        let durationMilliseconds = Int64((max(0, duration) * 1000).rounded())
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let firstFrameMilliseconds = max(1, Int64((1000.0 / normalizedFPS).rounded()))
        var rawCandidates = [
            max(0, requestedMilliseconds),
            max(0, requestedMilliseconds + firstFrameMilliseconds)
        ]
        if requestedMilliseconds <= Self.av1SoftwarePreviewThumbnailFallbackMilliseconds {
            rawCandidates.append(Self.av1SoftwarePreviewThumbnailFallbackMilliseconds)
        }

        var seen = Set<Int64>()
        return rawCandidates.compactMap { candidate in
            let clamped = durationMilliseconds > 0 ? min(candidate, durationMilliseconds) : candidate
            guard seen.insert(clamped).inserted else { return nil }
            return clamped
        }
    }

    private static func makeAV1SoftwarePreviewThumbnail(
        media: SwiftVLC.Media,
        candidateMilliseconds: [Int64],
        width: Int
    ) async throws -> (data: Data, milliseconds: Int64) {
        var lastError: Error?
        for milliseconds in candidateMilliseconds {
            do {
                let data = try await media.thumbnail(
                    at: .milliseconds(milliseconds),
                    width: width,
                    height: 0,
                    crop: false,
                    seekMode: .precise,
                    timeout: .seconds(4)
                )
                return (data, milliseconds)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? NSError(
            domain: "Taption.AV1SoftwarePreviewThumbnail",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "No AV1 preview thumbnail candidates were available."]
        )
    }
}
