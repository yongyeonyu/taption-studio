## 2026-06-12 release-owner seam split batch

1. Split `ios/Taption/UX/Common/EditorInterfaceSettings.swift` into dedicated files for locale catalog, settings model, chrome palette, and text-scale helpers while keeping the same public API surface.
2. Split `ios/Taption/UI/Release/TimelineTrackpadView.swift` into a SwiftUI owner file plus separate touch-surface and touch-engine files so gesture state handling no longer lives beside the view body.
3. Split `ios/Taption/UI/Common/SharedEditorViews.swift` into narrower files for bottom-menu components, home views, popup views, and shared chrome primitives without changing any visible UI behavior.
4. Split `ios/Taption/UI/Release/ContentViewModel+Export.swift` and `ios/Taption/UI/Release/ContentViewModel+Import.swift` into smaller extension files grouped by save/export, playback/timeline, fixture-forcing, import-batch, and project-loading ownership.
5. Prove the batch with the smallest compile-focused validation that exercises the new file graph without broad simulator coverage.

## 2026-06-12 ads refactor

1. Move launch-interstitial, ad preload/logging, and exit-session ad presentation helpers out of `ios/Taption/UI/Release/ContentViewModel+Monetization.swift` into a dedicated ad-focused extension file.
2. Keep premium purchase/restore, feature-access refresh, and internal build configuration logic in the monetization extension so behavior stays unchanged while ownership becomes clearer.
3. Prove the refactor with the smallest compile-focused validation against the iOS scheme after the file split lands.

## 2026-06-12 warning cleanup

1. Remove the `Timer` sendability warning in `ios/Taption/Core/Release/Speech/VoiceSegmentSpeechInput.swift` by keeping timer teardown on the main-actor-owned path instead of hopping through an async closure.
2. Re-run the smallest compile-focused build and check whether any project warnings remain in the current build configuration.

## 2026-06-12 gap boundary diamond hotfix

1. Treat `gap + subtitle` boundaries as detached for timeline boundary-handle purposes so diamond handles do not appear beside silence segments.
2. Keep ordinary diamond behavior only for touching subtitle-to-subtitle boundaries, preserving arrow-based editing for detached/gap cases.
3. Prove the change with focused `SubtitleTimelineRowsTests` and `ContentViewModelTests+Edit` coverage around gap-adjacent boundaries.

## 2026-06-12 subtitle and silence function cleanup

1. Split `ContentViewModel+SubtitleEdit.swift` into narrower ownership files so subtitle-segment mutations and silence-segment mutations no longer live in the same extension block.
2. Keep shared lookup, undo/history, and selection helpers in the existing file while moving subtitle-only and silence-only edit functions into dedicated files without behavior changes.
3. Prove the refactor with a compile-focused build and focused `ContentViewModelTests+Edit` cases covering moved subtitle/silence operations.

## 2026-06-12 keyboard focus hotfix

1. Relax subtitle-segment editor floating overlay downward clamp so the move handle can travel lower while staying above the iPad software keyboard boundary.
2. Keep subtitle-editor entry locked until the target text view actually gains focus, so stray blur/keyboard-hide events cannot cancel edit mode immediately after entry.
3. Update focused unit tests and add lessons learned entries for both regressions.

## 2026-06-12 gap-close boundary merge popup hotfix

1. Promote exact detached-gap closure on `singleEdge` boundary adjustments into a merge proposal instead of mutating into an attached push state.
2. Preserve ordinary attached-boundary push behavior for already-touching subtitles and keep `singleEdgeMove` gap-closing behavior unchanged.
3. Add focused tests for exact gap-end popup triggering and multi-covered proposal growth across a detached silence gap.

## 2026-06-12 subtitle editor focus transfer hotfix

1. Stop stale subtitle-editor blur/unregister callbacks from older `UITextView` instances from tearing down a newer edit session for the same segment.
2. Keep rapid floating-arrow navigation inside subtitle-editor mode by ignoring blur events when a newer active registration is already present.
3. Add focused controller tests for same-segment reentry / stale unregister handling and document the lesson.

## 2026-06-12 timeline floating keyboard drag hotfix

1. Keep the editor canvas from shrinking under the software keyboard during timeline subtitle text editing so the floating keyboard overlay can use the full non-keyboard screen height.
2. Move the keyboard-safe-area ignore rule into a small shared helper so subtitle-editor and timeline edit modes follow the same contract.
3. Add focused policy tests and document the timeline-mode clamp regression.

## 2026-06-12 xcode log minimization

1. Route the commonly used `ios/Scripts` build, test, install, archive, and snapshot flows through a shared quiet `xcodebuild` wrapper so terminal output stays short while full logs still land under `Reports/Logs/`.
2. Keep failure diagnosis intact by tailing only the last error-relevant lines when `xcodebuild` fails instead of streaming full build logs on every success path.
3. Update AGENTS and validation docs so direct `xcodebuild` examples and preferred scripts reflect the new low-noise contract.

## 2026-06-12 subtitle segment root cleanup

1. Replace the current silence-row delete hotpatch path with one neighbor-aware contract that handles middle, leading, and trailing gap rows from `timelineSubtitles` without relying on ad hoc raw-array fallbacks.
2. Centralize repeated segment cleanup work such as selection/voice-recording reset and renumbering so subtitle-segment and silence-segment edits stop duplicating the same post-mutation steps.
3. Prove the cleanup with focused `ContentViewModelTests+Edit` coverage for middle-gap deletion plus new leading/trailing gap deletion regression tests.

## 2026-06-12 release closeout

1. Reconcile release metadata truth across `AppStoreProductPageCopy.swift`, release notes, and the current public support/privacy URLs so App Store copy no longer points at dead hostnames or stale store naming.
2. Remove obvious release-closeout warning noise that still appears in focused test runs when the fix is narrow and low-risk, starting with main-actor isolation warnings in help metadata tests.
3. Re-run the smallest focused tests for the touched metadata/help paths, then perform version validation, archive/export/upload, and connected-iPad install on the exact `01.00.00 (25)` release lane.
