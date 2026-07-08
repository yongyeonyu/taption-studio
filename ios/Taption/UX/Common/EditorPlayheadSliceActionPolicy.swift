import Foundation

/// Decides what the transport "scissors" button does and whether it is enabled,
/// given the user's configured slice action and what exists at the playhead.
///
/// The button performs one action chosen in settings — clip cut (split the NLE
/// video clip at the playhead) or subtitle slice (split the subtitle segment at
/// the playhead) — and is disabled when the configured target has nothing to cut
/// at the current frame. Pure/device-free so it can be unit-tested without the
/// editor view tree.
nonisolated enum EditorPlayheadSliceActionPolicy {
    nonisolated struct Resolution: Equatable, Sendable {
        /// The action the button will perform when tapped.
        let target: TimelineSliceEditTarget
        /// Whether the button should be tappable (else shown dimmed).
        let isEnabled: Bool
    }

    /// - Parameters:
    ///   - configuredTarget: the user's setting (`.clip` default).
    ///   - isVideoLoaded: whether a video is loaded (transport-level gate).
    ///   - hasClipAtPlayhead: a splittable NLE clip spans the current frame.
    ///   - hasSubtitleAtPlayhead: a splittable subtitle segment spans the current frame.
    static func resolve(
        configuredTarget: TimelineSliceEditTarget,
        isVideoLoaded: Bool,
        hasClipAtPlayhead: Bool,
        hasSubtitleAtPlayhead: Bool
    ) -> Resolution {
        let targetPresent: Bool
        switch configuredTarget {
        case .clip:
            targetPresent = hasClipAtPlayhead
        case .subtitle:
            targetPresent = hasSubtitleAtPlayhead
        }
        return Resolution(
            target: configuredTarget,
            isEnabled: isVideoLoaded && targetPresent
        )
    }
}
