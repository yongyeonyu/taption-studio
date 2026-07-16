import Foundation

/// Owner B2: resolves the start/end time labels a subtitle editor row shows.
///
/// Two independent switches drive it:
/// - visibility: the start cell can be hidden, and the end cell only shows when
///   the start is also shown (cascade — "끝 단독 불가");
/// - format: each visible cell reads as a wall clock (`mm:ss[.cc]`) or as an
///   absolute frame number.
/// Returning `nil` for a cell means "do not render it", so the row can collapse
/// the divider / whole column without duplicating the branching.
nonisolated enum SubtitleRowTimeLabelPolicy {
    nonisolated struct Display: Equatable, Sendable {
        var startText: String?
        var endText: String?

        var showsAnyLabel: Bool { startText != nil || endText != nil }
        var showsDivider: Bool { startText != nil && endText != nil }
    }

    nonisolated static func display(
        startSeconds: TimeInterval,
        endSeconds: TimeInterval,
        fps: Double,
        showsStart: Bool,
        showsEnd: Bool,
        format: EditorInterfaceSettings.SubtitleTimeDisplayFormat,
        includesCentiseconds: Bool
    ) -> Display {
        // The end never stands alone (cascade); resolve it against the start.
        let resolvedShowsEnd = showsStart && showsEnd
        return Display(
            startText: showsStart
                ? label(forSeconds: startSeconds, fps: fps, format: format, includesCentiseconds: includesCentiseconds)
                : nil,
            endText: resolvedShowsEnd
                ? label(forSeconds: endSeconds, fps: fps, format: format, includesCentiseconds: includesCentiseconds)
                : nil
        )
    }

    nonisolated static func label(
        forSeconds seconds: TimeInterval,
        fps: Double,
        format: EditorInterfaceSettings.SubtitleTimeDisplayFormat,
        includesCentiseconds: Bool
    ) -> String {
        switch format {
        case .clock:
            return SubtitleTimeEditing.displayString(for: seconds, includesCentiseconds: includesCentiseconds)
        case .frame:
            let frame = FrameClockSync.frame(for: seconds, fps: fps, mode: .nearest)
            return String(frame)
        }
    }
}
