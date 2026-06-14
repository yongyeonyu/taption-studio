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
        requestAV1SoftwarePreviewThumbnail(
            at: videoState.currentTime,
            reason: "media_open",
            force: true
        )
    }

    func clearAV1SoftwarePlayback() {
        clearAV1SoftwarePreviewThumbnail()
        av1SoftwarePlayer = av1SoftwarePlaybackController.clear()
    }

    func syncAV1SoftwarePlayback(playing: Bool) {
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
        return // Discarded as requested to trust native SwiftVLC frame stepping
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
        sourceURL: URL,
        candidateMilliseconds: [Int64],
        width: Int
    ) async throws -> (data: Data, milliseconds: Int64) {
        var lastError: Error?
        for milliseconds in candidateMilliseconds {
            do {
                let media = try SwiftVLC.Media(url: sourceURL)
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
