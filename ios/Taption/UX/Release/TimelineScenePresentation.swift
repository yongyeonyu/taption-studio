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
        let transform = TimelineFrameXTransform(
            contentWidth: resolvedContentWidth,
            totalFrames: resolvedTotalFrames
        )

        self.generation = generation
        documentVersion = scene.documentVersion
        projectFrame = resolvedProjectFrame
        totalFrames = resolvedTotalFrames
        playheadTime = frameInput.playheadTime.isFinite
            ? max(0, frameInput.playheadTime)
            : 0
        contentOffsetX =
            resolvedCenterX
            - transform.contentX(forFrame: resolvedProjectFrame)
        contentWidth = resolvedContentWidth
        viewportWidth = resolvedViewportWidth
        centerX = resolvedCenterX
        isPlaying = frameInput.isPlaying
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
