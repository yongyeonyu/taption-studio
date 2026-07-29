import CoreGraphics
import Foundation

/// Immutable document-domain input for the timeline presentation engine.
///
/// IMPORTANT!! This value is rebuilt only when document or media presentation
/// truth changes. Gesture, playback and zoom callbacks must never reach back
/// into observable models; they combine this snapshot with one
/// `TimelinePresentationPacket` and update the already-resident GPU scene.
nonisolated struct TimelineSceneSnapshot: Equatable, Sendable {
    let timeline: TimelineSnapshot
    let waveformRevision: UInt64
    let styleRevision: UInt64

    static let empty = TimelineSceneSnapshot(
        timeline: .empty,
        waveformRevision: 0,
        styleRevision: 0
    )

    var documentVersion: UInt64 {
        timeline.documentVersion
    }

    var totalFrames: Int {
        timeline.totalFrames
    }

    var fps: Double {
        timeline.fps
    }
}

/// Allocation-free presentation input shared by every visible timeline
/// surface for one interaction/display generation.
///
/// The physical display may present fewer frames than the touch sampler
/// produces, but a generation is indivisible: video, ruler, waveform, clips,
/// subtitles, editor and overlays must either consume this entire packet or
/// keep the preceding entire packet. Mixing surface generations is forbidden.
nonisolated struct TimelinePresentationPacket: Equatable, Sendable {
    let generation: UInt64
    let documentVersion: UInt64
    let projectFrame: Int
    let totalFrames: Int
    let playheadTime: TimeInterval
    let contentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let centerX: CGFloat
    let isPlaying: Bool

    init(
        generation: UInt64,
        scene: TimelineSceneSnapshot,
        frameInput: TimelineFrameInput
    ) {
        let resolvedViewportWidth = max(
            1,
            frameInput.viewportWidth.isFinite
                ? frameInput.viewportWidth
                : 1
        )
        let resolvedContentWidth = max(
            resolvedViewportWidth,
            frameInput.contentWidth.isFinite
                ? frameInput.contentWidth
                : resolvedViewportWidth
        )
        let resolvedTotalFrames = max(1, scene.totalFrames)
        let resolvedProjectFrame = min(
            resolvedTotalFrames,
            max(0, frameInput.playheadFrame)
        )
        let resolvedCenterX =
            FixedCenterPlayheadScrollPolicy.playheadX(
                viewportWidth: resolvedViewportWidth
            )

        self.generation = generation
        documentVersion = scene.documentVersion
        projectFrame = resolvedProjectFrame
        totalFrames = resolvedTotalFrames
        playheadTime = frameInput.playheadTime.isFinite
            ? max(0, frameInput.playheadTime)
            : 0
        // IMPORTANT!! Owner contract 8: one tick publishes ONE horizontal
        // offset. The retained ruler/waveform/clip/subtitle lanes consume the
        // continuous offset sampled from the tick's time; re-deriving a second
        // offset from the quantized project frame here made the Metal surface
        // trail the four lanes by up to half a frame of content width during
        // playback (4 pt at 8 pt/frame, eight times `contentOffsetTolerance`).
        // The packet now adopts the sampled offset whenever it provably
        // belongs to this packet's geometry, and falls back to the exact
        // frame projection otherwise.
        contentOffsetX = Self.adoptedContentOffsetX(
            sampledContentOffsetX: frameInput.contentOffsetX,
            frame: resolvedProjectFrame,
            contentWidth: resolvedContentWidth,
            totalFrames: resolvedTotalFrames,
            viewportWidth: resolvedViewportWidth
        )
        contentWidth = resolvedContentWidth
        viewportWidth = resolvedViewportWidth
        centerX = resolvedCenterX
        isPlaying = frameInput.isPlaying
    }

    /// Slack allowed on top of the half-frame sub-frame bound, so double
    /// rounding in the time->offset path cannot reject a sample that really
    /// was produced from this geometry.
    static let subFrameAdoptionEpsilon: CGFloat = 0.001

    /// Fixed-center offset that projects one exact project frame onto the
    /// shared center X.
    ///
    /// A geometry owner that changes `contentWidth` without going through the
    /// clock (the pinch surface) must publish this value itself: the packet no
    /// longer re-derives an offset from the frame, so a stale offset paired
    /// with a fresh width would otherwise be adopted or rejected by accident.
    static func fixedCenterContentOffsetX(
        frame: Int,
        contentWidth: CGFloat,
        totalFrames: Int,
        viewportWidth: CGFloat
    ) -> CGFloat {
        fixedCenterProjection(
            frame: frame,
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth
        ).offsetX
    }

    /// The sampled offset when it provably comes from this packet's geometry,
    /// otherwise the exact frame projection.
    ///
    /// Fail-closed bound: an offset sampled from the same content width and
    /// the same sampled time as `frame` can differ from the frame projection
    /// by at most half a frame of content width, because the frame is that
    /// time rounded to nearest. Anything beyond that bound was produced from
    /// different geometry (a pre-zoom width, a raw pan offset, a stale seed)
    /// and must not move this surface.
    static func adoptedContentOffsetX(
        sampledContentOffsetX: CGFloat,
        frame: Int,
        contentWidth: CGFloat,
        totalFrames: Int,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let projection = fixedCenterProjection(
            frame: frame,
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth
        )
        guard sampledContentOffsetX.isFinite else { return projection.offsetX }
        let subFrameLimit =
            abs(projection.pointsPerFrame) / 2 + subFrameAdoptionEpsilon
        guard abs(sampledContentOffsetX - projection.offsetX) <= subFrameLimit
        else {
            return projection.offsetX
        }
        return sampledContentOffsetX
    }

    private static func fixedCenterProjection(
        frame: Int,
        contentWidth: CGFloat,
        totalFrames: Int,
        viewportWidth: CGFloat
    ) -> (offsetX: CGFloat, pointsPerFrame: CGFloat) {
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let offsetX =
            FixedCenterPlayheadScrollPolicy.playheadX(
                viewportWidth: viewportWidth
            )
            - transform.contentX(forFrame: frame)
        return (offsetX, transform.pointsPerFrame)
    }

    /// Exact content-to-screen projection used by both CPU chrome layers and
    /// Metal uniforms. Authoritative frame arithmetic stays in the 64-bit
    /// Swift `Int` domain before the bounded screen-space value reaches GPU.
    func screenX(forFrame frame: Int) -> CGFloat {
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        return contentOffsetX
            + transform.contentX(
                forFrame: min(totalFrames, max(0, frame))
            )
    }
}

/// Small content-only change set. Geometry motion never creates this value;
/// it is reserved for real document/style mutations so retained text and
/// chrome nodes can update their contents without rebuilding the scene.
nonisolated struct TimelineSceneDelta: Equatable, Sendable {
    let documentVersion: UInt64
    let changedSegmentIDs: Set<UUID>
    let removedSegmentIDs: Set<UUID>
    let changedClipIDs: Set<String>
    let removedClipIDs: Set<String>
    let waveformChanged: Bool
    let styleChanged: Bool

    static func replacing(
        previous: TimelineSceneSnapshot,
        next: TimelineSceneSnapshot
    ) -> TimelineSceneDelta {
        let previousSegments = Dictionary(
            uniqueKeysWithValues:
                previous.timeline.segments.map { ($0.id, $0) }
        )
        let nextSegments = Dictionary(
            uniqueKeysWithValues:
                next.timeline.segments.map { ($0.id, $0) }
        )
        let previousClips = Dictionary(
            uniqueKeysWithValues:
                previous.timeline.clips.map { ($0.id, $0) }
        )
        let nextClips = Dictionary(
            uniqueKeysWithValues:
                next.timeline.clips.map { ($0.id, $0) }
        )

        let changedSegmentIDs = Set(
            nextSegments.compactMap { id, value in
                previousSegments[id] == value ? nil : id
            }
        )
        let removedSegmentIDs =
            Set(previousSegments.keys).subtracting(nextSegments.keys)
        let changedClipIDs = Set(
            nextClips.compactMap { id, value in
                previousClips[id] == value ? nil : id
            }
        )
        let removedClipIDs =
            Set(previousClips.keys).subtracting(nextClips.keys)

        return TimelineSceneDelta(
            documentVersion: next.documentVersion,
            changedSegmentIDs: changedSegmentIDs,
            removedSegmentIDs: removedSegmentIDs,
            changedClipIDs: changedClipIDs,
            removedClipIDs: removedClipIDs,
            waveformChanged:
                previous.waveformRevision != next.waveformRevision,
            styleChanged: previous.styleRevision != next.styleRevision
        )
    }
}
