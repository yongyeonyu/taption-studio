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
