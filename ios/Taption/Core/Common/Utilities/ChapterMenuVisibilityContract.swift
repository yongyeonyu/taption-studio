import Foundation
import FinalierProjectFormatKit

/// Owner 07-29: the chapter menu used to hide itself.
///
/// The bottom-menu chapter entry was gated on `canExportYouTubeChapters` —
/// "does any marker already carry a chapter title" — so the only way to see the
/// chapter menu was to have already made a chapter, and the only way to learn
/// what a chapter *is* was that menu. Discovery was circular: the owner knew the
/// feature shipped and still could not find it.
///
/// The fix is to keep two different questions apart:
///   * `showsChapterMenu` — should the entry point exist? Always yes. An entry
///     point may never depend on the feature behind it having been used.
///   * `hasExportableChapters` — is there anything to copy out / list? That is
///     marker-derived and still gates the *export*, never the menu.
///
/// Pure and `nonisolated` so both halves are unit-testable without a view model.
nonisolated enum ChapterMenuVisibilityContract {
    /// The bottom-menu chapter entry is unconditional.
    ///
    /// Deliberately a constant rather than an inlined `true` at the call sites:
    /// it gives the regression test something to pin, and it documents that the
    /// unconditional-ness is a decision, not an oversight.
    nonisolated static let showsChapterMenu = true

    /// Whether at least one marker carries a chapter title, i.e. whether the
    /// chapter list has rows and the YouTube block has lines. Never gates menu
    /// visibility — only what the menu's actions can actually produce.
    nonisolated static func hasExportableChapters(_ markers: [TimelineMarker]) -> Bool {
        markers.contains { $0.hasChapterTitle }
    }

    /// Title for the empty state's "add a chapter here" action, numbered after
    /// the chapters that already exist so repeated taps never collide.
    /// `prefix` arrives localized from the call site.
    nonisolated static func nextDefaultChapterTitle(
        prefix: String,
        existing markers: [TimelineMarker]
    ) -> String {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? TaptionChapterTextCodec.defaultTitlePrefix : trimmed
        let chapterCount = markers.filter { $0.hasChapterTitle }.count
        return "\(base) \(chapterCount + 1)"
    }
}
