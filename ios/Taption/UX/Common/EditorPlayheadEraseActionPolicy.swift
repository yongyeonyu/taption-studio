import Foundation

/// Decides which target modes of the transport eraser button (right of the
/// scissors) can run, given what the playhead is on.
///
/// The menu offers two destructive one-shot actions — delete the NLE clip
/// segment at the playhead, or delete the subtitle segment at the playhead.
/// Each target only wires an existing delete command, so its availability
/// mirrors that command's own guards:
/// - clip delete no-ops on a single-clip timeline
///   (`ContentViewModel+NLEClipDeletion`), so it needs `clipCount > 1`;
/// - both need a target spanning the current frame, matching the scissors'
///   transport-level `isVideoLoaded` gate.
/// Pure/device-free so it can be unit-tested without the editor view tree.
nonisolated enum EditorPlayheadEraseActionPolicy {
    nonisolated struct Resolution: Equatable, Sendable {
        /// Whether "delete clip segment" is offered enabled.
        let isClipDeleteEnabled: Bool
        /// Whether "delete subtitle segment" is offered enabled.
        let isSubtitleDeleteEnabled: Bool

        /// Whether at least one eraser target can run at the playhead.
        var hasAvailableAction: Bool {
            isClipDeleteEnabled || isSubtitleDeleteEnabled
        }
    }

    /// Resolve only after giving a caption at this frame priority. A lone
    /// empty track can be split, but has nothing to absorb a deletion.
    static func vacancy(
        in rows: [SubtitleSegment], frame: Int, fps: Double, forSplit: Bool
    ) -> SubtitleSegment? {
        guard forSplit || rows.count > 1 else { return nil }
        return rows.first { row in
            guard row.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
            let inside = forSplit ? frame > range.lowerBound : frame >= range.lowerBound
            return inside && frame < range.upperBound
        }
    }

    /// - Parameters:
    ///   - isVideoLoaded: whether a video is loaded (transport-level gate).
    ///   - clipCount: number of NLE timeline clips (clip delete needs > 1).
    ///   - hasClipAtPlayhead: an NLE clip spans the current frame.
    ///   - hasSubtitleAtPlayhead: a caption or closable gap spans the current frame.
    static func resolve(
        isVideoLoaded: Bool,
        clipCount: Int,
        hasClipAtPlayhead: Bool,
        hasSubtitleAtPlayhead: Bool
    ) -> Resolution {
        Resolution(
            isClipDeleteEnabled: isVideoLoaded && clipCount > 1 && hasClipAtPlayhead,
            isSubtitleDeleteEnabled: isVideoLoaded && hasSubtitleAtPlayhead
        )
    }
}
