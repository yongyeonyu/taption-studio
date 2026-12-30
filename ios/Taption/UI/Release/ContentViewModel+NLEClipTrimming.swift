import FinalierDecorKit
import TaptionCoreEngine
import AVFoundation
import Combine
import Foundation

nonisolated struct NLEClipTrimLivePreviewRequest: Equatable, Sendable {
    let sequence: UUID
    let clipID: String
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let boundaryFrame: Int
}

nonisolated enum NLEClipTrimLivePreviewEvent: Equatable, Sendable {
    case began(clipID: String, sequence: UUID)
    case changed(NLEClipTrimLivePreviewRequest)
    case ended(sequence: UUID, committed: Bool)
}

/// Leaf-owned transient presentation for one clip-trim gesture. It contains a
/// bounded source-waveform sample rather than a rebuilt timeline waveform, so
/// every move callback is O(1) source mapping plus at most 256 peak reads.
nonisolated struct NLEClipTrimLivePreviewPresentation: Equatable, Sendable {
    let sequence: UUID
    let clipID: String
    let sourceID: String
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let boundaryFrame: Int
    let previewTimelineFrame: Int
    let sourcePreviewFrame: Int
    let changedTimelineRange: Range<Int>
    let revealsSourceWaveform: Bool
    let sampledSourcePeaks: [Float]
}

/// Dedicated leaf store for the high-rate trim overlay. Keeping it separate
/// from `WaveformPresentationStore` prevents every drag sample from rebuilding
/// the complete waveform/ruler/clip-strip view hierarchy.
@MainActor
final class NLEClipTrimLivePreviewStore: ObservableObject {
    @Published private(set) var presentation:
        NLEClipTrimLivePreviewPresentation?

    func replace(_ value: NLEClipTrimLivePreviewPresentation?) {
        guard presentation != value else { return }
        presentation = value
    }
}

nonisolated enum NLEClipTrimLivePreviewPolicy {
    static let maximumSampledPeakCount = 256

    static func presentation(
        request: NLEClipTrimLivePreviewRequest,
        clip: AISSProjectMappedClip,
        timelineFPS: Double,
        sourceID: String,
        sourceDomain: NLEWaveformSourcePeakDomain?
    ) -> NLEClipTrimLivePreviewPresentation? {
        let originalBoundary = request.edge == .leading
            ? clip.timelineStartFrame
            : clip.timelineEndFrame
        guard request.boundaryFrame != originalBoundary else { return nil }

        let candidateStart = request.edge == .leading
            ? request.boundaryFrame
            : clip.timelineStartFrame
        let candidateEnd = request.edge == .trailing
            ? request.boundaryFrame
            : clip.timelineEndFrame
        guard candidateEnd > candidateStart else { return nil }

        let changedStart = min(originalBoundary, request.boundaryFrame)
        let changedEnd = max(originalBoundary, request.boundaryFrame)
        guard changedEnd > changedStart else { return nil }
        let revealsSourceWaveform: Bool
        switch request.edge {
        case .leading:
            revealsSourceWaveform = request.boundaryFrame < originalBoundary
        case .trailing:
            revealsSourceWaveform = request.boundaryFrame > originalBoundary
        }

        let timelineRate = FrameTimeQuantizer.rate(for: timelineFPS)
        let previewTimelineFrame = request.edge == .leading
            ? candidateStart
            : max(candidateStart, candidateEnd - 1)
        let unclampedSourcePreviewFrame = ContentViewModel.sourceFrame(
            forTimelineFrame: previewTimelineFrame,
            clip: clip,
            timelineRate: timelineRate
        )
        let sourcePreviewFrame = min(
            max(0, unclampedSourcePreviewFrame),
            max(0, clip.sourceMediaFrameCount - 1)
        )

        let sampledPeaks: [Float]
        if revealsSourceWaveform, let sourceDomain {
            let sourceRangeStart = ContentViewModel.sourceFrame(
                forTimelineFrame: changedStart,
                clip: clip,
                timelineRate: timelineRate
            )
            let sourceRangeEnd = ContentViewModel.sourceFrame(
                forTimelineFrame: changedEnd,
                clip: clip,
                timelineRate: timelineRate
            )
            sampledPeaks = sampledSourcePeaks(
                domain: sourceDomain,
                sourceFrameRange: min(sourceRangeStart, sourceRangeEnd)..<max(
                    sourceRangeStart,
                    sourceRangeEnd
                ),
                sourceFPS: clip.fps
            )
        } else {
            sampledPeaks = []
        }

        return NLEClipTrimLivePreviewPresentation(
            sequence: request.sequence,
            clipID: request.clipID,
            sourceID: sourceID,
            edge: request.edge,
            boundaryFrame: request.boundaryFrame,
            previewTimelineFrame: previewTimelineFrame,
            sourcePreviewFrame: sourcePreviewFrame,
            changedTimelineRange: changedStart..<changedEnd,
            revealsSourceWaveform: revealsSourceWaveform,
            sampledSourcePeaks: sampledPeaks
        )
    }

    static func sampledSourcePeaks(
        domain: NLEWaveformSourcePeakDomain,
        sourceFrameRange: Range<Int>,
        sourceFPS: Double
    ) -> [Float] {
        guard !sourceFrameRange.isEmpty else { return [] }
        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let lowerSeconds = Double(max(0, sourceFrameRange.lowerBound)) / fps
        let upperSeconds = Double(max(0, sourceFrameRange.upperBound)) / fps
        let lowerPeak = max(
            0,
            Int(floor(lowerSeconds * Double(domain.pointsPerSecond)))
        )
        let upperPeak = max(
            lowerPeak,
            Int(ceil(upperSeconds * Double(domain.pointsPerSecond)))
        )
        guard let slice = domain.slice(lowerPeak..<upperPeak), !slice.isEmpty else {
            return []
        }
        let bucketSize = max(
            1,
            Int(ceil(Double(slice.count) / Double(maximumSampledPeakCount)))
        )
        var result: [Float] = []
        result.reserveCapacity(min(maximumSampledPeakCount, slice.count))
        var bucketStart = slice.startIndex
        while bucketStart < slice.endIndex {
            let bucketEnd = min(slice.endIndex, bucketStart + bucketSize)
            var maximum: Float = 0
            var index = bucketStart
            while index < bucketEnd {
                maximum = max(maximum, abs(slice[index]))
                index += 1
            }
            result.append(maximum)
            bucketStart = bucketEnd
        }
        return result
    }
}

extension ContentViewModel {
    func handleNLEClipTrimLivePreviewEvent(
        _ event: NLEClipTrimLivePreviewEvent
    ) {
        switch event {
        case .began(let clipID, let sequence):
            beginNLEClipTrimLivePreview(clipID: clipID, sequence: sequence)
        case .changed(let request):
            updateNLEClipTrimLivePreview(request)
        case .ended(let sequence, let committed):
            finishNLEClipTrimLivePreview(
                sequence: sequence,
                committed: committed
            )
        }
    }

    private func beginNLEClipTrimLivePreview(
        clipID: String,
        sequence: UUID
    ) {
        if nleClipTrimPreviewSequence == sequence { return }
        cancelNLEClipTrimLivePreview(reason: "superseded_begin")
        guard let clip = nleTimelineDrawnClips.first(where: { $0.id == clipID })
            ?? nleTimelineClips.first(where: { $0.id == clipID }) else {
            return
        }
        let asset = nleSeekOptimizedPreviewAssetByClipID[clipID]
            ?? nleRuntimeAssetByClipID[clipID]
            ?? fileBackedRuntimeAsset(for: clip)
        guard let asset else {
            logAutomation(
                "nle_clip_trim_live_preview_began",
                fields: [
                    "clip_id": .string(clipID),
                    "preview_generation": .string(sequence.uuidString),
                    "composition_generation": .int(nleMultisourceCompositionGeneration),
                    "status": .string("source_asset_unavailable")
                ]
            )
            return
        }
        let previewPlayer = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        previewPlayer.actionAtItemEnd = .pause
        previewPlayer.automaticallyWaitsToMinimizeStalling = false
        previewPlayer.isMuted = true
        previewPlayer.pause()
        nleClipTrimPreviewRestorationPlayer = player
        nleClipTrimPreviewPlayer = previewPlayer
        nleClipTrimPreviewSequence = sequence
        nleClipTrimPreviewClipID = clipID
        // The gesture reports a visual boundary, including retained trims.
        // Anchor source sampling on that same edge rather than compact time.
        let clock = nleTrimClock
        nleClipTrimPreviewClip = clock.isIdentity ? clip : NLETimelineDisplay.rebuilt(
            clip, start: clock.visual(clip.timelineStartFrame),
            end: clock.visual(clip.timelineEndFrame, end: true),
            order: clip.order, fps: nleTimelinePrimaryFPS
        )
        nleClipTrimPreviewSourceDomain = nleWaveformSourceKey(for: clip).flatMap {
            nleWaveformSourcePeakStore.domain(for: $0)
        }
        nleClipTrimPreviewLastBoundaryFrame = nil
        nleClipTrimPreviewLastSourceFrame = nil
        nleClipTrimPreviewPendingCompositionGeneration = nil
        nleClipTrimPreviewSeekSerial = 0
        logAutomation(
            "nle_clip_trim_live_preview_began",
            fields: [
                "clip_id": .string(clipID),
                "source_id": .string(clip.sourceInstanceID),
                "preview_generation": .string(sequence.uuidString),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "uses_seek_preview_asset": .bool(
                    nleSeekOptimizedPreviewAssetByClipID[clipID] != nil
                ),
                "status": .string("prepared")
            ]
        )
    }

    private func updateNLEClipTrimLivePreview(
        _ request: NLEClipTrimLivePreviewRequest
    ) {
        let callbackStartedAt = ProcessInfo.processInfo.systemUptime
        if nleClipTrimPreviewSequence != request.sequence
            || nleClipTrimPreviewClipID != request.clipID {
            beginNLEClipTrimLivePreview(
                clipID: request.clipID,
                sequence: request.sequence
            )
        }
        guard nleClipTrimPreviewSequence == request.sequence,
              nleClipTrimPreviewClipID == request.clipID,
              let previewPlayer = nleClipTrimPreviewPlayer,
              let clip = nleClipTrimPreviewClip else {
            return
        }
        guard nleClipTrimPreviewLastBoundaryFrame != request.boundaryFrame else {
            return
        }
        guard let presentation = NLEClipTrimLivePreviewPolicy.presentation(
            request: request,
            clip: clip,
            timelineFPS: nleTimelinePrimaryFPS,
            sourceID: clip.sourceInstanceID,
            sourceDomain: nleClipTrimPreviewSourceDomain
        ) else {
            nleClipTrimPreviewLastBoundaryFrame = request.boundaryFrame
            nleClipTrimPreviewLastSourceFrame = nil
            nleClipTrimLivePreviewStore.replace(nil)
            return
        }
        nleClipTrimPreviewLastBoundaryFrame = request.boundaryFrame

        // The source player is prepared on touch-down and published once on the
        // first real drag sample. Subsequent samples only enqueue an exact seek;
        // no root SwiftUI state or AVComposition is rebuilt at gesture rate.
        if player !== previewPlayer {
            player = previewPlayer
        }
        if nleClipTrimPreviewLastSourceFrame != presentation.sourcePreviewFrame {
            nleClipTrimPreviewLastSourceFrame = presentation.sourcePreviewFrame
            nleClipTrimPreviewSeekSerial = nleClipTrimPreviewSeekSerial == Int.max
                ? 1
                : nleClipTrimPreviewSeekSerial + 1
            let seekSerial = nleClipTrimPreviewSeekSerial
            let sourceTime = FrameClockSync.cmTime(
                for: presentation.sourcePreviewFrame,
                fps: clip.fps
            )
            previewPlayer.seek(
                to: sourceTime,
                toleranceBefore: .zero,
                toleranceAfter: .zero
            ) { [weak self, weak previewPlayer] finished in
                Task { @MainActor in
                    guard let self,
                          let previewPlayer,
                          self.nleClipTrimPreviewSequence == request.sequence,
                          self.nleClipTrimPreviewSeekSerial == seekSerial,
                          self.nleClipTrimPreviewPlayer === previewPlayer else {
                        return
                    }
                    self.logAutomation(
                        "nle_clip_trim_live_preview_seek_settled",
                        fields: [
                            "clip_id": .string(request.clipID),
                            "source_id": .string(presentation.sourceID),
                            "project_frame": .int(presentation.previewTimelineFrame),
                            "source_frame": .int(presentation.sourcePreviewFrame),
                            "preview_generation": .string(request.sequence.uuidString),
                            "composition_generation": .int(self.nleMultisourceCompositionGeneration),
                            "seek_serial": .int(seekSerial),
                            "status": .string(finished ? "settled" : "superseded")
                        ]
                    )
                }
            }
        }
        nleClipTrimLivePreviewStore.replace(presentation)

        if NLEClipTrimDiagnosticsPolicy.isEnabled() {
            logAutomation(
                "nle_clip_trim_live_preview_changed",
                fields: [
                    "clip_id": .string(request.clipID),
                    "source_id": .string(presentation.sourceID),
                    "project_frame": .int(presentation.previewTimelineFrame),
                    "source_frame": .int(presentation.sourcePreviewFrame),
                    "preview_generation": .string(request.sequence.uuidString),
                    "composition_generation": .int(nleMultisourceCompositionGeneration),
                    "waveform_peak_count": .int(presentation.sampledSourcePeaks.count),
                    "callback_elapsed_ms": .double(
                        max(
                            0,
                            (ProcessInfo.processInfo.systemUptime - callbackStartedAt)
                                * 1_000
                        )
                    ),
                    "status": .string("published")
                ]
            )
        }
    }

    private func finishNLEClipTrimLivePreview(
        sequence: UUID,
        committed: Bool
    ) {
        guard nleClipTrimPreviewSequence == sequence else { return }
        if committed {
            // `adjustSelectedNLEClip` schedules (and increments) the committed
            // composition generation before the strip emits this terminal.
            // Keep the final source frame/waveform visible until that exact
            // generation replaces the player; otherwise the old composition
            // flashes for the complete 250-300ms rebuild window.
            guard nleMultisourceCompositionTask != nil,
                  nleMultisourceCompositionInFlightRequest?.generation
                    == nleMultisourceCompositionGeneration else {
                cancelNLEClipTrimLivePreview(
                    reason: "committed_composition_not_scheduled"
                )
                return
            }
            nleClipTrimPreviewPendingCompositionGeneration =
                nleMultisourceCompositionGeneration
            logAutomation(
                "nle_clip_trim_live_preview_ended",
                fields: [
                    "clip_id": .string(nleClipTrimPreviewClipID ?? ""),
                    "preview_generation": .string(sequence.uuidString),
                    "composition_generation": .int(nleMultisourceCompositionGeneration),
                    "status": .string("awaiting_committed_composition")
                ]
            )
            return
        }
        cancelNLEClipTrimLivePreview(reason: "cancelled_or_no_effect")
    }

    func failNLEClipTrimLivePreviewIfNeeded(
        compositionGeneration: Int
    ) {
        guard nleClipTrimPreviewPendingCompositionGeneration
                == compositionGeneration else {
            return
        }
        clearNLEClipTrimLivePreviewState(
            restoringPreviousPlayer: true,
            reason: "committed_composition_failed"
        )
    }

    func settleNLEClipTrimLivePreviewIfNeeded(
        compositionGeneration: Int,
        seekCompleted: Bool
    ) {
        guard nleClipTrimPreviewPendingCompositionGeneration
                == compositionGeneration else {
            return
        }
        guard seekCompleted else {
            logAutomation(
                "nle_clip_trim_live_preview_handoff_deferred",
                fields: [
                    "clip_id": .string(nleClipTrimPreviewClipID ?? ""),
                    "composition_generation": .int(compositionGeneration),
                    "reason": .string("exact_seek_incomplete")
                ]
            )
            // This completion fires once per composition apply. An incomplete
            // seek means a newer seek superseded it on the committed
            // composition, so nothing would ever clear the preview later:
            // hand off now instead of leaving the live preview on screen.
            clearNLEClipTrimLivePreviewState(
                restoringPreviousPlayer: false,
                reason: "committed_composition_seek_superseded"
            )
            return
        }
        clearNLEClipTrimLivePreviewState(
            restoringPreviousPlayer: false,
            reason: "committed_composition_seek_settled"
        )
    }

    func cancelNLEClipTrimLivePreview(reason: String) {
        guard nleClipTrimPreviewSequence != nil
                || nleClipTrimLivePreviewStore.presentation != nil else {
            return
        }
        clearNLEClipTrimLivePreviewState(
            restoringPreviousPlayer: true,
            reason: reason
        )
    }

    private func clearNLEClipTrimLivePreviewState(
        restoringPreviousPlayer: Bool,
        reason: String
    ) {
        let sequence = nleClipTrimPreviewSequence
        let clipID = nleClipTrimPreviewClipID
        if restoringPreviousPlayer,
           let previewPlayer = nleClipTrimPreviewPlayer,
           player === previewPlayer {
            player = nleClipTrimPreviewRestorationPlayer
        } else if !restoringPreviousPlayer,
                  let compositionPlayer =
                    nleClipTrimPreviewPendingCompositionPlayer {
            player = compositionPlayer
        }
        nleClipTrimPreviewPlayer?.pause()
        nleClipTrimPreviewPlayer = nil
        nleClipTrimPreviewRestorationPlayer = nil
        nleClipTrimPreviewPendingCompositionPlayer = nil
        nleClipTrimPreviewSequence = nil
        nleClipTrimPreviewClipID = nil
        nleClipTrimPreviewClip = nil
        nleClipTrimPreviewSourceDomain = nil
        nleClipTrimPreviewLastBoundaryFrame = nil
        nleClipTrimPreviewLastSourceFrame = nil
        nleClipTrimPreviewPendingCompositionGeneration = nil
        nleClipTrimPreviewSeekSerial = 0
        nleClipTrimLivePreviewStore.replace(nil)
        logAutomation(
            "nle_clip_trim_live_preview_cleared",
            fields: [
                "clip_id": .string(clipID ?? ""),
                "preview_generation": .string(sequence?.uuidString ?? ""),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "reason": .string(reason),
                "status": .string("cleared")
            ]
        )
    }

    private struct NLEClipBoundarySnapResolution {
        let frameDelta: Int
        let snapFrame: Int?
        let snapKind: String?

        var didSnap: Bool {
            snapFrame != nil
        }
    }

    @discardableResult
    func adjustSelectedNLEClip(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int = 1,
        retainingTrimmedFootage: Bool = false
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        // Commit-phase marks (owner 2026-07-25, 538 log: `clip_trim_commit`
        // 24.8–28.5 ms as one opaque scope): each synchronous stage of the
        // commit stamps its elapsed time into `nle_clip_adjusted`, so the next
        // device log names the heavy stage instead of one lump sum. A commit
        // runs once per gesture; the marks are a handful of uptime reads.
        func phaseElapsedMS(since start: TimeInterval, until end: TimeInterval) -> Double {
            (max(0, end - start) * 100_000).rounded() / 100
        }
        let selectedClip = selectedNLEClipID.flatMap { selectedID in
            nleTimelineClips.first(where: { $0.id == selectedID })
        }
        let selectedAvailability = selectedNLEClipID.flatMap { selectedID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: selectedID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let snapResolution: NLEClipBoundarySnapResolution
        if let selectedClip, let selectedAvailability {
            snapResolution = resolvedNLEClipBoundarySnap(
                clip: selectedClip,
                availability: selectedAvailability,
                edge: edge,
                direction: direction,
                requestedFrameDelta: frameDelta,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            snapResolution = NLEClipBoundarySnapResolution(
                frameDelta: frameDelta,
                snapFrame: nil,
                snapKind: nil
            )
        }
        let snapResolvedAt = ProcessInfo.processInfo.systemUptime

        let modelApplyOutcome = selectedNLEClipID.map { selectedID in
            NLESingleVideoTrackEditor.apply(
                .trim(
                    clipID: selectedID,
                    edge: edge,
                    direction: direction,
                    frameDelta: snapResolution.frameDelta,
                    minimumFrameCount: minimumFrameCount
                ),
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                retainingTrimmedFootage: retainingTrimmedFootage
            )
        }
        let modelAppliedAt = ProcessInfo.processInfo.systemUptime
        guard selectedNLEClipID != nil,
              case let .success(.trimmed(result)) = modelApplyOutcome else {
            logAutomation(
                "nle_clip_adjustment_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "edge": .string("\(edge)"),
                    "direction": .string("\(direction)"),
                    "frame_delta": .int(frameDelta),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let decorClipsBefore = decor.document.items.isEmpty ? [] : nleTimelineDrawnClips
        let previousSubtitles = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        let omittedBefore = retainingTrimmedFootage ? nleTrimClock.omittedCount : 0
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let runtimeReconciledAt = ProcessInfo.processInfo.systemUptime
        let previousSelectedClipIndex = previousClips.firstIndex {
            $0.id == result.clipID
        }
        let previousFollowingClip = previousSelectedClipIndex.flatMap { selectedIndex in
            let followingIndex = previousClips.index(after: selectedIndex)
            return followingIndex < previousClips.endIndex
                ? previousClips[followingIndex]
                : nil
        }
        let updatedSelectedClip = result.clips.first { $0.id == result.clipID }
        let updatedFollowingClip = previousFollowingClip.flatMap { followingClip in
            result.clips.first { $0.id == followingClip.id }
        }
        let selectedToFollowingGapFrames = updatedSelectedClip.flatMap { selectedClip in
            updatedFollowingClip.map { followingClip in
                followingClip.timelineStartFrame - selectedClip.timelineEndFrame
            }
        }
        let followingClipShiftedFrameDelta = previousFollowingClip.flatMap { previousFollowingClip in
            updatedFollowingClip.map { followingClip in
                previousFollowingClip.timelineStartFrame - followingClip.timelineStartFrame
            }
        }
        let subtitleCountBeforeTrimSync = subtitles.count
        // A retained trim only changes visibility. Its stored captions and
        // speech marks must survive a restore, even after saving and reopening.
        let changesVisibility = retainingTrimmedFootage && omittedBefore != nleTrimClock.omittedCount
        let sourceRemappedSubtitles = changesVisibility ? previousSubtitles : NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: previousSubtitles,
            fps: nleTimelinePrimaryFPS
        )
        let subtitleSync: NLEClipBoundarySubtitleSync.Result
        if !changesVisibility, direction == .lengthen,
           let selectedClip,
           let updatedSelectedClip {
            subtitleSync = NLEClipBoundarySubtitleSync.applying(
                previousClip: selectedClip,
                updatedClip: updatedSelectedClip,
                edge: edge,
                subtitles: sourceRemappedSubtitles,
                fps: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            subtitleSync = NLEClipBoundarySubtitleSync.Result(
                subtitles: sourceRemappedSubtitles,
                outcome: .unchanged
            )
        }
        subtitles = subtitleSync.subtitles
        // Shortening reprojects the selected source slice and every following
        // clip shifted by the same ripple delta. Lengthening may additionally
        // grow the one subtitle that already touched the revealed source
        // boundary.
        recordSourceSubtitleClipBoundarySyncDeformation(
            outcome: subtitleSync.outcome,
            adjustedSubtitles: subtitleSync.subtitles,
            updatedClip: updatedSelectedClip,
            edge: edge
        )
        let removedSubtitleCount = max(
            0,
            previousSubtitles.lazy.filter { !$0.isGap }.count
                - subtitleSync.subtitles.lazy.filter { !$0.isGap }.count
        )
        let previousSubtitlesByID = Dictionary(
            previousSubtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let shiftedSubtitleCount = subtitleSync.subtitles.reduce(into: 0) { count, subtitle in
            guard let previous = previousSubtitlesByID[subtitle.id] else {
                count += 1
                return
            }
            if previous.start != subtitle.start || previous.end != subtitle.end {
                count += 1
            }
        }
        let subtitleSyncOutcome: String
        if direction == .shorten {
            subtitleSyncOutcome = "source_remap"
        } else {
            switch subtitleSync.outcome {
            case .unchanged:
                subtitleSyncOutcome = "unchanged"
            case .adjusted:
                subtitleSyncOutcome = "adjusted"
            case .deleted:
                subtitleSyncOutcome = "deleted"
            }
        }
        let speechRangeRemap = changesVisibility
            ? (ranges: waveformSpeechRanges, removedSpeechRangeCount: 0, shiftedSpeechRangeCount: 0)
            : applyNLETimelineSpeechRangeRemap(
                previousClips: previousClips,
                updatedClips: result.clips
            )
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        logNLESubtitleMutation(
            reason: "clip_trim_sync",
            before: subtitleCountBeforeTrimSync
        )
        let subtitleSyncedAt = ProcessInfo.processInfo.systemUptime
        self.selectedNLEClipID = result.clipID
        // Pass the pre-trim subtitles so undo restores them (the default would
        // capture the already-recomputed value, losing the subtitle change).
        // This one call also re-projects source subtitles and refreshes every
        // unsaved-changes axis (including the NLE axis) via
        // `refreshSubtitleUnsavedChanges()`, so no separate refresh follows.
        let decorEdit = changesVisibility ? nil : decorTrimEdit(
            clipID: result.clipID, before: decorClipsBefore, leading: edge == .leading)
        registerNLETimelineEdit(
            before: editSnapshotBefore, beforeSubtitles: previousSubtitles, decorTimeEdit: decorEdit,
            linkedEdit: changesVisibility ? .trim(result.clipID) : nil)
        let undoRegisteredAt = ProcessInfo.processInfo.systemUptime
        let focusedFrame = drawnNLEFocusFrame(
            withinStoredStart: result.timelineStartFrame,
            storedEnd: result.timelineEndFrame
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if changesVisibility { publishCurrentCommittedSubtitlePresentationForDrawnTimelineChange() }
        let presentationRefreshedAt = ProcessInfo.processInfo.systemUptime
        // The live source player is already parked on the candidate source
        // frame. Seeking it with a project-timeline frame would show unrelated
        // source media during the 250-300ms composition rebuild window.
        if player !== nleClipTrimPreviewPlayer {
            seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        }
        let seekIssuedAt = ProcessInfo.processInfo.systemUptime
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_adjust",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        let rebuildScheduledAt = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "nle_clip_adjusted",
            fields: [
                "commit_snap_resolve_elapsed_ms": .double(
                    phaseElapsedMS(since: operationStartedAt, until: snapResolvedAt)
                ),
                "commit_model_apply_elapsed_ms": .double(
                    phaseElapsedMS(since: snapResolvedAt, until: modelAppliedAt)
                ),
                "commit_runtime_reconcile_elapsed_ms": .double(
                    phaseElapsedMS(since: modelAppliedAt, until: runtimeReconciledAt)
                ),
                "commit_subtitle_sync_elapsed_ms": .double(
                    phaseElapsedMS(since: runtimeReconciledAt, until: subtitleSyncedAt)
                ),
                "commit_undo_reproject_elapsed_ms": .double(
                    phaseElapsedMS(since: subtitleSyncedAt, until: undoRegisteredAt)
                ),
                "commit_presentation_refresh_elapsed_ms": .double(
                    phaseElapsedMS(since: undoRegisteredAt, until: presentationRefreshedAt)
                ),
                "commit_seek_elapsed_ms": .double(
                    phaseElapsedMS(since: presentationRefreshedAt, until: seekIssuedAt)
                ),
                "commit_player_rebuild_schedule_elapsed_ms": .double(
                    phaseElapsedMS(since: seekIssuedAt, until: rebuildScheduledAt)
                ),
                "clip_id": .string(result.clipID),
                "edge": .string("\(result.edge)"),
                "direction": .string("\(result.direction)"),
                "requested_frame_delta": .int(frameDelta),
                "applied_frame_delta": .int(result.appliedFrameDelta),
                "clip_boundary_snapped": .bool(snapResolution.didSnap),
                "clip_boundary_snap_frame": .int(snapResolution.snapFrame ?? -1),
                "clip_boundary_snap_kind": .string(snapResolution.snapKind ?? ""),
                "subtitle_boundary_sync_outcome": .string(subtitleSyncOutcome),
                "deleted_subtitle_count": .int(removedSubtitleCount),
                "shifted_subtitle_count": .int(shiftedSubtitleCount),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "following_clip_id": .string(updatedFollowingClip?.id ?? ""),
                "following_clip_start_frame": .int(updatedFollowingClip?.timelineStartFrame ?? -1),
                "following_clip_shifted_frame_delta": .int(followingClipShiftedFrameDelta ?? 0),
                "selected_to_following_gap_frames": .int(selectedToFollowingGapFrames ?? -1),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func resolvedNLEClipBoundarySnap(
        clip: AISSProjectMappedClip,
        availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        requestedFrameDelta: Int,
        minimumFrameCount: Int
    ) -> NLEClipBoundarySnapResolution {
        let fallback = NLEClipBoundarySnapResolution(
            frameDelta: requestedFrameDelta,
            snapFrame: nil,
            snapKind: nil
        )
        guard requestedFrameDelta > 0,
              editorInterfaceSettings.enableMagnetSnapping else {
            return fallback
        }

        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let minimumFrames = max(1, minimumFrameCount)
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let boundaryRange: ClosedRange<Int>
        let requestedBoundaryFrame: Int

        switch (edge, direction) {
        case (.leading, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart + requestedDelta
            boundaryRange = (currentStart + 1)...(currentEnd - minimumFrames)
        case (.trailing, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd - requestedDelta
            boundaryRange = (currentStart + minimumFrames)...(currentEnd - 1)
        case (.leading, .lengthen):
            let movableFrames = max(0, availability.leadingLengthenRoomFrames)
            guard movableFrames > 0 else { return fallback }
            let requestedDelta = min(requestedFrameDelta, movableFrames)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart - requestedDelta
            boundaryRange = (currentStart - movableFrames)...(currentStart - 1)
        case (.trailing, .lengthen):
            let movableFrames = availability.trailingLengthenRoomFrames
            guard movableFrames > 0 else { return fallback }
            let requestedDelta = min(requestedFrameDelta, movableFrames)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd + requestedDelta
            boundaryRange = (currentEnd + 1)...(currentEnd + movableFrames)
        }

        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            boundaryRange.upperBound
        )
        // Track C cross-track polish: clip-trim snapping considers the same
        // candidate classes as subtitle-boundary drags — subtitle edges, cut
        // and clip boundaries, plus the playhead and VAD speech edges. The
        // moving clip's own current edges stay excluded below so the drag can
        // always escape its origin.
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            // The clip edge, subtitles and speech ranges are stored frames, so
            // the playhead and the drawn cut candidates are converted to match.
            playheadFrame: max(0, storedPlayheadFrame),
            speechRanges: waveformSpeechRanges,
            cutCandidates: storedCutBoundaryCandidates(
                fromDrawn: timelineMagneticCutBoundaryCandidates()
            )
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedBoundaryFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: boundaryRange.lowerBound,
            maximumFrame: boundaryRange.upperBound,
            excludedOriginalFrames: Set([currentStart, currentEnd]),
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        guard result.didSnap else {
            return fallback
        }

        let snappedDelta: Int
        switch (edge, direction) {
        case (.leading, .shorten):
            snappedDelta = result.snappedFrame - currentStart
        case (.trailing, .shorten):
            snappedDelta = currentEnd - result.snappedFrame
        case (.leading, .lengthen):
            snappedDelta = currentStart - result.snappedFrame
        case (.trailing, .lengthen):
            snappedDelta = result.snappedFrame - currentEnd
        }
        guard snappedDelta > 0 else {
            return fallback
        }
        return NLEClipBoundarySnapResolution(
            frameDelta: snappedDelta,
            snapFrame: result.snappedFrame,
            snapKind: result.candidate?.kind
        )
    }

    /// Static magnet targets for a LIVE clip-trim boundary drag (owner
    /// 2026-07-25 "컷 길이 조정 자석 스냅"): the exact candidate classes the
    /// release-side `resolvedNLEClipBoundarySnap` consults — subtitle/gap
    /// edges, cut and clip boundaries, VAD speech edges, timeline ends —
    /// WITHOUT the playhead, which the drag session merges live per sample so
    /// fixed-center edge auto-scroll cannot leave a stale playhead target.
    /// Built once per drag at handle touch-down, never per move sample.
    func nleClipTrimSnapCandidates() -> [SubtitleBoundarySnapCandidate] {
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let isCompressed = nleTimelineDisplay.isCompressed
        let totalFrames = max(
            videoState.totalFrames,
            isCompressed
                ? nleTimelineDrawnTotalFrames
                : (nleTimelineClips.map(\.timelineEndFrame).max() ?? 0)
        )
        return SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: isCompressed ? timelineSubtitlesOnDrawnTimeline : subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: nil,
            speechRanges: isCompressed ? waveformSpeechRangesOnDrawnTimeline : waveformSpeechRanges,
            cutCandidates: timelineMagneticCutBoundaryCandidates()
        )
    }
}

extension NLEClipTrimLivePreviewStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \NLEClipTrimLivePreviewStore.presentation,
            \NLEClipTrimLivePreviewStore._presentation
        ]
    }
}

/// IDs and URLs stay on device. Only the numeric projection is shared.
nonisolated struct AgentClipPreview: Equatable, Sendable {
    // These identities are strictly local, including for unsaved Photos assets.
    let mediaURL: URL?
    let photoIdentifier: String?
    let subtitleID: UUID?
    let decorID: String?

    func sameDocument(as other: Self) -> Bool {
        project == other.project && mediaURL == other.mediaURL && photoIdentifier == other.photoIdentifier
    }

    let project: URL?
    let revision: Int
    let subtitleRevision: Int
    let clip: String?
    let fps: Double
    let start: Int
    let end: Int
    let delta: Int
    let issue: String?

    var publicState: [String: Int] {
        guard clip != nil else { return ["selected": 0] }
        return ["selected": 1, "start": start, "end": end, "proposedEnd": end - delta,
                "fpsMilli": Int((fps * 1000).rounded()), "canTrim": issue == nil ? 1 : 0]
    }
}

extension ContentViewModel {
    func agentClipPreview() -> AgentClipPreview {
        let fps = nleTimelinePrimaryFPS
        let clip = selectedNLEClipID.flatMap { id in nleTimelineClips.first { $0.id == id } }
        func preview(_ issue: String?, delta: Int = 0) -> AgentClipPreview {
            AgentClipPreview(mediaURL: selectedVideoURL, photoIdentifier: selectedPhotoLibraryVideoIdentifier,
                subtitleID: selectedSubtitleID, decorID: decor.selectedItemID,
                project: loadedAISSProjectURL, revision: nleTimelineClipsRevision,
                subtitleRevision: subtitleSourceRevision, clip: clip?.id,
                fps: fps.isFinite && (1...1000).contains(fps) ? fps : 0,
                start: clip?.timelineStartFrame ?? 0, end: clip?.timelineEndFrame ?? 0,
                delta: delta, issue: issue)
        }
        guard let clip else { return preview("no_selection") }
        guard fps.isFinite, (1...1000).contains(fps), clip.kind == .video || clip.timelineTrackType == "video"
        else { return preview("unsupported_clip") }
        let delta = Int((2 * fps).rounded())
        guard clip.timelineEndFrame - clip.timelineStartFrame > delta else { return preview("too_short") }
        guard let availability = NLEMulticlipTimelinePlanner.adjustmentAvailability(
            for: clip.id, in: nleTimelineClips, timelineFPS: fps, minimumFrameCount: 1
        ), resolvedNLEClipBoundarySnap(clip: clip, availability: availability,
            edge: .trailing, direction: .shorten, requestedFrameDelta: delta,
            minimumFrameCount: 1).frameDelta == delta,
            case let .success(.trimmed(result)) = NLESingleVideoTrackEditor.apply(
                .trim(clipID: clip.id, edge: .trailing, direction: .shorten,
                      frameDelta: delta, minimumFrameCount: 1), to: nleTimelineClips, timelineFPS: fps),
            result.appliedFrameDelta == delta, result.timelineEndFrame == clip.timelineEndFrame - delta
        else { return preview("trim_unavailable") }
        return preview(nil, delta: delta)
    }

    func applyAgentClipPreview(_ approved: AgentClipPreview) -> Bool {
        guard approved.issue == nil, approved == agentClipPreview() else { return false }
        return adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: approved.delta)
    }
}

extension ContentViewModel {
    private func decorTrimEdit(
        clipID: String, before: [AISSProjectMappedClip], leading: Bool
    ) -> DecorStudioPolicy.TimeEdit? {
        guard let prior = before.first(where: { $0.id == clipID }) else { return nil }
        let after = nleTimelineDrawnClips
        guard let current = after.first(where: { $0.id == clipID }) else { return nil }
        let next = before.lazy.filter {
            $0.timelineTrackID == prior.timelineTrackID && $0.timelineTrackType == prior.timelineTrackType
                && $0.timelineTrackOrder == prior.timelineTrackOrder && $0.timelineStartFrame >= prior.timelineEndFrame
        }.min { $0.timelineStartFrame < $1.timelineStartFrame }
        let moved = next.flatMap { neighbor in after.first { $0.id == neighbor.id } }
        return .trim(
            original: prior.timelineStartFrame..<prior.timelineEndFrame,
            updated: current.timelineStartFrame..<current.timelineEndFrame, leading: leading,
            nextStart: next?.timelineStartFrame, updatedNextStart: moved?.timelineStartFrame)
    }
}

extension ContentViewModel {
    /// Never decode or open a media asset just to show an omitted region.
    func retainedTrimPeaks(_ id: String) -> [Float] {
        guard let clip = nleTimelineClips.first(where: { $0.id == id && $0.isDeleted }),
              let key = nleWaveformSourceKey(for: clip),
              let domain = nleWaveformSourcePeakStore.domain(for: key) else { return [] }
        return NLEClipTrimLivePreviewPolicy.sampledSourcePeaks(
            domain: domain, sourceFrameRange: clip.sourceStartFrame..<clip.sourceEndFrame,
            sourceFPS: clip.fps)
    }
}
