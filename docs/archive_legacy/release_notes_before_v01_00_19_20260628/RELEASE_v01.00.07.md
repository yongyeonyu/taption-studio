# RELEASE v01.00.07

Release date: 2026-06-15
Phase: IOS_EDITOR_RELEASE_V01_00_07
Base branch: `main`
Immediately previous release: `v01.00.06`
Release app version: `01.00.07`
Document version: `01.00.07-ios`
TestFlight build number: `37`

## Summary

v01.00.07 hardens the iPad subtitle editor around four seams that were still
too fragile for release: AV1 import handling, unified subtitle/gap editing,
single-gap boundary behavior, and rapid subtitle-editor focus movement. AV1
inputs now route through an explicit HEVC transcode prompt instead of the
removed software-playback path, and successful conversions can best-effort save
an `_HEVC` sibling file next to the original source. The subtitle side panel
and segment editor now share one edit-mode flow with one four-way floating pad,
gap rows stay in the same navigation chain as ordinary subtitles, and repeated
up/down navigation no longer stacks overlapping focus transfers.

## Highlights

- **AV1 import compatibility**:
  - Removed the unstable AV1 software-playback runtime path.
  - Added an import-time HEVC (H.265) transcode prompt for AV1 media and kept
    source geometry/frame-rate preservation in the transcode path.

- **Unified subtitle and gap editing**:
  - Routed subtitle panel editing into the same timeline segment-edit mode.
  - Standardized the floating keyboard navigation overlay to one shared
    up/down/left/right pad.
  - Kept gap rows in the edit/focus chain so silence rows behave like ordinary
    editable neighbors.

- **Subtitle editor navigation hardening**:
  - Coalesced rapid `up/down` focus moves so only the newest destination is
    committed after the current first-responder transfer finishes.
  - Prevented keyboard-hide races from demoting edit mode during legitimate
    focus transfer.
  - Kept the floating pad off the subtitle-segment surface so timeline touches
    remain reachable during editing.

- **AV1 conversion result retention**:
  - Kept the editor loading the temp compatibility HEVC asset after conversion.
  - Added a best-effort same-folder `_HEVC` sibling copy with numbered collision
    fallback and non-fatal failure logging.
  - Moved the AV1 -> H.265 pipeline behind a Core service boundary so a future
    standalone converter app can reuse the conversion engine without editor UI
    state.

- **Silence-gap movement hardening**:
  - Preserved single-gap boundary attachment even when general magnet snapping
    is disabled.
  - Removed stale overwrite expectations where a one-gap close should snap to
    the silence boundary instead of deleting the next subtitle.
  - Restored generated-gap delete behavior so deleting a timeline-only silence
    row resolves through neighboring subtitles instead of silently doing
    nothing.

- **Build 36 editor responsiveness update**:
  - Let rapid floating-pad `up/down` taps advance from the queued destination
    instead of waiting for the previous focus shield to drain.
  - Let the currently edited subtitle segment receive body-drag gestures by
    keeping its tap/add overlays out of the drag path.
  - Raised global-canvas drag priority so timeline scrubbing stays reachable
    while subtitle text editing is active.

- **Build 37 subtitle edit-mode coordinator rewrite**:
  - Replaced repeated physical text-focus transfers during floating-pad
    `up/down` navigation with a gap-inclusive subtitle index cache and deferred
    final text focus acquisition.
  - Split active edit-row ownership from forced `UITextView` focus so rapid
    navigation cannot let stale blur/unregister events demote edit mode.
  - Made subtitle-track body dragging during edit mode a viewport pan only;
    direct boundary handles, diamonds, and whole-segment body move gestures stay
    disabled while text edit mode is active.
  - Added visible pressed-state feedback and light haptics to floating
    directional buttons.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -quiet`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UX/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/UX/TimelineTrackpadGesturePolicyTests -only-testing:TaptionTests/UX/TouchWidgetPopupRoutingTests -quiet`
