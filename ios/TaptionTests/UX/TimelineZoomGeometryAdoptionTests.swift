import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Taption

/// Cross-lane zoom-width adoption.
///
/// Build 665 field evidence (`interaction-project-default`, session
/// `DCAC50D2-D3F5-42BD-974F-0001AD55A564`): six paused
/// `timeline_drag_surface_frame_sync` records where `lane_frame_span == 0` --
/// every lane agreed on the project frame -- while `lane_content_offsets`
/// decoded to two DIFFERENT content widths, always with `subtitle_frame_track`
/// on the outgoing zoom step and the waveform lanes on the current one
/// (05:17:17.334 `subtitle_frame_track=-46636.16` at 94,639 pt against
/// `waveform_panel=waveform_clip_overlay=0.01` at 1,366 pt).
///
/// Each stale sample was recorded 23-317 ms AFTER both lanes' own
/// `timeline_frame_x_cache_rebuild` had adopted the new width within 5-9 ms of
/// each other, so it is not a pre-zoom sample: a tick taken after the zoom
/// published a translation derived from the previous width. The whole
/// fixed-center translation comes from the CLOCK's `contentWidth`, so a page
/// materialized at the new width and then ticked on a clock still holding the
/// old one is translated by the wrong zoom step.
@MainActor
struct TimelineZoomGeometryAdoptionTests {
    private let totalFrames = 1_000
    private let fps = 30.0
    private let anchorFrame = 500
    private let viewportWidth: CGFloat = 400
    private let previousZoomContentWidth: CGFloat = 1_000
    private let committedZoomContentWidth: CGFloat = 4_000
    /// Fixed-center offsets for `anchorFrame` at each width:
    /// `viewportWidth / 2 - frameTime * (contentWidth / duration)`.
    private let previousZoomOffsetX: CGFloat = -300
    private let committedZoomOffsetX: CGFloat = -1_800

    private var snapshot: TimelineSnapshot {
        TimelineSnapshot(
            documentVersion: 1,
            totalFrames: totalFrames,
            fps: fps,
            segments: [
                .init(
                    id: UUID(),
                    startFrame: 400,
                    endFrame: 600,
                    isGap: false,
                    text: "Zoom step"
                )
            ],
            clips: []
        )
    }

    private var segmentConfig: TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: .darkGray,
            selectedFillColor: .systemBlue,
            inactiveStrokeColor: .gray,
            selectedStrokeColor: .cyan,
            textColor: .white,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: .white,
            arrowStrokeColor: .black,
            fontSize: 15,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 6,
            displayScale: 2
        )
    }

    private func frameInput(contentWidth: CGFloat) -> TimelineFrameInput {
        TimelineFrameInput(
            playheadTime: FrameClockSync.time(for: anchorFrame, fps: fps),
            playheadFrame: anchorFrame,
            contentOffsetX: contentWidth == previousZoomContentWidth
                ? previousZoomOffsetX
                : committedZoomOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isPlaying: false
        )
    }

    /// A clock parked on the previous zoom step, exactly like the subtitle
    /// canvas's clock right after a zoom commit it was never told about.
    private func clockHoldingPreviousZoom() -> TimelineRenderClock {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(snapshot)
        clock.updateViewport(
            contentOffsetX: previousZoomOffsetX,
            contentWidth: previousZoomContentWidth,
            viewportWidth: viewportWidth,
            fallbackTime: FrameClockSync.time(for: anchorFrame, fps: fps),
            fallbackFrame: anchorFrame,
            isPlaying: false
        )
        return clock
    }

    /// A clock that owns a running display link, i.e. playback. `updateViewport`
    /// with `isPlaying: true` is the only entry point that starts the link, and
    /// it is the same call the live position publisher makes every model tick.
    private func playingClockHoldingWiderZoom() -> TimelineRenderClock {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(snapshot)
        clock.updateViewport(
            contentOffsetX: committedZoomOffsetX,
            contentWidth: committedZoomContentWidth,
            viewportWidth: viewportWidth,
            fallbackTime: FrameClockSync.time(for: anchorFrame, fps: fps),
            fallbackFrame: anchorFrame,
            isPlaying: true
        )
        return clock
    }

    /// 666 regression, reproduced in miniature. During playback the position
    /// publisher owns the clock's geometry; a second writer in front of a
    /// re-materialization settling tick moves the page BACKWARDS.
    ///
    /// Device evidence (`interaction_project_playback_retained_subtitle_sync`,
    /// both present modes): same 207 live ticks as 665,
    /// `unchanged_offset_skip_count` 2 -> 0, `live_transform_count` 205 -> 207,
    /// `transform_reverse_count` 0 -> 1, `transform_offset_delta_px` unchanged.
    /// Here the host arrives carrying the NARROWER width, which is the direction
    /// that produces a backwards jump, and playback translation monotonicity
    /// must hold anyway.
    @Test func playbackKeepsItsOwnGeometryAndNeverMovesBackwards() {
        let clock = playingClockHoldingWiderZoom()
        var presented: [TimelineFrameInput] = []
        clock.setSegmentSurfaceConsumer { _, frameInput in
            presented.append(frameInput)
        }

        clock.requestSettlingTick()
        // A re-materialization mid-playback whose page carries a different
        // width than the clock currently holds.
        TimelineSegmentSurfaceHostView(
            renderClock: clock,
            config: segmentConfig,
            initialSnapshot: snapshot,
            initialFrameInput: frameInput(contentWidth: previousZoomContentWidth)
        ).synchronizeRenderClockGeometry()
        clock.requestSettlingTick()

        #expect(presented.count >= 2)
        // The playing clock's own geometry survives: no second writer.
        for frameInput in presented {
            #expect(frameInput.contentWidth == committedZoomContentWidth)
        }
        // Contract: playback translation never moves backwards. The reverse
        // threshold is the same +0.5 pt the device counter uses.
        for (previous, next) in zip(presented, presented.dropFirst()) {
            #expect(
                next.contentOffsetX <= previous.contentOffsetX + 0.5,
                "playback translation moved backwards by \(next.contentOffsetX - previous.contentOffsetX) pt"
            )
        }
    }

    /// The hazard itself, pinned so the fix below cannot be read as cosmetic:
    /// a bare settling tick republishes the PREVIOUS zoom step's translation
    /// even though the page that requested it was materialized at the new one.
    @Test func aBareSettlingTickRepublishesThePreviousZoomTranslation() {
        let clock = clockHoldingPreviousZoom()
        let owner = NSObject()
        var presented: TimelineFrameInput?
        clock.setContentTranslationConsumer(owner: owner) { _, frameInput in
            presented = frameInput
        }

        clock.requestSettlingTick()

        #expect(presented?.contentWidth == previousZoomContentWidth)
        #expect(
            abs((presented?.contentOffsetX ?? 0) - previousZoomOffsetX) < 0.001
        )
        // Same project frame on both zoom steps: the field records failed on the
        // translation alone, never on the frame.
        #expect(presented?.playheadFrame == anchorFrame)
    }

    @Test func geometryWriteMakesTheNextTickUseTheCommittedZoomWidth() {
        let clock = clockHoldingPreviousZoom()
        let owner = NSObject()
        var presented: TimelineFrameInput?
        clock.setContentTranslationConsumer(owner: owner) { _, frameInput in
            presented = frameInput
        }

        clock.updateViewportGeometry(
            contentOffsetX: committedZoomOffsetX,
            contentWidth: committedZoomContentWidth,
            viewportWidth: viewportWidth,
            isPlaying: false
        )

        #expect(presented?.contentWidth == committedZoomContentWidth)
        #expect(
            abs((presented?.contentOffsetX ?? 0) - committedZoomOffsetX) < 0.001
        )
        // Geometry only: the shared project frame is untouched, so this can
        // never rewind a preview-only gesture.
        #expect(presented?.playheadFrame == anchorFrame)
    }

    /// The vector subtitle host's update path must hand its clock the geometry
    /// it was just configured with. Reverting it to a bare
    /// `requestSettlingTick()` republishes the previous width and fails here.
    @Test func segmentSurfaceUpdateAdoptsTheZoomWidthItWasMaterializedWith() {
        let clock = clockHoldingPreviousZoom()
        var presented: TimelineFrameInput?
        clock.setSegmentSurfaceConsumer { _, frameInput in
            presented = frameInput
        }

        TimelineSegmentSurfaceHostView(
            renderClock: clock,
            config: segmentConfig,
            initialSnapshot: snapshot,
            initialFrameInput: frameInput(contentWidth: committedZoomContentWidth)
        ).synchronizeRenderClockGeometry()

        #expect(presented?.contentWidth == committedZoomContentWidth)
        #expect(
            abs((presented?.contentOffsetX ?? 0) - committedZoomOffsetX) < 0.001
        )
    }

    /// Contract 1 at the lane level, in the exact 665 shape: the waveform canvas
    /// adopts the committed width through its GPU scene's geometry write, and
    /// the subtitle canvas must reach the same translation in the same update
    /// pass instead of waiting for the next position publish.
    @Test func bothCanvasClocksPresentOneZoomWidthInTheSameUpdatePass() {
        let waveformClock = clockHoldingPreviousZoom()
        let subtitleClock = clockHoldingPreviousZoom()
        var waveformFrameInput: TimelineFrameInput?
        var subtitleFrameInput: TimelineFrameInput?
        let waveformOwner = NSObject()
        waveformClock.setContentTranslationConsumer(owner: waveformOwner) { _, input in
            waveformFrameInput = input
        }
        subtitleClock.setSegmentSurfaceConsumer { _, input in
            subtitleFrameInput = input
        }

        // Waveform canvas: `TimelineWaveformGPUSceneHostView.updateUIView`.
        waveformClock.updateViewportGeometry(
            contentOffsetX: committedZoomOffsetX,
            contentWidth: committedZoomContentWidth,
            viewportWidth: viewportWidth,
            isPlaying: false
        )
        // Subtitle canvas: the retained/vector host update path.
        TimelineSegmentSurfaceHostView(
            renderClock: subtitleClock,
            config: segmentConfig,
            initialSnapshot: snapshot,
            initialFrameInput: frameInput(contentWidth: committedZoomContentWidth)
        ).synchronizeRenderClockGeometry()

        let samples = [
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: subtitleFrameInput?.playheadFrame ?? -1,
                contentOffsetX: subtitleFrameInput?.contentOffsetX ?? 0
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: waveformFrameInput?.playheadFrame ?? -1,
                contentOffsetX: waveformFrameInput?.contentOffsetX ?? 0
            )
        ]
        #expect(TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples) == 0)
        #expect(
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetSpan(samples)
                <= TimelineRetainedLaneFrameSyncPolicy.contentOffsetTolerance
        )
        #expect(TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples))
    }

    /// Negative control for the check above: the pre-fix subtitle path (settling
    /// tick on the clock's own stale geometry) produces exactly the 665 record
    /// shape -- one agreed frame, two zoom steps -- and the comparator must
    /// still call that a failure. The fix removes the false failures by making
    /// the lanes agree, never by widening this tolerance.
    @Test func staleZoomTranslationStillFailsTheLaneComparison() {
        let waveformClock = clockHoldingPreviousZoom()
        let subtitleClock = clockHoldingPreviousZoom()
        var waveformFrameInput: TimelineFrameInput?
        var subtitleFrameInput: TimelineFrameInput?
        let waveformOwner = NSObject()
        let subtitleOwner = NSObject()
        waveformClock.setContentTranslationConsumer(owner: waveformOwner) { _, input in
            waveformFrameInput = input
        }
        subtitleClock.setContentTranslationConsumer(owner: subtitleOwner) { _, input in
            subtitleFrameInput = input
        }

        waveformClock.updateViewportGeometry(
            contentOffsetX: committedZoomOffsetX,
            contentWidth: committedZoomContentWidth,
            viewportWidth: viewportWidth,
            isPlaying: false
        )
        subtitleClock.requestSettlingTick()

        let samples = [
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: subtitleFrameInput?.playheadFrame ?? -1,
                contentOffsetX: subtitleFrameInput?.contentOffsetX ?? 0
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: waveformFrameInput?.playheadFrame ?? -1,
                contentOffsetX: waveformFrameInput?.contentOffsetX ?? 0
            )
        ]
        #expect(TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples) == 0)
        #expect(!TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples))
    }

    /// Source pin for the retained page host. `TimelineRetainedContentTranslationHost`
    /// is file-private, so its post-materialization tick is enforced here: every
    /// call site must route through the helper that writes the materialized
    /// geometry first. Reverting one call site to `renderClock
    /// .requestSettlingTick()` drops the call count and fails this test.
    @Test func retainedPageUpdatePathsTickOnMaterializedGeometry() throws {
        let source = try Self.trackHostSource()

        #expect(source.contains("private func settlingTickOnMaterializedGeometry()"))
        #expect(source.contains("func synchronizeRenderClockGeometry()"))

        let materializedGeometryTickCount = Self.occurrences(
            of: "settlingTickOnMaterializedGeometry()",
            in: source
        )
        // One declaration plus the mount, pinch-commit and live-update paths.
        #expect(
            materializedGeometryTickCount >= 4,
            "A retained page update path stopped ticking on its materialized geometry"
        )
        let segmentGeometrySyncCount = Self.occurrences(
            of: "synchronizeRenderClockGeometry()",
            in: source
        )
        #expect(
            segmentGeometrySyncCount >= 2,
            "The vector segment host stopped syncing its clock geometry"
        )
        for helper in [
            "private func settlingTickOnMaterializedGeometry()",
            "func synchronizeRenderClockGeometry()"
        ] {
            let body = try #require(Self.body(ofFunction: helper, in: source))
            #expect(
                body.contains("updateViewportGeometry("),
                "\(helper) no longer writes the materialized geometry"
            )
            // 666: the geometry writer must stay out of the playback path,
            // where the position publisher already owns the clock's geometry.
            #expect(
                body.contains("guard !renderClock.hasActivePlaybackClaim else {"),
                "\(helper) lost the playback exclusion that fixed the 666 reverse"
            )
        }
    }

    private static func occurrences(of needle: String, in source: String) -> Int {
        source.components(separatedBy: needle).count - 1
    }

    /// Text from a function declaration to the first line that closes it at the
    /// declaration's own indentation.
    private static func body(
        ofFunction declaration: String,
        in source: String
    ) -> String? {
        guard let start = source.range(of: declaration) else { return nil }
        let remainder = source[start.upperBound...]
        guard let end = remainder.range(of: "\n    }\n") else { return nil }
        return String(remainder[..<end.lowerBound])
    }

    private static func trackHostSource() throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineTrackHostView.swift"
            ),
            encoding: .utf8
        )
    }
}
