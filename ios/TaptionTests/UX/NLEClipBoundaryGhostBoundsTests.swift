import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner queue (2026-07-11, "클립 선택 후 클립 경계면 조정 진행 시 클립 경계면이
/// 그림자 처럼 미리보기 되어야 한(다)"): the selected-clip trim drag must preview
/// the destination boundary like a shadow and commit only on release.
///
/// `NLEClipBoundaryGhostPolicyTests` already proves the pure ghost geometry.
/// This suite proves the *integration*: the achievable range `NLEClipStripView`
/// feeds the policy — derived from the clip's frames and its
/// `ClipAdjustmentAvailability` (including the new
/// `trailingLengthenRoomFrames`) — clamps the ghost to exactly the source edit
/// consumed by `adjustSelectedNLEClip`. Leading-edge shortening then
/// ripple-closes the removed range while preserving that source cut.
struct NLEClipBoundaryGhostBoundsTests {
    private let totalFrames = 1000
    private let contentWidth: CGFloat = 1000

    // MARK: - The new exact-room availability field

    @Test func trailingLengthenRoomFramesEqualsTheCommitClamp() throws {
        // clip_b has 80 source frames of trailing head-room (media 200, out 120).
        let clips = gapClips()
        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b", in: clips, timelineFPS: 30, minimumFrameCount: 1
            )
        )
        #expect(availability.trailingLengthenRoomFrames == 80)

        // A drag past the room commits exactly the room, never further.
        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .trailing, direction: .lengthen,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        #expect(commit?.appliedFrameDelta == 80)
        #expect(commit?.timelineEndFrame == 290)
    }

    @Test func leadingLengthenRoomFramesEqualsTheCommitClamp() throws {
        // clip_b has 30 source frames of leading head material (in-point 30).
        let clips = gapClips()
        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b", in: clips, timelineFPS: 30, minimumFrameCount: 1
            )
        )
        #expect(availability.leadingLengthenRoomFrames == 30)

        // A drag past the room commits exactly the room, never further.
        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .leading, direction: .lengthen,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        #expect(commit?.appliedFrameDelta == 30)
        #expect(commit?.clips.first(where: { $0.id == "clip_b" })?.sourceStartFrame == 0)
    }

    @Test func noLeadingHeadMaterialYieldsZeroLeadingRoom() throws {
        // sourceStartFrame == 0 → nothing before the in-point to lengthen into.
        let clips = [
            clip(id: "clip_a", order: 0, start: 0, end: 90),
            clip(id: "clip_b", order: 1, start: 120, end: 210,
                 sourceStartFrame: 0, sourceEndFrame: 90, sourceMediaFrameCount: 200)
        ]
        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b", in: clips, timelineFPS: 30, minimumFrameCount: 1
            )
        )
        #expect(availability.leadingLengthenRoomFrames == 0)
    }

    @Test func noTrailingHeadRoomYieldsZeroRoom() throws {
        // sourceEnd == sourceMediaFrameCount → nothing to lengthen into.
        let clips = [
            clip(id: "clip_a", order: 0, start: 0, end: 90),
            clip(id: "clip_b", order: 1, start: 120, end: 210,
                 sourceStartFrame: 30, sourceEndFrame: 120, sourceMediaFrameCount: 120)
        ]
        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b", in: clips, timelineFPS: 30, minimumFrameCount: 1
            )
        )
        #expect(availability.trailingLengthenRoomFrames == 0)
    }

    // MARK: - Ghost and commit consume the same source edit

    @Test func trailingLengthenGhostLandsAtCommitEnd() throws {
        let clips = gapClips()
        let availability = try #require(adjustment(for: "clip_b", in: clips))
        let bounds = ghostBounds(edge: .trailing, start: 120, end: 210, availability: availability)

        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 210, translationX: 10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 290)
        #expect(output.commit?.direction == .lengthen)
        #expect(output.commit?.frameDelta == 80)

        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .trailing, direction: .lengthen,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        #expect(commit?.timelineEndFrame == output.ghostBoundaryFrame)
    }

    @Test func trailingShortenGhostLandsAtCommitEnd() throws {
        let clips = gapClips()
        let availability = try #require(adjustment(for: "clip_b", in: clips))
        let bounds = ghostBounds(edge: .trailing, start: 120, end: 210, availability: availability)

        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 210, translationX: -10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 121) // start + minimumFrames
        #expect(output.commit?.direction == .shorten)

        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .trailing, direction: .shorten,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        #expect(commit?.timelineEndFrame == output.ghostBoundaryFrame)
    }

    @Test func leadingShortenGhostLandsAtCommitStart() throws {
        let clips = gapClips()
        let availability = try #require(adjustment(for: "clip_b", in: clips))
        let bounds = ghostBounds(edge: .leading, start: 120, end: 210, availability: availability)

        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 120, translationX: 10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 209) // end - minimumFrames
        #expect(output.commit?.direction == .shorten)

        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .leading, direction: .shorten,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        // The ghost follows the finger to the source cut point. Ripple trim
        // removes that exact delta while keeping the selected timeline start
        // anchored, so no new gap is left before the clip.
        #expect(commit?.appliedFrameDelta == output.commit?.frameDelta)
        #expect(commit?.timelineStartFrame == 120)
        #expect(commit?.timelineEndFrame == 121)
        let committedClip = try #require(
            commit?.clips.first(where: { $0.id == "clip_b" })
        )
        #expect(committedClip.sourceStartFrame == 119)
        #expect(committedClip.sourceEndFrame == 120)
    }

    @Test func leadingLengthenGhostMatchesGapCloseDestination() throws {
        // clip_b's leading room (30 source head frames) equals its preceding gap
        // here, so the fully dragged ghost lands exactly where the gap snap moves
        // the start (previous clip's end), which is what release does.
        let clips = gapClips()
        let availability = try #require(adjustment(for: "clip_b", in: clips))
        let bounds = ghostBounds(edge: .leading, start: 120, end: 210, availability: availability)

        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 120, translationX: -10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 90) // start - previousGapFrames(30)
        #expect(output.commit?.direction == .lengthen)

        let snap = NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
            clipID: "clip_b", in: clips, timelineFPS: 30
        )
        #expect(snap?.timelineStartFrame == output.ghostBoundaryFrame)
    }

    @Test func leadingLengthenWithoutGapHasNoGhostTravelOrCommit() throws {
        let clips = [
            clip(id: "clip_a", order: 0, start: 0, end: 90),
            clip(id: "clip_b", order: 1, start: 90, end: 180,
                 sourceStartFrame: 30, sourceEndFrame: 120, sourceMediaFrameCount: 200),
            clip(id: "clip_c", order: 2, start: 180, end: 240,
                 sourceStartFrame: 0, sourceEndFrame: 60, sourceMediaFrameCount: 60)
        ]
        let availability = try #require(adjustment(for: "clip_b", in: clips))
        #expect(availability.previousGapFrames == 0)
        #expect(availability.leadingLengthenRoomFrames == 30)
        let bounds = ghostBounds(edge: .leading, start: 90, end: 180, availability: availability)

        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 90, translationX: -10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 60)
        #expect(output.commit?.direction == .lengthen)
        #expect(output.commit?.frameDelta == 30)
        let commit = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b", edge: .leading, direction: .lengthen,
                frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
            )
        )
        #expect(commit.appliedFrameDelta == 30)
        #expect(commit.clips[1].timelineStartFrame == 90)
        #expect(commit.clips[1].timelineEndFrame == 210)
        #expect(commit.clips[1].sourceStartFrame == 0)
        #expect(commit.clips[2].timelineStartFrame == 210)
        #expect(commit.clips[2].timelineEndFrame == 270)
    }

    // MARK: - Wiring guards (shadow renders and reports through the ghost path)

    @Test func clipStripReportsGhostThroughThePolicy() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        #expect(source.contains("var onClipTrimGhostPreview:"))
        #expect(source.contains("NLEClipBoundaryGhostPolicy.resolve("))
        #expect(source.contains("onClipTrimGhostPreview(edge, ghost.ghostBoundaryFrame)"))
        #expect(source.contains("onClipTrimGhostPreview(nil, nil)"))
        // One diagnostic row per ghost-drag commit, from → to frame.
        #expect(source.contains("\"clip_boundary_ghost_drag_committed\""))
        #expect(source.contains("availability.trailingLengthenRoomFrames"))
        #expect(source.contains("availability.leadingLengthenRoomFrames"))
    }

    @Test func waveformPanelRendersTheKPD147GhostVisuals() throws {
        let source = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(source.contains("@State private var clipTrimGhostPreview: NLEClipTrimGhostPreview?"))
        #expect(source.contains("onClipTrimGhostPreview: { edge, boundaryFrame in"))
        #expect(source.contains("func nleClipTrimGhostOverlay("))
        // Shared with the KPD-147 arrow ghost: the destination triangle pin and the
        // faint white from-marker at the pre-drag boundary.
        #expect(source.contains("PlayheadCutBoundaryGhostPin()"))
        // Clip-only origin opacities stay routed through the palette.
        #expect(source.contains(".chromeInk(PlayheadCutBoundaryArrowMetrics.originMarkerOpacity)"))
        #expect(PlayheadCutBoundaryArrowMetrics.originMarkerOpacity == 0.2)
        #expect(PlayheadCutBoundaryArrowMetrics.originEchoOpacity == 0.4)
        // The destination line itself no longer reuses the arrow ghost's
        // opacity; it keeps the shared red dash/glow and derives the approved
        // clip-only extra physical pixel from the same visual owner.
        #expect(
            source.contains(
                "editorInterfaceSettings.palette.destructiveAccent\n                    .opacity(TimelineDestinationGuideVisual.strokeOpacity)"
            )
        )
        #expect(source.contains("let guideLineWidth = TimelineDestinationGuideVisual.clipTrimLineWidth"))
        #expect(source.contains("lineWidth: guideLineWidth"))
        #expect(source.contains("dash: TimelineDestinationGuideVisual.dash"))
        #expect(!source.contains("editorInterfaceSettings.palette.destructiveAccent.opacity(0.98)"))
        #expect(!source.contains("dash: [5, 4]"))
        #expect(source.contains("NLEClipStripVisualStyle.selectedClipBoxStroke"))
    }

    @Test func liveTrimPreviewMapsLengtheningToTheRevealedSourceFrames() throws {
        let clip = gapClips()[1]
        let domain = try #require(
            NLEWaveformSourcePeakDomain(
                pointsPerSecond: 30,
                duration: 200.0 / 30.0,
                peaks: (0..<200).map { Float(($0 % 10) + 1) / 10 }
            )
        )
        let sequence = UUID()
        let preview = try #require(
            NLEClipTrimLivePreviewPolicy.presentation(
                request: NLEClipTrimLivePreviewRequest(
                    sequence: sequence,
                    clipID: clip.id,
                    edge: .trailing,
                    boundaryFrame: 250
                ),
                clip: clip,
                timelineFPS: 30,
                sourceID: "source-b",
                sourceDomain: domain
            )
        )

        #expect(preview.sequence == sequence)
        #expect(preview.changedTimelineRange == 210..<250)
        #expect(preview.previewTimelineFrame == 249)
        #expect(preview.sourcePreviewFrame == 159)
        #expect(preview.revealsSourceWaveform)
        #expect(!preview.sampledSourcePeaks.isEmpty)
        #expect(
            preview.sampledSourcePeaks.count
                <= NLEClipTrimLivePreviewPolicy.maximumSampledPeakCount
        )
    }

    @Test func liveTrimPreviewMasksShortenedRangeAndUsesTheNewInPoint() throws {
        let clip = gapClips()[1]
        let preview = try #require(
            NLEClipTrimLivePreviewPolicy.presentation(
                request: NLEClipTrimLivePreviewRequest(
                    sequence: UUID(),
                    clipID: clip.id,
                    edge: .leading,
                    boundaryFrame: 150
                ),
                clip: clip,
                timelineFPS: 30,
                sourceID: "source-b",
                sourceDomain: nil
            )
        )

        #expect(preview.changedTimelineRange == 120..<150)
        #expect(preview.previewTimelineFrame == 150)
        #expect(preview.sourcePreviewFrame == 60)
        #expect(!preview.revealsSourceWaveform)
        #expect(preview.sampledSourcePeaks.isEmpty)
    }

    @Test func liveTrimPreviewRoutesEveryMoveAndHoldsUntilCompositionApply() throws {
        let strip = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveform = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let model = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLEClipTrimming.swift"
        )
        let rebuild = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLECompositionRebuild.swift"
        )

        #expect(strip.contains(".began(clipID: blockID, sequence: previewSequence)"))
        #expect(strip.contains("NLEClipTrimLivePreviewRequest("))
        #expect(strip.contains("endClipTrimLivePreview(committed: modelApplied)"))
        #expect(waveform.contains("NLEClipTrimLivePreviewOverlay("))
        #expect(model.contains("if player !== nleClipTrimPreviewPlayer"))
        #expect(model.contains("awaiting_committed_composition"))
        #expect(model.contains("guard seekCompleted else"))
        #expect(model.contains("nle_clip_trim_live_preview_handoff_deferred"))
        #expect(model.contains("exact_seek_incomplete"))
        #expect(rebuild.contains("settleNLEClipTrimLivePreviewIfNeeded("))
        #expect(rebuild.contains("completionHandler:"))
        #expect(rebuild.contains("nleClipTrimPreviewPendingCompositionPlayer"))
    }

    @Test func boundaryLengthenOverflowContentOffsetDeltaExtendsLeadingPastFrameZeroAndStopsAtSourceHeadRoom() {
        // Leading lengthen at drawn frame 0 with 300 frames of source head room.
        let step1 = TimelineDragEdgeAutoScrollPolicy.boundaryLengthenOverflowContentOffsetDelta(
            requestedContentOffsetDelta: 120,
            edge: .leading,
            currentGhostFrame: 0,
            edgeFrame: 0,
            lengthenRoomFrames: 300,
            contentWidth: 1000,
            totalFrames: 1000
        )
        #expect(step1 == 120)

        // Clamp when remaining source room (50 frames = 50pt) is smaller than requested delta.
        let step2 = TimelineDragEdgeAutoScrollPolicy.boundaryLengthenOverflowContentOffsetDelta(
            requestedContentOffsetDelta: 120,
            edge: .leading,
            currentGhostFrame: -250,
            edgeFrame: 0,
            lengthenRoomFrames: 300,
            contentWidth: 1000,
            totalFrames: 1000
        )
        #expect(step2 == 50)

        // Return 0 once source head room is exhausted.
        let exhausted = TimelineDragEdgeAutoScrollPolicy.boundaryLengthenOverflowContentOffsetDelta(
            requestedContentOffsetDelta: 120,
            edge: .leading,
            currentGhostFrame: -300,
            edgeFrame: 0,
            lengthenRoomFrames: 300,
            contentWidth: 1000,
            totalFrames: 1000
        )
        #expect(exhausted == 0)

        // Symmetric trailing lengthen past totalFrames.
        let trailingStep = TimelineDragEdgeAutoScrollPolicy.boundaryLengthenOverflowContentOffsetDelta(
            requestedContentOffsetDelta: -100,
            edge: .trailing,
            currentGhostFrame: 1050,
            edgeFrame: 1000,
            lengthenRoomFrames: 80,
            contentWidth: 1000,
            totalFrames: 1000
        )
        #expect(trailingStep == -30)
    }

    @Test func mergeProposalArbitrationNeverResetsActiveTrimWhenLengthenRoomExists() {
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: -24,
                lengthenRoomFrames: 500
            )
        )
        #expect(
            !NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: -24,
                lengthenRoomFrames: 0
            )
        )
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: 12,
                lengthenRoomFrames: 0
            )
        )
    }

    // MARK: - rev430 atomic F: synchronous immutable drag context

    /// The immutable ``NLEClipTrimInteractionContext`` freezes the dragged clip's
    /// availability + source-media bounds at touch-down. Building it needs only
    /// the clip list and the clip id — never the SwiftUI `selectedAvailability`
    /// input — so grabbing an UNSELECTED clip's arrow arms and ghosts on the very
    /// first drag tick, landing exactly where the release commit lands.
    @Test func trimContextArmsAndGhostsWithoutSelectedAvailability() throws {
        let clips = gapClips()
        let context = try #require(makeContext(clipID: "clip_b", edge: .trailing, in: clips))

        // The context snapshots the clip's frozen media envelope.
        #expect(context.clipID == "clip_b")
        #expect(context.timelineStartFrame == 120)
        #expect(context.timelineEndFrame == 210)
        #expect(context.sourceStartFrame == 30)
        #expect(context.sourceEndFrame == 120)
        #expect(context.sourceMediaFrameCount == 200)
        #expect(context.edgeFrame == 210)
        #expect(context.availability.trailingLengthenRoomFrames == 80)

        // A ghost resolved purely from the frozen context lands at the commit end.
        let bounds = ghostBounds(
            edge: .trailing,
            start: context.timelineStartFrame,
            end: context.timelineEndFrame,
            availability: context.availability
        )
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: context.edgeFrame, translationX: 10_000,
            totalFrames: totalFrames, contentWidth: contentWidth,
            lowerBoundFrame: bounds.lower, upperBoundFrame: bounds.upper
        )
        #expect(output.ghostBoundaryFrame == 290)
        let commit = NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: "clip_b", edge: .trailing, direction: .lengthen,
            frameDelta: 10_000, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
        #expect(commit?.timelineEndFrame == output.ghostBoundaryFrame)
    }

    /// Selected/unselected parity: the frozen context for clip_b is identical no
    /// matter which clip the timeline currently has selected, because the
    /// availability is derived from the clip list, not the selection — so the
    /// first drag of an unselected clip behaves exactly like a selected one, for
    /// both dragged edges.
    @Test func trimContextIsIdenticalRegardlessOfSelection() throws {
        let clips = gapClips()
        let leadingContext = try #require(makeContext(clipID: "clip_b", edge: .leading, in: clips))
        let trailingContext = try #require(makeContext(clipID: "clip_b", edge: .trailing, in: clips))

        // Availability + frozen frames equal the direct planner query (what the
        // selected-clip cache would compute) for both dragged edges.
        let direct = try #require(adjustment(for: "clip_b", in: clips))
        #expect(leadingContext.availability == direct)
        #expect(trailingContext.availability == direct)
        #expect(leadingContext.timelineStartFrame == trailingContext.timelineStartFrame)
        #expect(leadingContext.timelineEndFrame == trailingContext.timelineEndFrame)
        #expect(leadingContext.sourceStartFrame == trailingContext.sourceStartFrame)
        #expect(leadingContext.sourceEndFrame == trailingContext.sourceEndFrame)
        #expect(leadingContext.edge == .leading)
        #expect(trailingContext.edge == .trailing)
        #expect(leadingContext.edgeFrame == 120)
        #expect(trailingContext.edgeFrame == 210)
    }

    /// Mirrors `WaveformPanelView.resolveClipTrimInteractionContext` so the view's
    /// synchronous resolver stays honest against a regression here.
    private func makeContext(
        clipID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        in clips: [AISSProjectMappedClip]
    ) -> NLEClipTrimInteractionContext? {
        guard let clip = clips.first(where: { $0.id == clipID }),
              let availability = NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: clipID, in: clips, timelineFPS: 30, minimumFrameCount: 1
              ) else {
            return nil
        }
        return NLEClipTrimInteractionContext(
            clipID: clip.id,
            edge: edge,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            availability: availability
        )
    }

    // MARK: - Fixtures

    /// Mirrors `NLEClipStripView.resolveClipTrimGhost`'s bound derivation so a
    /// regression in either the view or this proof surfaces here.
    private func ghostBounds(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        start: Int,
        end: Int,
        availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability
    ) -> (lower: Int, upper: Int) {
        let frameCount = max(0, end - start)
        let shortenRoom = max(0, frameCount - availability.minimumFrameCount)
        switch edge {
        case .leading:
            return (start - max(0, availability.leadingLengthenRoomFrames), start + shortenRoom)
        case .trailing:
            return (end - shortenRoom, end + max(0, availability.trailingLengthenRoomFrames))
        }
    }

    private func adjustment(
        for clipID: String,
        in clips: [AISSProjectMappedClip]
    ) -> NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability? {
        NLEMulticlipTimelinePlanner.adjustmentAvailability(
            for: clipID, in: clips, timelineFPS: 30, minimumFrameCount: 1
        )
    }

    /// clip_a [0,90], clip_b [120,210] — a 30-frame preceding gap and 80 frames
    /// of trailing source head-room on clip_b.
    private func gapClips() -> [AISSProjectMappedClip] {
        [
            clip(id: "clip_a", order: 0, start: 0, end: 90),
            clip(id: "clip_b", order: 1, start: 120, end: 210,
                 sourceStartFrame: 30, sourceEndFrame: 120, sourceMediaFrameCount: 200)
        ]
    }

    private func clip(
        id: String,
        order: Int,
        start: Int,
        end: Int,
        fps: Double = 30,
        sourceStartFrame: Int = 0,
        sourceEndFrame: Int? = nil,
        sourceMediaFrameCount: Int? = nil
    ) -> AISSProjectMappedClip {
        let timelineFrameCount = max(1, end - start)
        let resolvedSourceEnd = sourceEndFrame ?? (sourceStartFrame + timelineFrameCount)
        let resolvedMedia = sourceMediaFrameCount ?? resolvedSourceEnd
        let sourceFrameCount = max(1, resolvedSourceEnd - sourceStartFrame)
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
            displayName: "\(id).mov",
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineStart: FrameClockSync.time(for: start, fps: 30),
            timelineEnd: FrameClockSync.time(for: end, fps: 30),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: resolvedSourceEnd,
            sourceMediaFrameCount: resolvedMedia,
            fps: fps,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
