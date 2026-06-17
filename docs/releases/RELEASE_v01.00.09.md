# RELEASE v01.00.09

Release date: 2026-06-16
Phase: IOS_EDITOR_RELEASE_V01_00_09
Base branch: `main`
Immediately previous release: `v01.00.08`
Release app version: `01.00.09`
Document version: `01.00.09-ios`
TestFlight build number: `42`

## Summary

v01.00.09 is the aggressive refactor-and-review release pass for the first
public iPad editor. The public product scope does not expand in this batch.
Instead, the release hardens the architecture cutline, replaces scattered edit
flags with one editing-session truth, and closes public-path task ownership so
touch and keyboard interaction stay responsive under focus transfer and teardown.

## Highlights

- **Editing-session consolidation**:
  - Rebuilt `EditorMode` around `EditorEditingSession` so selected segment,
    active editing target, focus acquisition/transfer, and keyboard-navigation
    retention live in one coherent state value.
  - Updated `EditorCanvasView` keyboard/focus flow to keep that session value as
    the owner path during row changes and fast focus transfer.

- **Common / Release / Beta cutline cleanup**:
  - Added `ProductSurfaceGatingPolicy` as the runtime visibility owner for
    public-release vs beta/internal features.
  - Moved voice-script special navigation, speaker-settings visibility, UHD
    controls, and internal-surface checks behind explicit gating policy helpers.
  - Kept beta/internal features gated; no new beta surface was promoted into the
    public `01.00.09` release contract.

- **Lifetime and responsiveness pass**:
  - Replaced remaining public-path `Task.detached` usage in waveform loaders,
    speech-region loaders, and voice-recording export work so cancellation
    follows the real owner task.
  - Preserved the shortest owner path for edit-mode focus/keyboard interaction
    while keeping heavy async media work off the main actor.
  - Kept edit-mode segment surface pan from force-recentering the global
    timeline viewport; dragging another subtitle segment while inline editing
    now preserves the current zoomed viewport unless the target frame actually
    needs a keep-visible reveal.

- **File-boundary restructuring**:
  - Split `AppUIStrings.swift` into smaller domain files for help, internal
    settings, Luma, timeline trackpad, and video-info strings.
  - Kept the split inside the `Common` boundary rather than merging unrelated
    release/beta owners.

## Findings Classification

- **release-now**
  - editing-session state drift across selection/focus/navigation flags
  - scattered public/beta gating checks in view/action owners
  - public-path detached tasks that broke cancellation/teardown ownership
  - oversized common strings owner with mixed domain navigation cost
- **release-safe-later**
  - deeper physical breakup of `ContentViewModel` into session objects
  - additional long-file seam work in `VideoTimelinePanels` and beta export
    owners after the release gate
- **post-release**
  - broader beta/export productization cleanup and public-scope expansion

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/FeatureAccessResolverTests -only-testing:TaptionTests/EditorCanvasActionsTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeSegmentSurfacePanKeepsViewportOffCenter -parallel-testing-enabled NO -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -packageAuthorizationProvider netrc build -quiet`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated for this release.
