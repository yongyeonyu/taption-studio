import Foundation

/// Decides which actions of the transport "eraser" menu (right of the
/// scissors) are enabled, given what the playhead is on.
///
/// The menu offers two destructive one-shot actions — delete the NLE clip
/// segment at the playhead, or delete the subtitle segment at the playhead.
/// Each action only wires an existing delete command, so its availability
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

        /// The eraser menu button itself dims only when neither action can run.
        var isMenuEnabled: Bool {
            isClipDeleteEnabled || isSubtitleDeleteEnabled
        }
    }

    /// - Parameters:
    ///   - isVideoLoaded: whether a video is loaded (transport-level gate).
    ///   - clipCount: number of NLE timeline clips (clip delete needs > 1).
    ///   - hasClipAtPlayhead: an NLE clip spans the current frame.
    ///   - hasSubtitleAtPlayhead: a non-gap subtitle segment spans the current frame.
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
