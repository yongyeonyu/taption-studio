# RELEASE v01.00.08

Release date: 2026-06-16
Phase: IOS_EDITOR_RELEASE_V01_00_08
Base branch: `main`
Immediately previous release: `v01.00.07`
Release app version: `01.00.08`
Document version: `01.00.08-ios`
TestFlight build number: `41`

## Summary

v01.00.08 is the release-critical cleanup and stability closeout after the
unified iPad editor work. The main focus is not a new visible workflow: it
hardens lifecycle ownership, removes stale callback paths, modernizes remaining
AVFoundation export/import seams, and keeps the current touch/keyboard editor
surface responsive under rapid focus changes, teardown, and device rotation.

Build 41 replaces the temporary LOCK retention path with a simpler edit-mode
keyboard contract: the landscape subtitle-segment surface now lifts above the
software keyboard, normal portrait special controls stay compact instead of
stretching, and edit-mode `<<` / `>>` now reuse the centered recentering path
instead of a separate floating-retention workaround.

## Highlights

- **Code review and cleanup closeout**:
  - Removed dead floating keyboard overlay code now superseded by the special
    button and text-input navigation path.
  - Reduced release-source warning owners by isolating pure DTO/policy/value
    types from main-actor-only UI state.
  - Confirmed remaining release warning ownership is external framework-side
    rather than app-source cleanup debt.

- **Lifecycle and memory hardening**:
  - Closed stale callback/timer/work-item paths for editor text input,
    global keyboard shortcuts, touch-widget repeat actions, boundary handles,
    and viewport scrubbing overlays.
  - Cancelled active AV1 transcode work from `ContentViewModel` teardown and
    tightened partial-output cleanup.
  - Scoped home-banner retry and orientation observer lifetimes to their owning
    view/app delegate objects.

- **Export/import modernization**:
  - Migrated AV1, burned-subtitle export, metadata extraction, voice mixdown,
    and export-feasibility probes toward iOS 18 async AVFoundation APIs.
  - Replaced memory-heavy Luma package assembly with a streaming ZIP writer.
  - Preserved non-throwing report contracts where user-facing export checks
    depend on structured failure output.

- **Touch and keyboard responsiveness**:
  - Kept current special-button cursor navigation as the owner path after
    removing the obsolete floating overlay.
  - Reset disappearing touch surfaces so stale long-press, scrub, and repeat
    gestures cannot leak into the next editor session.
  - Kept text focus transfer state and keyboard-hide pending bits scoped to the
    active editor canvas lifetime.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/SubtitleMultilineTextInputViewTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:TaptionTests/TimelineViewportLayoutTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `git diff --check`
- TestFlight upload succeeded for `01.00.08 (40)`:
  delivery UUID `96ce3554-f22e-43a4-aeff-5e285f8c5c5a`, build status `VALID`,
  import status `VALID`, audience `INTERNAL_ONLY`
