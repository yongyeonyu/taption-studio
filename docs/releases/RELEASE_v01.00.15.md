# RELEASE v01.00.15

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_15
Base branch: `main`
Immediately previous release: `v01.00.14`
Release app version: `01.00.15`
Document version: `01.00.15-ios`
TestFlight build number: `58`

## Summary

v01.00.15 build 58 is the render-only subtitle drag preview decoupling
checkpoint for the Taption iPad subtitle editor.

This release packages the latest managed Project browser work, playback/touch
performance-only optimizations, low-risk source/test layout split, local Taption
Agent Harness documentation/validation workflow, project last-edited marker
restore, video-info hit-testing repair, the final drag context caching pass,
low-risk keyboard-preserving video/volume touch cleanup, and the next layer/Metal
timeline rendering groundwork.

## Highlights

- **Managed Project browser**:
  - Main `Project` opens the app-managed project list instead of immediately
    opening an external file picker.
  - External `.aissproj` import remains available as a secondary action inside
    the managed browser.

- **Touch and playback smoothness**:
  - Trackpad touch-point visual publishes are coalesced on the main run loop
    while gesture callbacks remain immediate.
  - Playback refresh clock avoids duplicate anchor resets that can create
    interpolation jitter.
  - Playhead snap candidate lookup uses a cached nearest-boundary index.

- **Large media and VAD preparation**:
  - Offline speech-region extraction reserves duration-based buffers before
    appending energy and detected segment data.

- **Source layout and test ownership**:
  - Low-risk edit/normal/mode/orientation owners now live under explicit
    folders such as `UI/Release/EditMode`, `UI/Release/NormalMode`,
    `UI/Release/Mode`, and `UX/Common/Orientation`.
  - Large test files were split so source/test files stay under the 2,000-line
    ceiling for this batch.

- **Agent Harness**:
  - Adds `docs/AGENT_HARNESS.md` as Taption's clean-room project memory,
    planning, execution, review, and verified-completion router.
  - Adds `ios/Scripts/check_agent_harness.sh` for deterministic workflow
    wiring validation.

- **Build 52 hotfix batch**:
  - Project files persist and restore a red last-edited subtitle marker after
    reopening.
  - Video information popup hit-testing is restored by keeping player chrome
    controls above center-playback touch overlays.
  - Segment, selection, boundary, and diamond drag paths reuse cached frame
    ranges during active gestures to reduce repeated main-thread work.
  - Video keyboard-preserving touch overlays and volume slider delayed cleanup
    paths now close stale touch/interaction state when deactivated or removed.

- **Build 54 Metal migration groundwork**:
  - VAD speech-range snapping/merge is cached outside the waveform Canvas render
    pass.
  - `TimelineRenderPacket` now carries subtitle segment chrome state and
    playhead line/tail/handle primitives for layer/Metal renderers.
  - Metal renderer consumes packet-supplied segment and playhead rect
    primitives, including the playback tail path that prevents clipped tails
    during playback.

- **Build 55 Metal primitive extension**:
  - Waveform columns, VAD speech overlays, ruler ticks, boundary arrows, diamond
    handles, and global canvas visuals now have layer/Metal primitive paths
    behind the existing backend feature flag.
  - The SwiftUI backend remains the default fallback while the Metal path gains
    lifecycle guards, reusable buffers, and focused packet/primitive coverage.

- **Build 56 Metal input pipeline groundwork**:
  - Adds a feature-flagged UIKit timeline input overlay for coalesced and
    predicted touch diagnostics without changing the default SwiftUI backend.
  - Extends timeline render packets with snap, insertion, and input-preview
    primitives so layer/Metal backends can draw the same feedback paths.
  - Keeps predicted input as visual preview only; commit coordinates remain
    based on the actual touch location.

- **Build 57 Metal preview and visibility groundwork**:
  - Adds layer/Metal packet primitives for boundary-drag and merge-preview
    strokes while keeping the default SwiftUI backend unchanged.
  - Keeps boundary arrows, diamonds, and segment border chrome visible around
    pinned silence gaps by expanding on-demand controls to adjacent real
    subtitle segments.
  - Documents the current Phase 7 drag-preview ownership audit in `optimize.md`
    with gesture-manager paths still render-preview-first and direct
    `ContentViewModel` preview helpers left as the next decoupling target.

- **Build 58 render-only drag preview decoupling**:
  - Adds a feature-flagged direct `ContentViewModel` render-only subtitle drag
    preview path so segment move, selection move, boundary drag, and gap-close
    previews can feed the timeline packet without mutating the source subtitle
    model before release.
  - Clears render-only preview rows before merge, overwrite, delete, and editor
    exit commits so popup actions keep the timeline packet aligned with the
    committed subtitle source.
  - Keeps the new direct path disabled by default while focused tests prove
    preview rows, undo registration, snap behavior, and merge/overwrite cleanup.

## Verification

- `git diff --check`
- `cd ios && Scripts/check_agent_harness.sh`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveFeedsTimelineRenderPacketPreviewState -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSelectionMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/mergeSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/ContentViewModelTests/overwriteSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TaptionTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-58.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-58.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-58" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-58/Taption.ipa" Scripts/upload_testflight.sh`
- App Store Connect result for build `58`: `VALID` / `INTERNAL_ONLY`,
  delivery UUID `5d742d9a-e939-4412-9935-381b008d8834`.
- Previous build `57` result: `VALID` / `INTERNAL_ONLY`, delivery UUID
  `0000a1d8-c6fc-4eb9-8753-6321db1d59b0`.

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- TestFlight upload proof is package/delivery proof only. Playback, project
  restore, touch smoothness, and edit-mode behavior still require direct app
  session evidence when a new device repro is reported.
