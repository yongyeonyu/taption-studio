import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Slice-1 spine of `nle-render-engine-restructure-retained-surfaces`.
///
/// An immutable, versioned snapshot of everything the timeline render
/// surfaces need from the document: segment/clip geometry in the frame
/// domain plus the timeline extent. Rebuilt (off-main allowed — pure value
/// types) only when the document actually changes; render surfaces consume
/// `(TimelineSnapshot, TimelineFrameInput)` per vsync without touching the
/// observable document model.
///
/// Memory contract: O(segments + clips). Never O(frames) — no per-frame
/// coordinate tables. Every lane delegates geometry to
/// `TimelineFrameXTransform`.
nonisolated struct TimelineSnapshot: Equatable, Sendable {
    nonisolated struct Segment: Equatable, Sendable {
        nonisolated enum TextTone: UInt8, Equatable, Sendable {
            case normal
            case warning
            case recognizedVoice
        }

        let id: UUID
        let startFrame: Int
        let endFrame: Int
        let isGap: Bool
        let text: String
        let textTone: TextTone
        /// SEGPRO1205: the segment speaker's colour (`#RRGGBB`), or `nil` for
        /// a gap, an unassigned line or a project with speakers off. Drawn as
        /// the leading stripe and the zoomed-out bar colour.
        let speakerColorHex: String?

        init(
            id: UUID,
            startFrame: Int,
            endFrame: Int,
            isGap: Bool,
            text: String = "",
            textTone: TextTone = .normal,
            speakerColorHex: String? = nil
        ) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = endFrame
            self.isGap = isGap
            self.text = text
            self.textTone = textTone
            self.speakerColorHex = speakerColorHex
        }
    }

    nonisolated struct Clip: Equatable, Sendable {
        let id: String
        let startFrame: Int
        let endFrame: Int
        let title: String
        let isSelected: Bool
        let deletesTrailingBoundary: Bool

        init(
            id: String,
            startFrame: Int,
            endFrame: Int,
            title: String = "",
            isSelected: Bool = false,
            deletesTrailingBoundary: Bool = false
        ) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = endFrame
            self.title = title
            self.isSelected = isSelected
            self.deletesTrailingBoundary = deletesTrailingBoundary
        }
    }

    /// Monotonic document version; surfaces use it to decide whether their
    /// retained geometry is stale.
    let documentVersion: UInt64
    let totalFrames: Int
    let fps: Double
    let segments: [Segment]
    let clips: [Clip]

    static let empty = TimelineSnapshot(
        documentVersion: 0,
        totalFrames: 0,
        fps: 30,
        segments: [],
        clips: []
    )

    /// Content x-position for a frame given a content width — the single
    /// coordinate mapping every surface shares (no cached tables).
    func contentX(forFrame frame: Int, contentWidth: CGFloat) -> CGFloat {
        guard totalFrames > 0, contentWidth > 0 else { return 0 }
        return TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).contentX(forFrame: frame)
    }

    nonisolated static func build(
        documentVersion: UInt64,
        subtitles: [SubtitleSegment],
        clips: [AISSProjectMappedClip],
        totalFrames: Int,
        fps: Double
    ) -> TimelineSnapshot {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(0, totalFrames)
        let segmentRows = presentationSegments(
            from: subtitles,
            normalizedFPS: normalizedFPS
        )
        let clipRows = clips.map { clip in
            Clip(
                id: clip.id,
                startFrame: max(0, clip.timelineStartFrame),
                endFrame: max(0, clip.timelineEndFrame),
                title: clip.displayName
            )
        }
        return TimelineSnapshot(
            documentVersion: documentVersion,
            totalFrames: resolvedTotalFrames,
            fps: normalizedFPS,
            segments: segmentRows,
            clips: clipRows
        )
    }

    /// Builds the immutable presentation row once at document/cache cadence.
    /// Incremental timeline-cache splices retain this column and patch only
    /// their changed neighborhood, so a local subtitle commit never has to
    /// quantize every displayed row again inside the input callback.
    nonisolated static func presentationSegment(
        from segment: SubtitleSegment,
        normalizedFPS: Double
    ) -> Segment {
        presentationSegment(
            from: segment,
            rate: FrameTimeQuantizer.rate(for: normalizedFPS)
        )
    }

    nonisolated static func presentationSegment(
        from segment: SubtitleSegment,
        rate: FrameTimeRate
    ) -> Segment {
        Segment(
            id: segment.id,
            startFrame: FrameTimeQuantizer.frame(
                for: segment.start,
                rate: rate,
                mode: .floor
            ),
            endFrame: FrameTimeQuantizer.frame(
                for: segment.end,
                rate: rate,
                mode: .ceil
            ),
            isGap: segment.isGap,
            text: segment.text
        )
    }

    nonisolated static func presentationSegments(
        from subtitles: [SubtitleSegment],
        normalizedFPS: Double
    ) -> [Segment] {
        let rate = FrameTimeQuantizer.rate(for: normalizedFPS)
        return subtitles.map {
            presentationSegment(
                from: $0,
                rate: rate
            )
        }
    }
}

/// POD per-vsync input sampled by the single render clock: playhead time,
/// viewport transform, and nothing else. No reference types, no closures —
/// surfaces must be able to consume it with zero heap allocation.
nonisolated struct TimelineFrameInput: Equatable, Sendable {
    let playheadTime: TimeInterval
    let playheadFrame: Int
    let contentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let isPlaying: Bool
    var trimClock: NLETrimClock = .identity

    static let zero = TimelineFrameInput(
        playheadTime: 0,
        playheadFrame: 0,
        contentOffsetX: 0,
        contentWidth: 0,
        viewportWidth: 0,
        isPlaying: false
    )

    /// Screen-space playhead x for the current viewport transform.
    func playheadScreenX(snapshot: TimelineSnapshot) -> CGFloat {
        if FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ) {
            return FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: viewportWidth)
        }
        return snapshot.contentX(forFrame: playheadFrame, contentWidth: contentWidth) + contentOffsetX
    }
}
