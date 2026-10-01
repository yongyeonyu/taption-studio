import AVFoundation
import Foundation
import UIKit

/// Owner (build 670): the Home recent-project thumbnail must show the edit
/// point (1) after a cold start, when Photos-backed media is not restored
/// until the project is opened, and (2) after leaving the editor WITHOUT an
/// explicit save — a playhead move is deliberately not an edit
/// (`hasAutosaveEligibleEditChanges` excludes it), so no durable save runs and
/// the sidecar's `last_playhead_frame` stays stale.
///
/// Fix: at every durability-adjacent moment (explicit/auto save, editor exit,
/// app background) capture the current edit-point frame as a small JPEG and
/// commit it via `HomeProjectPosterStore` into `<name>.assets/`. This writes
/// ONLY the poster pair — never project content — so exiting without saving
/// keeps its meaning. Capture is fire-and-forget on a background-priority
/// task; the exit path is never delayed and the main actor only snapshots a
/// few values.
extension ContentViewModel {
    /// Bounded poster decode size: covers the Home row (66x38pt) and the
    /// project browser card (96x54pt) at 3x. A JPEG at this size is a few tens
    /// of KB.
    nonisolated static let homePosterCaptureSize = CGSize(width: 288, height: 162)

    /// Snapshots the current edit point and schedules the poster commit.
    /// Main-actor cost: reading four properties and spawning a task. Skips
    /// (with a log) when there is no saved project bundle to attach the poster
    /// to — a raw media session persists no sidecar by owner decision.
    func scheduleHomePosterCapture(reason: String) {
        guard !previewMode, !isBatchCaptionQueueWorker else { return }
        guard let projectURL = loadedAISSProjectURL,
              projectURL.pathExtension.lowercased() == "fcpxml" else {
            logAutomation(
                "home_poster_capture_skipped",
                fields: [
                    "reason": .string(reason),
                    "status": .string("no_project_bundle")
                ]
            )
            return
        }
        guard let asset = player?.currentItem?.asset else {
            logAutomation(
                "home_poster_capture_skipped",
                fields: [
                    "reason": .string(reason),
                    "status": .string("no_playback_asset")
                ]
            )
            return
        }
        let frame = max(0, videoState.currentFrame)
        let fps = videoState.normalizedFPS
        let projectPath = projectURL.standardizedFileURL.path
        // The task retains the asset, so the editor teardown that follows an
        // exit (player cleared, session state reset) cannot pull the media out
        // from under the in-flight decode.
        Task(priority: .utility) {
            await Self.captureAndCommitHomePoster(
                asset: asset,
                frame: frame,
                fps: fps,
                projectPath: projectPath,
                reason: reason
            )
        }
    }

    /// Decodes the edit-point frame, encodes the JPEG and commits the poster
    /// pair. `nonisolated` so every expensive step runs off the main actor.
    nonisolated static func captureAndCommitHomePoster(
        asset: AVAsset,
        frame: Int,
        fps: Double,
        projectPath: String,
        reason: String
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        guard let jpegData = await generateHomePosterJPEG(
            asset: asset,
            frame: frame,
            fps: fps
        ) else {
            AutomationLogger.shared.log(
                "home_poster_capture_failed",
                fields: [
                    "reason": .string(reason),
                    "project_filename": .string(
                        AutomationLogger.pathTail(URL(fileURLWithPath: projectPath))
                    ),
                    "frame": .int(frame),
                    "status": .string("frame_decode_failed")
                ]
            )
            return
        }
        do {
            try HomeProjectPosterStore.writePoster(
                jpegData: jpegData,
                frame: frame,
                forProjectAt: projectPath
            )
        } catch {
            AutomationLogger.shared.log(
                "home_poster_capture_failed",
                fields: [
                    "reason": .string(reason),
                    "project_filename": .string(
                        AutomationLogger.pathTail(URL(fileURLWithPath: projectPath))
                    ),
                    "frame": .int(frame),
                    "status": .string("write_failed"),
                    "error": .string(error.localizedDescription)
                ]
            )
            return
        }
        // A poster committed on exit changes the resolved row value while the
        // recent entry's id (the metadata cache key) stays the same — drop the
        // cache and nudge any already-visible Home rows.
        HomeRecentProjectMetadataResolver.invalidateCachedMetadata()
        let elapsedMS = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1_000
        AutomationLogger.shared.log(
            "home_poster_captured",
            fields: [
                "reason": .string(reason),
                "project_filename": .string(
                    AutomationLogger.pathTail(URL(fileURLWithPath: projectPath))
                ),
                "frame": .int(frame),
                "jpeg_bytes": .int(jpegData.count),
                "elapsed_ms": .double(elapsedMS),
                "status": .string("ok")
            ]
        )
        await MainActor.run {
            NotificationCenter.default.post(
                name: HomeProjectPosterStore.posterUpdatedNotification,
                object: nil,
                userInfo: [HomeProjectPosterStore.projectPathUserInfoKey: projectPath]
            )
        }
    }

    /// Exact-frame decode of the edit point at the bounded poster size. The
    /// first attempt uses zero tolerance — the poster must show the edit-point
    /// SCENE, and a nearby keyframe a second away routinely does not — with a
    /// tolerant retry so a decoder that cannot seek exactly still yields a
    /// nearby poster instead of nothing.
    nonisolated static func generateHomePosterJPEG(
        asset: AVAsset,
        frame: Int,
        fps: Double
    ) async -> Data? {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let requestedSeconds = FrameTimeQuantizer.time(
            for: max(0, frame),
            fps: normalizedFPS
        )
        let duration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? requestedSeconds
        let latestUsableTime = max(0, duration - (1.0 / 600.0))
        let time = FrameTimeQuantizer.cmTime(
            seconds: min(max(0, requestedSeconds), latestUsableTime),
            preferredTimescale: 600
        )

        for tolerance in [CMTime.zero, FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)] {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = homePosterCaptureSize
            generator.requestedTimeToleranceBefore = tolerance
            generator.requestedTimeToleranceAfter = tolerance
            if let cgImage = try? await generator.image(at: time).image,
               let jpegData = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.72) {
                return jpegData
            }
        }
        return nil
    }
}
