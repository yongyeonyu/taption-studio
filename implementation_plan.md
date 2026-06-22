# 2026-06-22 release 01.00.15 performance harness closeout

## User Request

- Clean the worktree.
- Commit and push to GitHub `main`.
- Bump release version to `01.00.15`.
- Build and upload TestFlight.

## Scope

1. Bundle the current dirty worktree into release `01.00.15 (50)`:
   - managed Project browser follow-up
   - touch responsiveness optimization
   - performance-only playback/VAD optimization
   - source/test layout split
   - Taption Agent Harness docs/script wiring
2. Update release version surfaces:
   - `AppVersion.swift`
   - Xcode `MARKETING_VERSION`
   - Xcode `CURRENT_PROJECT_VERSION`
   - `TaptionTests.swift`
   - `docs/releases/RELEASE_v01.00.15.md`
   - active bootstrap/handoff/versioning docs
3. Verify locally before archive/export/upload.
4. Commit, tag, push `main`, push `v01.00.15`, and confirm clean worktree.

## Guardrails

- Do not add new UI/UX behavior in this release-closeout batch.
- Keep TestFlight upload proof separate from behavior proof.
- Preserve all existing dirty work as owner-requested release content unless a
  direct validation failure forces a narrow fix.
- Jammini review is advisory; Dex owns final release, commit, push, and upload.

## Validation Plan

- `git diff --check`
- `cd ios && Scripts/check_agent_harness.sh`
- `cd ios && Scripts/validate_version.sh`
- focused 11-inch simulator tests for version/project browser/touch surface
- focused 13-inch simulator tests for project browser/touch surface
- generic iOS build
- TestFlight archive/export/upload for `01.00.15 (50)`

## Validation Results

- `git diff --check` passed.
- `cd ios && Scripts/check_agent_harness.sh` passed.
- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.15`.
- 11-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-11inch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-13inch-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/release-01.00.15-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-50.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-50/Taption.ipa`
  - upload: `ios/Reports/Logs/testflight-upload-01.00.15-50.log`
  - App Store Connect: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`

---

# 2026-06-22 Taption Agent Harness adaptation

## Goal

Apply the useful LazyCodex-style operating model to Taption as a clean-room
local workflow, not as an external install or copied agent package.

## Scope

1. Add `docs/AGENT_HARNESS.md` as the Taption source of truth for:
   - project memory
   - planning
   - execution
   - review
   - verified completion
   - local diagnostics
2. Add `ios/Scripts/check_agent_harness.sh` so workflow wiring is verifiable.
3. Link the new harness from `AGENTS.md`, `docs/README.md`,
   `docs/VALIDATION.md`, and `docs/HANDOFF.md`.
4. Keep app UI/UX, product behavior, and source code behavior unchanged.

## Guardrails

- Do not install LazyCodex or OmO in this workspace in this batch.
- Do not copy external prompts, scripts, routing rules, or templates.
- Preserve the existing dirty worktree.
- Keep validation docs-only unless script wiring requires a shell check.

## Validation Plan

- `cd ios && Scripts/check_agent_harness.sh`
- `git diff --check`
- targeted diff review for the new docs/script wiring

## Validation Results

- `cd ios && Scripts/check_agent_harness.sh` passed:
  `Agent harness wiring OK`
- `git diff --check` passed.
- Jammini handoff
  `.agents/sentinel/handoffs/review_project_browser_latency_agent_harness_20260622.md`
  was reviewed. Tiered evidence gates were adopted; always-on Xcode pre-build
  hooks and fixture expansion were deferred because they change developer
  workflow beyond this request.

---

# 2026-06-22 structural refactor toward mode/layer/source separation

## Goal

Refactor the Taption code layout so the project is easier to navigate by:

1. Orientation and mode:
   - landscape
   - portrait
   - edit mode
   - normal mode
2. Source surface:
   - Release
   - Beta
   - Common
3. Layer:
   - UI
   - UX
   - Common/Core

Completion requires the longest source/test code file to be 2,000 lines or less.

## Guardrails

- Preserve existing app UI/UX and behavior while moving or splitting files.
- Prefer extension/file splits before moving app sources between folders.
- Keep Xcode target membership and package/resource behavior verified after every split.
- Do not mix this structural refactor with feature changes.
- Keep unrelated dirty changes intact.

## Current Evidence

- Current branch: `main`
- Current longest source/test file after this pass:
  - `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`: 1,957 lines
- Files over 2,000 lines:
  - none under `ios/Taption` and `ios/TaptionTests` for `*.swift`, `*.m`, `*.h`, `*.c`
- Existing source-surface/layer separation already present:
  - `ios/Taption/Core/{Release,Beta,Common}`
  - `ios/Taption/UI/{Release,Beta,Common}`
  - `ios/Taption/UX/{Release,Beta,Common}`
- Orientation/mode separation now has explicit owner folders for the low-risk slices moved in this pass:
  - `UI/Release/Pad`
  - `UI/Release/Phone`
  - `UI/Release/Landscape/EditMode`
  - `UI/Release/EditMode`
  - `UI/Release/NormalMode`
  - `UI/Release/Mode`
  - `UX/Common/Orientation/Landscape`
  - `UX/Common/Orientation/Portrait`
  - `UX/Common/Mode`
  - `UX/Common/Mode/EditMode`

## Completed In This Refactor Step

1. Split `ContentViewModelTests+Edit.swift`
   - Moved `Edit Part 3` boundary/split/playhead tests into
     `ContentViewModelTests+Boundary.swift`.
   - Result: original file reduced from 2,706 lines to 1,957 lines.
2. Split `SubtitleTimelineRowsTests.swift`
   - Moved single-edge/boundary move tests into
     `SubtitleTimelineRowsSingleEdgeTests.swift`.
   - Result: original file reduced from 2,366 lines to 1,551 lines.
3. Move low-risk app source files into mode/orientation folders
   - `UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`
   - `UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`
   - `UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
   - `UI/Release/Mode/EditorCanvasView+Mode.swift`
   - `UI/Release/Mode/EditorMode.swift`
   - `UI/Release/Mode/VideoTimelinePanels+ModePresentation.swift`
   - `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`
   - `UX/Common/Orientation/Landscape/EditorFrameLayout+LandscapeEditing.swift`
   - `UX/Common/Orientation/Portrait/EditorWidgetLayout+PadPortrait.swift`
   - `UX/Common/Mode/EditMode/EditorWidgetLayout+KeyboardEditing.swift`
   - `UX/Common/Mode/EditorUIMode.swift`
4. Extract normal-mode timeline navigation without behavior changes
   - Moved existing normal playback/scrub navigation functions from
     `EditorCanvasView+Actions.swift` into
     `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`.
   - Function names, call sites, and bodies were preserved.

## Validation So Far

- `git diff --check` passed.
- Focused split tests passed:
  - `ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame`
  - `ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange`
  - `SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping`
  - `SubtitleTimelineRowsTests/singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand`
- Focused mode/folder tests passed:
  - `EditorWidgetLayoutTests`
  - `TimelineTrackpadSurfaceLayoutTests`
  - `EditorUIModeTests`
  - moved split test smoke cases
- 11-inch simulator focused tests passed after the `NormalMode` extraction:
  - `iPad Air 11-inch (M4)`
  - log: `ios/Reports/Logs/refactor-normalmode-11inch-tests-20260622.log`
- 13-inch simulator focused tests passed after the `NormalMode` extraction:
  - `iPad Air 13-inch (M4)`
  - log: `ios/Reports/Logs/refactor-normalmode-13inch-tests-20260622.log`
- Jammini-requested owner checks:
  - `Scripts/validate_version.sh` passed (`Version OK: 01.00.14`).
  - `SubtitleTimelineRowsTests` full suite passed on `iPad Air 11-inch (M4)`.
    log: `ios/Reports/Logs/refactor-completion-11inch-timeline-rows-full-20260622.log`
  - Structural 13-inch suite passed on `iPad Air 13-inch (M4)`, including
    `SubtitleTimelineRowsTests`, split/boundary smoke, snap-cache smoke, mixed
    recent-project smoke, and save-ad smoke.
    log: `ios/Reports/Logs/refactor-completion-13inch-structural-tests-20260622.log`
  - Full `ContentViewModelTests` owner suite was attempted and failed in a
    broader mixed batch, but the failing import/recent-project and monetization
    groups passed when run directly:
    `ios/Reports/Logs/refactor-completion-import-failing-group-20260622.log`,
    `ios/Reports/Logs/refactor-completion-monetization-failing-group-20260622.log`.
    This is tracked as broader suite-state risk, not as a structural move failure.
- Generic iOS build passed:
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - log: `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log`
- Long-file audit passed:
  - no source/test code files over 2,000 lines in `ios/Taption` or `ios/TaptionTests`.

## Closeout Notes

1. Jammini structure audit arrived at
   `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md` with
   `ACCEPT (with caution on PBXProj Membership)`. The membership caution is
   covered by filesystem-synchronized Xcode root groups, 11/13 simulator test
   execution, and generic iOS build proof.
2. Further splitting of large shared host files is intentionally deferred unless a
   future owner request gives a semantic boundary. The remaining root files are
   shared hosts rather than pure landscape/portrait/edit/normal owners.

## Deferred Candidates

- `UI/Release/EditorCanvasView.swift`
  - still a mixed canvas host; do not move until it is split into smaller mode-neutral pieces.
- `UI/Release/VideoTimelinePanels.swift`
  - still shared timeline host; keep in Release root until mode-neutral versus mode-specific parts are clearer.
- `UX/Common/EditorWidgetLayout.swift`
  - shared base layout contracts; leave at common root unless a future split is pure orientation-specific.
