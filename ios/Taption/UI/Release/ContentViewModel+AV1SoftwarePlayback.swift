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
        clearAV1SoftwarePreviewThumbnail()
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
        seekAV1SoftwarePlayback(
            to: time,
            exact: true,
            renderPausedFrame: PlaybackSeekPolicy.shouldRenderPausedAV1PreviewFrame(
                isUsingAV1SoftwarePlayback: isUsingAV1SoftwarePlayback,
                isPlaying: isPlaying
            )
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

        av1SoftwarePreviewTask?.cancel()
        let requestID = UUID()
        av1SoftwarePreviewRequestID = requestID
        av1SoftwarePreviewMilliseconds = milliseconds

        av1SoftwarePreviewTask = Task.detached(priority: .utility) { [weak self] in
            do {
                let result = try await Self.makeAV1SoftwarePreviewThumbnail(
                    sourceURL: sourceURL,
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
