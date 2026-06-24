# RELEASE v01.00.15

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_15
Base branch: `main`
Immediately previous release: `v01.00.14`
Release app version: `01.00.15`
Document version: `01.00.15-ios`
TestFlight build number: `65`

## Summary

v01.00.15 build 65 is the subtitle boundary-crossing and keyboard-hide recovery
checkpoint on top of the Metal timeline primitive, Phase 8 playback metric, and
zoomed-playback playhead invariant line for the Taption iPad subtitle editor.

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

- **Build 59 playback and waveform coalescing**:
  - Coalesces duplicate playback active-subtitle sync work so same-frame ticks do
    not repeatedly publish unchanged selection state.
  - Skips no-op playhead snapped writes during playback and seek paths to reduce
    unnecessary `@Published` invalidation.
  - Buckets detailed waveform memo keys by visible column range so sub-column
    playback jitter can reuse computed columns.
  - Adds feature-flag coverage for on-demand timeline handles and chrome
    overlays while preserving the SwiftUI fallback backend.

- **Build 60 Metal timeline validation checkpoint**:
  - Enables the render-only subtitle drag preview path by default so direct
    boundary, segment, and selection drag previews can feed timeline packets
    without mutating source subtitles until release.
  - Adds packet primitives for VAD silence fills, highlighted boundary arrows,
    merge-preview diamonds, and shared on-demand handle/chrome ownership.
  - Preserves the default SwiftUI timeline backend. Metal remains feature
    flagged because simulator Phase 8 metrics show lower CPU p95 but do not yet
    satisfy the frame-drop default-switch criteria across 11-inch and 13-inch
    simulator runs.

- **Build 61 Metal drawable guard checkpoint**:
  - Keeps Metal feature-flagged while hardening `MTKView` lifecycle drawing so
    oversized timeline surfaces are clamped before requesting a drawable.
  - Adds automation-only fixture zoom override and focused unit coverage for
    zero-sized and oversized Metal drawable guards.

- **Build 62 VAD cache race checkpoint**:
  - Packages the post-build-61 VAD speech-region async cache race fix so
    concurrent same-file speech extraction requests share one in-flight task
    before falling back to cached project/VAD results.
  - Adds the latest Jammini QA mapping for remaining functional regression gates
    around launch ads, merge/overwrite/split behavior, boundary drag, diamond
    move, and normal/edit mode separation.

- **Build 63 playback metric and invariant checkpoint**:
  - Adds automation-only timeline render diagnostics for viewport/content
    positions and playhead tail bounds.
  - Adds a zoomed playback UI smoke that verifies the playhead stays visually
    center-locked, the tail bounds remain non-collapsed, and the shared timeline
    content offset moves while playback advances.
  - Records the latest 11-inch and 13-inch playback metric UITest samples and
    keeps Metal feature-flagged because simulator results still do not show a
    stable default-backend win across both iPad sizes.

- **Build 64 boundary chrome regression patch**:
  - Removes the compressed-restore fallback that could empty timeline render
    block arrays when many segments are visible and content width is near viewport
    width, which could hide boundary arrows/diamonds and break boundary visuals.
  - Keeps handle/chrome ownership and on-demand mounting behavior intact while
    ensuring segment bodies and boundary primitives are always available for
    layout and input routing in the SwiftUI backend path.
  - Restores the Metal/UIKit input-overlay boundary route by treating subtitle
    track overlay touches as content-space input, keeping active captured touches
    marked as captured through terminal phases, and making automation boundary
    points follow the latest render-packet content offset.

- **Build 65 boundary crossing and keyboard-hide recovery**:
  - Keeps subtitle track block caching stable during active boundary drag by
    applying preview frame ranges on top of the cached base collection instead
    of rebuilding blocks for every drag frame.
  - Keeps attached diamond handle keys stable while preview ranges temporarily
    separate adjacent segment boundaries.
  - Lets explicit edit-mode keyboard hide complete before recent/pending
    timeline focus preservation can keep the editor in keyboard-retention mode.
  - Adds boundary handle event-gap diagnostics for the next real iPad log pass.

## Verification

- Build `65` prep verification:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' ...`
    passed for version, boundary-cache, diamond-key, and keyboard-hide focused
    unit tests.
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' ...`
    passed for the same focused unit set.
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' ...`
    passed for default timeline edit interaction and edit-mode keyboard-hide UI
    smoke.
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' ...`
    passed for the same UI smoke set.
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    passed.
- Build `65` TestFlight archive/export/upload:
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-65.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-65.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-65" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  - `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-65/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result for build `65`: `VALID` / `INTERNAL_ONLY`,
    delivery UUID `94ddd2dd-519d-4c81-b926-895690a9c2e3`.
- Build `64` prep verification:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' ...`
    passed in
    `ios/Reports/Logs/simulator-11-inch-release64-focused-20260624.xcresult`.
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' ...`
    passed in
    `ios/Reports/Logs/simulator-13-inch-release64-focused-20260624.xcresult`.
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    passed with log
    `ios/Reports/Logs/generic-ios-build-20260624-build64-release.log`.
- Build `64` TestFlight archive/export/upload:
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-64.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-64.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-64" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  - `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-64/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result for build `64`: `VALID` / `INTERNAL_ONLY`,
    delivery UUID `59f08c8a-8654-454c-a8df-8b6e38f8d2b2`.
- Build `63` prep verification:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
- Build `63` TestFlight archive/export/upload:
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-63.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-63.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-63" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  - `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-63/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result for build `63`: `VALID` / `INTERNAL_ONLY`,
    delivery UUID `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`.
- Boundary regression verification (local):
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet build`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' test -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/boundaryHandleChromeDefersForCompressedRestoreLayout -quiet`
- Build `62` prep verification:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- Build `62` TestFlight archive/export/upload:
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-62.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-62.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-62" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  - `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-62/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result for build `62`: `VALID` / `INTERNAL_ONLY`,
    delivery UUID `29abb853-ab0c-4e7f-856f-16961c985d07`.
- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticLayer -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticLayer -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-61.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-61.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-61" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-61/Taption.ipa" Scripts/upload_testflight.sh`
- App Store Connect result for build `61`: `VALID` / `INTERNAL_ONLY`,
  delivery UUID `a3ef7d60-203d-4e73-bb90-979e6d81c8e0`.
- Previous build `60` result: `VALID` / `INTERNAL_ONLY`, delivery UUID
  `b9de9b4d-2468-45f0-aa69-f1743178e46a`.

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- TestFlight upload proof is package/delivery proof only. Playback, project
  restore, touch smoothness, and edit-mode behavior still require direct app
  session evidence when a new device repro is reported.
