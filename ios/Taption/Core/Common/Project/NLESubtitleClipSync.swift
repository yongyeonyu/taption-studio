import Foundation

/// Source-frame-anchored, clip-relative subtitle placement math for
/// `clip-trim-editing-and-subtitle-clip-relative-sync`.
///
/// A subtitle is anchored by **which spoken words** it covers — a source-frame
/// range — not by an absolute timeline position. Its on-timeline position and
/// its FCPXML clip-local `offset` are always *derived* from the owning clip, so
/// move / reorder / ripple-trim never leave a stale absolute position.
///
/// The single primitive is `placements(for:across:)`: it intersects a subtitle's
/// source range with each clip's source range. That one operation covers every
/// resolved owner decision (2026-07-09):
/// - **one-clip ownership**: the clip whose source range contains the subtitle
///   start (`owningClip`);
/// - **split at a cut**: a subtitle overlapping two adjacent same-source clips
///   yields one placement per clip;
/// - **out-of-range on trim = clip to the boundary**: the intersection shortens
///   a straddling subtitle to the clip edge, and a fully-outside subtitle yields
///   no placement.
///
/// Callers compare source frames only within one validated source-instance
/// lineage. A subtitle crossing different source files is sliced at the
/// previous timeline boundary before each slice reaches this primitive.
nonisolated enum NLESubtitleClipSync {
    /// A clip as a half-open source range `[sourceStartFrame, sourceEndFrameExclusive)`
    /// placed on the sequence at `timelineStartFrame` (FCPXML `offset`).
    nonisolated struct Clip: Equatable, Sendable {
        let id: String
        let timelineStartFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrameExclusive: Int

        nonisolated init(
            id: String,
            timelineStartFrame: Int,
            sourceStartFrame: Int,
            sourceEndFrameExclusive: Int
        ) {
            self.id = id
            self.timelineStartFrame = timelineStartFrame
            self.sourceStartFrame = sourceStartFrame
            self.sourceEndFrameExclusive = max(sourceStartFrame, sourceEndFrameExclusive)
        }
    }

    /// A subtitle anchored by the source-frame range of the words it belongs to.
    nonisolated struct SubtitleAnchor: Equatable, Sendable {
        let id: String
        let sourceStartFrame: Int
        let sourceEndFrameExclusive: Int

        nonisolated init(id: String, sourceStartFrame: Int, sourceEndFrameExclusive: Int) {
            self.id = id
            self.sourceStartFrame = sourceStartFrame
            self.sourceEndFrameExclusive = max(sourceStartFrame, sourceEndFrameExclusive)
        }
    }

    /// A subtitle clipped into one owning clip.
    nonisolated struct Placement: Equatable, Sendable {
        let subtitleID: String
        let clipID: String
        /// FCPXML `<title>` `offset` inside its owning `<asset-clip>` (parent-local).
        let clipLocalOffsetFrame: Int
        let durationFrame: Int
        /// Derived sequence position (`clip.offset + clipLocalOffset`).
        let timelineStartFrame: Int
    }

    /// Clip-local offset (FCPXML title `offset`) for a source frame in a clip.
    nonisolated static func clipLocalOffset(sourceFrame: Int, clip: Clip) -> Int {
        sourceFrame - clip.sourceStartFrame
    }

    /// Derived sequence position of a source frame shown through a clip.
    nonisolated static func timelineFrame(sourceFrame: Int, clip: Clip) -> Int {
        clip.timelineStartFrame + (sourceFrame - clip.sourceStartFrame)
    }

    /// The clip that owns a subtitle = the one whose source range contains the
    /// subtitle's **start** frame (resolved decision 2). `nil` if none.
    nonisolated static func owningClip(for subtitle: SubtitleAnchor, clips: [Clip]) -> Clip? {
        clips.first {
            $0.sourceStartFrame <= subtitle.sourceStartFrame
                && subtitle.sourceStartFrame < $0.sourceEndFrameExclusive
        }
    }

    /// One placement per clip whose source range overlaps the subtitle, each
    /// clipped to that clip's source range, ordered by timeline position.
    nonisolated static func placements(for subtitle: SubtitleAnchor, across clips: [Clip]) -> [Placement] {
        clips.compactMap { clip -> Placement? in
            let visibleStart = max(subtitle.sourceStartFrame, clip.sourceStartFrame)
            let visibleEnd = min(subtitle.sourceEndFrameExclusive, clip.sourceEndFrameExclusive)
            guard visibleStart < visibleEnd else { return nil }
            let localOffset = visibleStart - clip.sourceStartFrame
            return Placement(
                subtitleID: subtitle.id,
                clipID: clip.id,
                clipLocalOffsetFrame: localOffset,
                durationFrame: visibleEnd - visibleStart,
                timelineStartFrame: clip.timelineStartFrame + localOffset
            )
        }
        .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
    }

    /// All placements for many subtitles across the clip list, timeline-ordered.
    nonisolated static func placements(for subtitles: [SubtitleAnchor], across clips: [Clip]) -> [Placement] {
        subtitles
            .flatMap { placements(for: $0, across: clips) }
            .sorted {
                $0.timelineStartFrame == $1.timelineStartFrame
                    ? $0.clipID < $1.clipID
                    : $0.timelineStartFrame < $1.timelineStartFrame
            }
    }
}
