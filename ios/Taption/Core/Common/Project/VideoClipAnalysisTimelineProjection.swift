import Foundation

/// Places a cut-analysis result on the timeline as it is now.
///
/// An analysis run reports frames on the timeline it started from. The user may
/// trim, delete or reorder clips before the run ends, and a frame that keeps its
/// number then points at different footage. This type remembers which source
/// footage each analysis frame showed and finds that footage again on the
/// current timeline. While the layout has not moved it is the identity, so an
/// undisturbed run places every cut exactly where it always did.
nonisolated struct VideoClipAnalysisTimelineProjection: Equatable, Sendable {
    private struct Span: Equatable, Sendable {
        let sourceInstanceID: String
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let fps: Double
        let isDeleted: Bool
    }

    private let anchor: [Span]
    private let anchorLayout: [Span]
    private let timelineFPS: Double

    init(clips: [AISSProjectMappedClip], timelineFPS: Double) {
        self.timelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        anchor = Self.videoSpans(in: clips)
        anchorLayout = Self.merged(anchor)
    }

    /// True while the clips differ from the run's starting timeline only by
    /// splits: nothing was trimmed, moved, removed, hidden or brought back.
    func isUndisturbed(in clips: [AISSProjectMappedClip]) -> Bool {
        Self.merged(Self.videoSpans(in: clips)) == anchorLayout
    }

    /// True once none of the footage the run started from is on the timeline.
    func isStale(in clips: [AISSProjectMappedClip]) -> Bool {
        let anchored = Set(anchor.map(\.sourceInstanceID))
        return !clips.contains {
            Self.isVideo($0) && anchored.contains($0.sourceInstanceID)
        }
    }

    /// The current timeline frame showing what `analysisFrame` showed when the
    /// run started, or nil when that footage is no longer on the timeline.
    func timelineFrame(
        forAnalysisFrame analysisFrame: Int,
        in clips: [AISSProjectMappedClip]
    ) -> Int? {
        let current = Self.videoSpans(in: clips)
        if Self.sameFrames(Self.merged(current), anchorLayout) { return analysisFrame }
        guard let origin = anchor.first(where: {
            $0.timelineStartFrame <= analysisFrame && analysisFrame < $0.timelineEndFrame
        }) else { return nil }
        let sourceFrame = origin.sourceStartFrame + FrameClockSync.frameCount(
            duration: FrameClockSync.time(
                for: analysisFrame - origin.timelineStartFrame, fps: timelineFPS
            ),
            fps: FrameClockSync.normalizeFPS(origin.fps)
        )
        guard let target = current.first(where: {
            $0.sourceInstanceID == origin.sourceInstanceID
                && $0.sourceStartFrame <= sourceFrame && sourceFrame < $0.sourceEndFrame
        }) else { return nil }
        let frame = target.timelineStartFrame + FrameClockSync.frame(
            for: FrameClockSync.time(
                for: sourceFrame - target.sourceStartFrame,
                fps: FrameClockSync.normalizeFPS(target.fps)
            ),
            fps: timelineFPS
        )
        return min(max(target.timelineStartFrame, frame), target.timelineEndFrame - 1)
    }

    private static func isVideo(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video || clip.timelineTrackType == "video"
    }

    private static func videoSpans(in clips: [AISSProjectMappedClip]) -> [Span] {
        clips.filter(isVideo).map {
            Span(
                sourceInstanceID: $0.sourceInstanceID,
                sourceStartFrame: $0.sourceStartFrame,
                sourceEndFrame: $0.sourceEndFrame,
                timelineStartFrame: $0.timelineStartFrame,
                timelineEndFrame: $0.timelineEndFrame,
                fps: $0.fps,
                isDeleted: $0.isDeleted
            )
        }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
    }

    /// A hidden clip keeps its frames, so hiding one moves no analysis frame.
    private static func sameFrames(_ lhs: [Span], _ rhs: [Span]) -> Bool {
        func visible(_ spans: [Span]) -> [Span] {
            merged(spans.map {
                Span(
                    sourceInstanceID: $0.sourceInstanceID,
                    sourceStartFrame: $0.sourceStartFrame,
                    sourceEndFrame: $0.sourceEndFrame,
                    timelineStartFrame: $0.timelineStartFrame,
                    timelineEndFrame: $0.timelineEndFrame,
                    fps: $0.fps,
                    isDeleted: false
                )
            })
        }
        return visible(lhs) == visible(rhs)
    }

    /// Joins pieces that continue each other in both source and timeline, so a
    /// split alone (analysis or manual) leaves the layout unchanged.
    private static func merged(_ spans: [Span]) -> [Span] {
        var result: [Span] = []
        for span in spans {
            if let last = result.last,
               last.sourceInstanceID == span.sourceInstanceID,
               last.isDeleted == span.isDeleted,
               last.sourceEndFrame == span.sourceStartFrame,
               last.timelineEndFrame == span.timelineStartFrame {
                result[result.count - 1] = Span(
                    sourceInstanceID: last.sourceInstanceID,
                    sourceStartFrame: last.sourceStartFrame,
                    sourceEndFrame: span.sourceEndFrame,
                    timelineStartFrame: last.timelineStartFrame,
                    timelineEndFrame: span.timelineEndFrame,
                    fps: last.fps,
                    isDeleted: last.isDeleted
                )
            } else {
                result.append(span)
            }
        }
        return result
    }
}
