import CoreGraphics
import Foundation

/// Owner-approved commercial-NLE UX candidate: playhead page-jump follow.
///
/// The legacy playback-follow path re-centers the viewport on the playhead
/// every playback tick (`followPlayheadCentered`), recomputing and writing a
/// new content offset at display rate — expensive on low-end devices. The
/// page-jump mode instead lets the playhead travel across a static viewport
/// and only re-scrolls when it reaches a trailing safe-band edge, jumping so
/// the playhead lands back at the leading inset (a fresh "page"), the way
/// Final Cut / Premiere page-scroll during playback.
///
/// Landed dark (default off) behind a launch-frozen flag so the manager can
/// device-proof the low-end CPU win before flipping it on. Set
/// `AISS_TIMELINE_PAGE_JUMP_FOLLOW=1` to enable without a rebuild.
nonisolated enum TimelinePlaybackFollowPolicy {
    nonisolated static let defaultUsesPageJumpFollow = false

    /// Launch-resolved freeze (slice-0a convention): consumed inside the
    /// per-tick playback-follow handler, so parsed from the environment once
    /// (static let once-init) rather than every frame.
    nonisolated static let usesPageJumpFollow: Bool = {
        guard let rawValue = getenv("AISS_TIMELINE_PAGE_JUMP_FOLLOW") else {
            return defaultUsesPageJumpFollow
        }
        switch String(cString: rawValue).lowercased() {
        case "0", "false", "no", "off":
            return false
        case "1", "true", "yes", "on":
            return true
        default:
            return defaultUsesPageJumpFollow
        }
    }()

    /// Fraction of the viewport width kept ahead of the playhead after a
    /// page jump (where the playhead lands going forward).
    nonisolated static let leadingInsetRatio: CGFloat = 0.12

    /// Fraction of the viewport width kept behind the trailing edge before a
    /// forward page jump triggers.
    nonisolated static let trailingInsetRatio: CGFloat = 0.06

    /// Resolves the content offset for a page-jump playback follow, or `nil`
    /// when the playhead is still inside the safe band and the viewport
    /// should not move at all (the CPU win: no per-tick offset writes).
    ///
    /// Returns a clamped content offset only when the playhead has reached a
    /// safe-band edge:
    /// - past the trailing (right) edge → jump so it lands at the leading
    ///   inset, revealing a fresh page ahead (forward playback)
    /// - before the leading (left) edge → jump so it lands at the trailing
    ///   inset, revealing a fresh page behind (reverse playback / seek back)
    nonisolated static func pageJumpContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        currentContentOffsetX: CGFloat,
        playheadContentX: CGFloat,
        leadingInsetRatio: CGFloat = leadingInsetRatio,
        trailingInsetRatio: CGFloat = trailingInsetRatio
    ) -> CGFloat? {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        guard resolvedContentWidth > resolvedViewportWidth else {
            // Content fits the viewport — nothing to scroll.
            return nil
        }
        guard playheadContentX.isFinite, currentContentOffsetX.isFinite else {
            return nil
        }

        let leadingInset = clampedInset(leadingInsetRatio, viewportWidth: resolvedViewportWidth)
        let trailingInset = clampedInset(trailingInsetRatio, viewportWidth: resolvedViewportWidth)
        let leftBand = leadingInset
        let rightBand = max(leftBand, resolvedViewportWidth - trailingInset)

        let playheadScreenX = playheadContentX + currentContentOffsetX

        if playheadScreenX >= leftBand && playheadScreenX <= rightBand {
            // Still inside the safe band: keep the viewport still.
            return nil
        }

        // Reverse exit lands at the trailing inset; forward exit at leading.
        let targetScreenX = playheadScreenX < leftBand
            ? max(leftBand, resolvedViewportWidth - trailingInset)
            : leadingInset
        let requestedOffset = targetScreenX - playheadContentX
        let clampedOffset = TimelineViewportState.clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: requestedOffset
        )
        // If clamping pins us to the same offset (already at a boundary),
        // avoid a redundant write.
        return clampedOffset == currentContentOffsetX ? nil : clampedOffset
    }

    private nonisolated static func clampedInset(
        _ ratio: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let safeRatio = ratio.isFinite ? min(max(0, ratio), 0.5) : 0
        return viewportWidth * safeRatio
    }
}
