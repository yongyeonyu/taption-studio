# 2026-06-19 code review / refactor discussion with Jammini

## 2026-06-20 11-inch landscape keyboard origin alignment

- Owner path:
  - `EditorFrameLayout+LandscapeEditing.swift`
  - focused `EditorFrameLayoutTests`
  - focused landscape keyboard-edge UI smoke
- Intent:
  - latest 11-inch simulator screenshot shows the landscape-edit frame origin is being resolved below the visible software keyboard edge, so `mainPlayback` drifts behind the keyboard chrome and the bottom edge of the special/video rail feels covered
  - keep the `.landscapeEditing` origin at the horizontal center immediately above the full keyboard frame on both 11-inch simulator and connected-device runs
- Validation gate:
  - `git diff --check`
  - focused `TaptionTests/EditorFrameLayoutTests`
  - focused `TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail`

## 2026-06-20 iPad keyboard hide button miss during refocus churn

- Owner path:
  - `EditorTextInputNavigationController.swift`
  - `KeyboardRetentionResponderView.swift`
  - focused `EditorTextInputNavigationControllerTests`
- Intent:
  - latest connected-iPad automation log `20260620-161934-ipad-keyboard-hide-latest-*` shows no `keyboard_hide` notification when the hide key misses, but repeated `text_view_unregistered_preserved -> keyboard_retention_activated` churn around the same timeline segment
  - keep keyboard retention state for same-segment fast refocus, but stop the hidden retention text field from reclaiming first responder in that shield-only lane so the iPad software keyboard hide key can dismiss reliably
- Validation gate:
  - focused `TaptionTests/EditorTextInputNavigationControllerTests`
  - connected iPad install/log recollect

## 2026-06-20 edit-mode playback keeps keyboard alive

- Owner path:
  - `EditorCanvasView+SubtitleEditorEditMode.swift`
  - `ContentViewModel+PlaybackTimeline.swift`
  - focused `TaptionUITests` edit-mode playback coverage
- Intent:
  - pressing play in edit mode must keep the edit session and software keyboard alive instead of dismissing timeline editing
  - playback toggle should stop using the shared-focus-sync dismiss path for edit mode and preserve playback selection state only as much as needed to keep the active text route stable
- Validation gate:
  - `git diff --check`
  - focused `TaptionUITests` edit-mode playback keyboard scenarios

## 2026-06-20 silence playhead add popup dead lane

- Owner path:
  - `EditorCanvasView+Popups.swift`
  - `SegmentTimelineBlockView+Gestures.swift`
  - focused `ContentViewModelTests+Edit` and `TaptionUITests`
- Intent:
  - latest full UX pass exposed that the dedicated silence playhead add popup path is effectively dead
  - `requestSilencePlayheadAdd(...)` currently clears popup state and jumps straight to `onSplitSilenceSegmentAtFrame(...)`, so `pendingSilencePlayheadAddDraft` never becomes non-nil
  - restore the shared popup lane by creating the draft state, then prove both forced-popup fixture rendering and confirm-to-add behavior
- Validation gate:
  - scoped `git diff --check`
  - focused `TaptionTests/ContentViewModelTests`
  - focused `TaptionUITests` silence-playhead popup smoke

## 2026-06-20 full UX suite remaining failures

- Owner path:
  - `TrackpadSpecialTouchAreaView.swift`
  - `EditorCanvasView+Actions.swift`
  - `EditorCanvasView.swift` selected-subtitle bridge
  - `SegmentTimelineBlockView+Gestures.swift`
  - focused `TaptionUITests` failures from `/tmp/taption-full-ui-ux-suite-current-20260620092000.xcresult`
- Intent:
  - broad iPad UI suite is down to 5 failures: 4 missing normal special playback buttons and 1 stale pending transfer after delayed global-canvas scrub plus resumed next
  - default special touch area should use the normal playback/repeat controls; voice/script restart/record belongs only to script-style surface
  - restored timeline editing target after scrub must keep suppressing late selection bounces so they cannot become text focus transfers
  - direct subtitle taps after scrub must clear navigation-preserve source so deliberate selection is not rolled back
  - direct subtitle taps must not depend only on the overlay single-tap recognizer; direct touch-selection of another segment while editing should be promoted to `beginTimelineSubtitleTextEditing`
- Validation gate:
  - focused special playback UI tests
  - focused delayed global-canvas scrub keyboard audit UI test
  - focused direct subtitle tap after global-canvas scrub UI test
  - `git diff --check`

## 2026-06-20 edge-segment duplicate highlight during edit mode

- Owner path:
  - `ContentViewModel+SubtitleEdit.swift`
  - `SegmentTimelineChromeStyleResolver.swift`
  - `SubtitleEditorPanelView.swift`
  - focused `ContentViewModelTests+Edit` and chrome policy tests
- Intent:
  - latest direct iPad screenshot/log at `2026-06-20 02:27 KST` shows first/last subtitle segments can remain highlighted together with the edited segment
  - edge-frame timeline sync must not clear `selectedSubtitleID` during edit-mode subtitle selection / navigation seeks
  - edit-mode list/timeline chrome should hide separate `activeSubtitleID` styling whenever it drifts away from the edited segment
- Validation gate:
  - scoped `git diff --check`
  - focused `TaptionTests/ContentViewModelTests`
  - focused `SegmentTimelineChromeStyleResolverTests`
  - connected iPad log proof after the next repro

## 2026-06-20 rapid edit-mode navigation stale focus rejection

- Owner path:
  - `EditorTextInputNavigationController.swift`
  - `EditorCanvasView+Keyboard.swift` text focus bridge
  - focused controller/keyboard/edit-mode tests
- Intent:
  - latest direct iPad log at `2026-06-20 02:14 KST` shows edit-mode scrub no longer applies text transfers, but rapid `next` navigation can still accept a late focused event from the previous segment
  - keyboard navigation should accept focus only for the pending transfer/acquisition target while that transition is active
  - stale focused events must not roll `editingTimelineSubtitleID` back or cause a follow-up `applied_text_transfer`
- Validation gate:
  - scoped `git diff --check`
  - focused `EditorTextInputNavigationControllerTests`
  - focused `EditorModeTests` and keyboard policy tests
  - connected iPad install/log proof

## 2026-06-20 edit-mode scrub focus-transfer suppression

- Owner path:
  - `ContentViewModel+PlaybackTimeline.swift`
  - `EditorCanvasView+Actions.swift`
  - `EditorCanvasView.swift` selected-subtitle and keyboard-hide bridge
  - focused `ContentViewModelTests`, `EditorModeTests`, keyboard policy/controller tests
- Intent:
  - latest video/log at `2026-06-20 01:58 KST` shows continuous edit-mode scrub crossing subtitles promotes model selection changes into `applied_text_transfer`
  - edit-mode scrub should move playhead/active subtitle only, not steal the text editing target
  - keyboard hide after explicit dismiss should not be reported as preserved when editing was already dismissed
- Validation gate:
  - `git diff --check`
  - focused `ContentViewModelTests`
  - focused `EditorModeTests`
  - focused keyboard controller/policy tests
  - connected iPad install/log proof

## 2026-06-20 explicit keyboard hide and playback chrome de-dup

- Owner path:
  - `EditorTextInputNavigationController.swift`
  - `EditorCanvasView.swift` keyboard-hide bridge
  - `SegmentTimelineChromeStyleResolver.swift`
  - `SubtitleFrameTrackView.swift`
  - focused controller/chrome/edit-mode tests
- Intent:
  - explicit keyboard hide must beat retention/focus-transfer cleanup so one hide request dismisses the editor path
  - edit-mode playback should keep model selection stable, but timeline chrome should not active-style both the playback segment and edited segment
  - pause-time residual playback sync should not move the edited selection immediately after edit-mode playback stops
- Validation gate:
  - `git diff --check`
  - focused controller/chrome policy tests
  - focused `ContentViewModelTests` and `EditorModeTests`
  - connected iPad install/log proof when available

## 2026-06-20 edit-mode focus split after playback/scrub

- Owner path:
  - `ContentViewModel+Playback.swift`
  - `ContentViewModel+SubtitleEdit.swift`
  - `EditorCanvasView.swift` selected-subtitle change bridge
  - focused `ContentViewModelTests+Edit` coverage
- Intent:
  - latest direct iPad log at `2026-06-20 01:45 KST` shows `selectedSubtitleID` moving to playback/scrub segments while `editingTimelineSubtitleID` and `editingSessionTargetID` stay on the edited segment
  - keep edit-mode playback/scrub sync from retargeting model selection until the edit selection is explicitly cleared
  - keep suppressed timeline navigation from moving edit chrome to a non-gap segment while text transfer is intentionally blocked
- Validation gate:
  - `git diff --check`
  - focused `TaptionTests/ContentViewModelTests`
  - focused edit/keyboard/chrome policy tests
  - connected iPad reinstall/log proof when available

## 2026-06-20 edit-mode playback boundary stutter

- Owner path:
  - `ContentViewModel+PlaybackTimeline.swift`
  - `ContentViewModel+Playback.swift`
  - `EditorCanvasView.swift` playback toggle bridge
  - focused `ContentViewModelTests+Edit` coverage
- Intent:
  - keep normal playback selection sync unchanged
  - while a text-editing session starts playback, let playback-active subtitle follow the playhead without reassigning the edited/selected subtitle at every segment boundary
- Validation gate:
  - scoped `git diff --check`
  - focused `TaptionTests/ContentViewModelTests`

## 2026-06-20 edit-mode gap focus stale highlight

- Owner path:
  - `EditorCanvasView.swift` selected-subtitle change bridge
  - focused edit-session state coverage
- Intent:
  - real-device log shows gap selection can leave the old subtitle as `editing_session_target_id`
  - when timeline navigation selects a gap while text-transfer is suppressed, keep the edit session coherent by moving the editing target to the gap with keyboard-retention state
- Validation gate:
  - `git diff --check`
  - focused `EditorModeTests`
  - focused `ContentViewModelTests`

## 2026-06-20 explicit keyboard hide clears segment focus

- Owner path:
  - `EditorCanvasView` keyboard-hide dismissal
  - `ContentViewModel+SubtitleEdit` selection clearing helper
  - focused `ContentViewModelTests+Edit` coverage
- Intent:
  - real-device log shows explicit keyboard hide clears editing target but leaves `selected_subtitle_id` set
  - clear model subtitle selection only when text editing is dismissed by keyboard hide, so stale segment highlight does not remain
- Validation gate:
  - scoped `git diff --check`
  - focused `ContentViewModelTests`

## 2026-06-19 landscape `ㄴ` handle hit target and playback shift

- Owner path stays scoped to `.landscapeEditing`:
  - `EditorFrameLayout+LandscapeEditing.swift`
  - `EditorCanvasView+LandscapeEditingFrames.swift`
  - focused `EditorFrameLayoutTests` and landscape UI smoke
- Intent:
  - enlarge the video resize `ㄴ` handle touch target without moving the visible lower-left corner anchor
  - keep the main playback widget centered by default, but shift it left when the video rail expands left enough to collide
- Validation gate:
  - `git diff --check`
  - focused `EditorFrameLayoutTests`
  - focused `TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail`

## Release closeout update

- Current ship target is `01.00.11 (46)`.
- Adopted wording gate:
  - frame-system claim stays scoped to `.landscapeEditing`
  - `EditorUIMode` stays a derived presentation enum
  - keyboard-dismiss recovery stays owned by editor/keyboard policy seams
- Release closeout must keep version/doc/source-of-truth aligned across:
  - `AppVersion.swift`
  - `project.pbxproj`
  - `TaptionTests.swift`
  - `docs/releases/RELEASE_v01.00.11.md`
- Final closeout proof for this batch:
  - `Scripts/validate_version.sh`
  - focused frame/layout/policy tests
  - focused landscape UI smoke
  - generic iOS build
  - TestFlight archive/export/upload

Current basis:
- current dirty worktree under `/Users/u_mo_c/Documents/taption`
- existing Jammini handoffs:
  - `20260618-222443-hangyeol-editor-ui-mode-refactor-risk-review.md`
  - `20260618-235018-hangyeol-editor-frame-layout-7frame-risk-review.md`
  - `20260619-011807-yujin-landscape-3ui-overlap-review.md`
  - `20260616-103500-seorin-release-critical-refactor-leak-gating-review.md`
  - `20260616-102500-seorin-landscape-portrait-normal-edit-validation-matrix.md`
  - `20260616-103400-hangyeol-state-ownership-lifecycle-rollback-risk-review.md`
- new Jammini review packets have been dispatched for:
  - current dirty editor refactor set (`한결`)
  - false-confidence / regression gate review (`서린`)

Note:
- No new physical Jammini handoff file has landed yet from the latest dispatched packets.
- Until a fresh handoff file arrives, the working verdict below is based on the existing handoff set plus the current dirty worktree.

## Jammini route diagnosis

Observed evidence on 2026-06-19:
- `ios/Scripts/jammini_watchdog.sh --status` resolves:
  - `canonical_conversation_id = bcfa77db-9bf8-4889-8c01-be7ed305ecad`
  - `jammini_team_conversation_id = ""`
  - `worker_handoff_conversation_id = 1ae2f8f1-ebfa-49d9-8284-eae8055f493a`
  - `resolution_reason = active_root`
- metadata inspection of current child reviewer conversations shows:
  - `1ae2f8f1-ebfa-49d9-8284-eae8055f493a`
  - `b686edfa-f2a8-4cf1-94a4-bfd086391afd`
  - both are subagent children of the root conversation
  - both expose read-only research tools only:
    - `view_file`
    - `grep_search`
    - `list_dir`
    - `search_web`
- direct packet delivery succeeds to both:
  - root conversation
  - stale worker child conversation
- but physical handoff generation still fails:
  - `jammini_watchdog.sh --handoff-probe --conversation-id bcfa77db-... --timeout-seconds 8`
  - result:
    - `handoff_file_visible=no`
    - `handoff_marker_visible=no`
    - `handoff_index_visible=no`

Working diagnosis:
- the current Antigravity topology for this project has a root conversation plus several read-only reviewer subagent children
- there is no detected `Teamwork Multi-Agent Team` conversation to receive writable file-handoff work
- the stale `worker_handoff_conversation_id` points to a reviewer child that can read/search but does not appear able to create `.agents/sentinel/handoffs/*` artifacts
- therefore, fresh Jammini discussion can currently proceed only by:
  1. using the already existing physical handoff files as the source of truth, and
  2. treating new packet delivery as non-authoritative until a writable Teamwork conversation exists or the routing helper is revised

Update after wider metadata scan on 2026-06-19:
- a historical writable Teamwork conversation was found:
  - `ed6791ce-fda5-451d-a55f-742eee0b4d2a`
  - role: `Teamwork Multi-Agent Team`
  - parent: `aa4dc40d-4c66-45ce-ab51-5d55440a5ba6`
- that historical Teamwork child exposes writable tools, including:
  - `invoke_subagent`
  - `manage_task`
  - `replace_file_content`
  - `write_to_file`
  - `send_message`
- a direct probe sent to that Teamwork conversation succeeded:
  - created `.agents/sentinel/handoffs/20260619-181200-historic-teamwork-probe.md`
- therefore the stronger diagnosis is:
  - the current resolver misses the writable Teamwork route because it belongs to an older root conversation chain
  - direct routing to the historical Teamwork child works for physical handoff creation
  - automatic `active_root` fallback is the broken part, not the broader Teamwork mechanism itself

Current practical route:
- use `--conversation-id ed6791ce-fda5-451d-a55f-742eee0b4d2a` when fresh Jammini physical handoff delivery is required
- do not rely on `jammini_watchdog.sh --status` / resolver auto-routing alone until the canonical/teamwork mapping is repaired

Pending:
- direct review packets for `한결` and `서린` were sent through the historical Teamwork route
- as of the latest check in this session, the Teamwork conversation file mtimes are updating but the corresponding new review handoff files have not landed yet

Update after first recovered Teamwork handoff:
- `20260619-181230-seorin-editor-refactor-qe-review.md` landed through the historical Teamwork route
- key accepted adjustments from that handoff:
  1. do not call the current state a broad "4-mode frame-system transition"
  2. treat hardware-keyboard landscape editing as a separate proof lane
  3. add hit-test / touch interception risk explicitly to the gating checklist
  4. connected iPad proof is mandatory for Magic/Smart Keyboard, finger touch radius, Pencil drag, and high-rate scrubbing claims

Update after second recovered Teamwork handoff:
- `20260619-181037-hangyeol-editor-refactor-review.md` landed through the same historical Teamwork route
- current worktree spot checks confirm the main structural findings:
  - `EditorUIMode.swift` still owns `shouldUseLandscapeNormalAfterKeyboardDismissal(...)`
  - `VideoPlayerPanelView.swift` still renders a landscape-editing bottom-left resize handle overlay
  - `EditorCanvasView+LandscapeEditingFrames.swift` also renders a landscape-editing resize handle
  - `TrackpadSpecialTouchAreaView.swift` still uses `DragGesture(minimumDistance: 0)` inside `SpecialTouchAreaKeyboardPreservingButton`
  - `VideoTimelinePanels.swift` still contains a duplicate `usesLandscapeEditingControlColumn` helper while `VideoTimelinePanels+ModePresentation.swift` also defines the policy
- key accepted adjustments from that handoff:
  1. move keyboard-dismiss recovery policy out of `EditorUIMode` and keep `EditorUIMode` closer to a pure presentation model
  2. converge to one landscape-editing resize handle path only
  3. explicitly defer the low-level `DragGesture(minimumDistance: 0)` button-capture path as a broader refactor target
  4. avoid touching the remaining global `EditorWidgetLayoutBuilder.specs()` path or duplicate timeline mode helper seams before the narrower cleanup is done

Actionable implication:
- do not treat newly dispatched Jammini packets as completed review delivery unless a new physical handoff file appears
- keep the verdict matrix based on existing handoffs for now
- if more live Jammini discussion is required in this session, first restore a writable Teamwork conversation path rather than sending more reviewer packets into the current read-only child topology

## Jammini verdict matrix

### Accept now

1. `EditorUIMode` stays derived only.
   - keep it computed from `EditorMode`, `EditorKeyboardFocusContext`, and text-navigation retention
   - do not store it in `ContentViewModel` or any parallel session object
   - basis:
     - `20260618-222443` F1/F4
     - `20260616-103400` rollback warning around stale blur and early `.normal` transitions

2. `EditorFrameLayout` stays a parallel landscape-editing path.
   - keep `EditorWidgetLayoutBuilder.specs()` as the app-wide baseline contract
   - let `EditorFrameLayout` / `EditorFrameHostView` adapt only the `.landscapeEditing` composition
   - basis:
     - `20260618-235018` R1/R6
     - `20260618-222443` F2

3. `EditorCanvasView` split is acceptable only as a composition split.
   - `+Mode`, `+TimelineContextFactory`, `+LandscapeEditingFrames` may own translation/composition
   - edit-session state ownership remains in `EditorCanvasView`
   - basis:
     - `20260618-222443` safe split order
     - `20260616-103400` stale blur / rollback risk

4. Mode-presentation branching may move out of `VideoTimelinePanels.swift`, but shared behavior stays owned there.
   - mode branches and frame-local controls can live in helper files
   - shared waveform/segment routing logic must not be duplicated
   - basis:
     - `20260618-222443` F5
     - `20260618-235018` R3/R4

5. Validation must stay four-mode aware even when only landscape editing changes.
   - every refactor claim should still be checked against:
     - landscape normal
     - landscape editing
     - portrait normal
     - portrait editing
   - basis:
     - `20260616-102500` validation matrix

### Accept with edits

1. Keep `EditorUIMode` derived, but move detailed keyboard-dismiss recovery policy back out of the enum.
   - `EditorUIMode` can stay the translation target
   - `shouldUseLandscapeNormalAfterKeyboardDismissal(...)`-class policy belongs in mode or keyboard policy owners, not in the presentation enum itself
   - basis:
     - `20260619-181037` H1

1. The 7-frame landscape system is acceptable only if percent-to-point conversion stays isolated.
   - normalized frame space is fine as an internal `EditorFrameLayout` contract
   - point conversion must happen before any existing host/view positioning path consumes frames
   - do not mix normalized rects with existing point-based offsets or `position(...)`
   - basis:
     - `20260618-235018` R1/R5

2. Keyboard-hide fallout may influence mode resolution, but the policy lane stays local.
   - mode fallout handling can touch `EditorCanvasView+Mode.swift`
   - hide intent / retention / focus shielding logic stays local to keyboard owner files
   - do not explain broader layout regressions with keyboard-hide patches
   - basis:
     - `20260616-103400` rollback risk
     - `20260616-102500` simulator false-confidence warning

3. Control-column width or special-button expansion needs a companion hit-test and minimum-width review.
   - if control-column sizing changes, review:
     - `minimumMainTrackpadWidth`
     - zoom toolbar sizing
     - handle overlap / hit-test ordering
   - basis:
     - `20260619-011807` F2/F4

4. Hardware-keyboard landscape editing is a distinct runtime lane and cannot be implied by soft-keyboard frame tests.
   - current `.landscapeEditing` mode may remain active while frame layout falls back away from the soft-keyboard frame path
   - this mismatch must be treated as an explicit design decision or a regression, not as covered-by-default behavior
   - basis:
     - `20260619-181230` F1/F4

5. Landscape-editing resize ownership must converge to one handle path.
   - the `VideoPlayerPanelView.swift` overlay handle and the `EditorCanvasView+LandscapeEditingFrames.swift` handle cannot both remain active owners
   - the refactor should settle on one state source and one rendering path
   - basis:
     - `20260619-181037` H2

6. Duplicate timeline mode helper seams should be cleaned only after ownership is fixed, not by broad global rewrites.
   - `VideoTimelinePanels.swift` duplicate helper presence is real
   - but the cleanup should remain local to the split and should not widen into global layout/spec refactors
   - basis:
     - `20260619-181037` H5

### Defer after release-critical closeout

1. Large `ContentViewModel` physical split
2. `AppEnvironment` / admin override thread-safety redesign
3. global transport ownership rewrite
4. portrait/iPhone frame-system unification
5. touch/gesture rewrites in trackpad/viewport/boundary owners unless a live regression forces them
6. closure/delegate architecture cleanup for `textInputNavigationController` callbacks
7. claims of general 4-mode stabilization beyond the actual applied frame path
8. replacing standard button semantics with low-level `DragGesture(minimumDistance: 0)` capture as the durable control pattern

### Reject in this batch

1. `EditorUIMode` as stored state
2. global replacement of `EditorWidgetLayoutBuilder.specs()`
3. duplicating `shouldRouteSpecialPreviousNextToTextEditing`-class logic across split files
4. partial copy of the landscape keyboard-edit density block
5. a new tappable red-box overlay for active segment emphasis in the landscape frame lane
6. wording that implies the frame-system refactor already governs portrait modes or landscape normal mode
7. leaving two different landscape-editing resize-handle state owners active and calling the split "stabilized"

## Execution order and proof gates

1. Lock mode derivation and keyboard fallout seams.
   - files:
     - `ios/Taption/UX/Common/EditorUIMode.swift`
     - `ios/Taption/UI/Release/EditorCanvasView+Mode.swift`
     - keyboard owner files only as needed
   - minimum proof:
     - `git diff --check`
     - `EditorUIModeTests`
     - one explicit check that documents hardware-keyboard fallback behavior as either intentional or pending
   - edit note:
      - move detailed keyboard-dismiss recovery policy out of `EditorUIMode` before claiming this seam is cleanly separated

2. Keep `EditorFrameLayout` as the parallel landscape-editing frame host.
   - files:
     - `EditorFrameLayout*`
     - `EditorFrameHostView.swift`
     - `EditorCanvasView+LandscapeEditingFrames.swift`
      - `VideoPlayerPanelView.swift` only to remove conflicting landscape-editing handle ownership if that path is still active
   - minimum proof:
     - `EditorFrameLayoutTests`
     - `EditorWidgetLayoutTests`
     - a negative/edge proof for `keyboardHeight <= 80` behavior in the frame layout lane
   - edit note:
      - settle on one resize-handle owner before treating the landscape frame lane as stable

3. Finish the `VideoTimelinePanels` mode-presentation split without duplicating routing logic.
   - files:
     - `VideoTimelinePanels.swift`
     - `VideoTimelinePanels+ModePresentation.swift`
     - `TimelineLandscapeEditingFrameControls.swift`
   - minimum proof:
     - `TimelineTrackpadSurfaceLayoutTests`
     - one focused landscape editing UI smoke
     - one touch pass-through / hit-test proof for segment selection or boundary drag under the split frame stack
   - edit note:
      - remove dead duplicate helpers only after confirming the surviving owner path

4. Only after the three steps above, revisit control-column sizing or frame-density polish.
   - requires:
      - handle hit-test confirmation
      - control-column width review
      - connected iPad install / launch if composition changed visibly
      - connected iPad proof if the claim touches Magic/Smart Keyboard, Pencil drag, finger hit radius, or scrubbing performance

## First executable batch

### Batch 1: mode-policy separation only

Goal:
- keep the current release-critical dirty behavior intact while removing one structural coupling:
  - move detailed keyboard-dismiss recovery policy out of `EditorUIMode`
- at the same time, make the hardware-keyboard fallback lane explicit in proof and wording

Why this batch first:
- it is the narrowest refactor seam with the lowest user-facing blast radius
- it improves ownership clarity without yet touching:
  - resize-handle hit-testing
  - special-button `DragGesture(minimumDistance: 0)` behavior
  - timeline touch pass-through
  - global `EditorWidgetLayoutBuilder.specs()` behavior
- it matches the current handoff consensus that:
  - `EditorUIMode` should remain derived
  - detailed hide/recovery policy should not live inside the presentation enum
  - hardware-keyboard landscape editing must be treated as a separate runtime lane

Included files (max 5):
1. `ios/Taption/UX/Common/EditorUIMode.swift`
2. `ios/Taption/UI/Release/EditorCanvasView+Mode.swift`
3. `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift` if policy extraction needs the owner path
4. `ios/TaptionTests/UX/EditorUIModeTests.swift`
5. `ios/TaptionTests/UX/EditorWidgetLayoutTests.swift` only if fallback expectations must be clarified

Explicitly exclude from Batch 1:
- `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift`
- `ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels+ModePresentation.swift`
- any touch/gesture owner under trackpad/viewport/boundary files

Batch 1 do-not-touch rules:
- do not change the active landscape-editing resize handle owner yet
- do not replace button semantics with new low-level gesture capture
- do not widen the batch into timeline mode-presentation cleanup
- do not change the effective hardware-keyboard fallback behavior unless the batch is upgraded from refactor to bug-fix lane

Minimum proof for Batch 1:
- `git diff --check`
- `EditorUIModeTests`
- one explicit test or assertion note that documents the `keyboardHeight <= 80` / hardware-keyboard fallback outcome as current behavior
- no broad claim that the frame-system now governs all four modes

Batch 1 exit criteria:
- `EditorUIMode` is still derived-only
- detailed keyboard-dismiss recovery policy no longer lives inside `EditorUIMode`
- the hardware-keyboard fallback lane is explicitly described in tests and/or plan notes
- no user-facing resize-handle, special-button, or timeline hit-test behavior changed in this batch

### Likely Batch 2 after Batch 1

Goal:
- converge landscape-editing resize ownership to one active handle path

Expected files:
- `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift`
- any directly adjacent handle owner file only if needed

Required extra proof:
- focused landscape editing UI smoke
- touch/hit-test confirmation around the lower-left video corner
- connected iPad proof if the handle path changed visually or interactively

## Working conclusion

The current release-critical editor refactor should be treated as four linked but separately shippable seams:

1. `EditorUIMode` and keyboard-dismiss mode resolution
2. `EditorFrameLayout` / `EditorFrameHostView` for landscape editing only
3. `EditorCanvasView` composition split (`+Mode`, `+TimelineContextFactory`, `+LandscapeEditingFrames`)
4. `VideoTimelinePanels` mode-presentation split (`+ModePresentation`, landscape frame controls)

These seams should move together only where ownership is already shared. We should not widen the batch into a broader `ContentViewModel` split, transport ownership rewrite, or phone/portrait frame unification yet.

## Adopt Now

### A. Source-of-truth and mode derivation
- Keep `EditorUIMode` derived only. Do not store it in `ContentViewModel` or parallel state.
- Keep `EditorCanvasView.editorMode` as the primary edit-state owner.
- Allow `EditorCanvasView+Mode.swift` to be the only place that translates:
  - `EditorMode`
  - `EditorKeyboardFocusContext`
  - text-navigation retention
  into iPad UI mode.

Target files:
- `ios/Taption/UI/Release/EditorCanvasView+Mode.swift`
- `ios/Taption/UX/Common/EditorUIMode.swift`
- focused tests in `ios/TaptionTests/UX/EditorUIModeTests.swift`

### B. Landscape editing frame system as a parallel path
- Keep `EditorFrameLayout` and `EditorFrameHostView` as a parallel, landscape-editing-only system.
- Do not replace `EditorWidgetLayoutBuilder.specs()` as the primary app-wide contract in this batch.
- Let `EditorCanvasView+LandscapeEditingFrames.swift` be the adapter from frame slots to existing widget rendering.

Target files:
- `ios/Taption/UX/Common/EditorFrameLayout.swift`
- `ios/Taption/UX/Common/EditorFrameLayout+LandscapeEditing.swift`
- `ios/Taption/UI/Release/EditorFrameHostView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift`
- focused tests in `ios/TaptionTests/UX/EditorFrameLayoutTests.swift`

### C. Mode-presentation split without changing owner logic
- Keep `VideoTimelinePanels.swift` as the rendering owner for shared waveform/segment behavior.
- Move only mode-branching and frame-local controls into helper files.
- Avoid duplicating `shouldRouteSpecialPreviousNextToTextEditing`-class logic in multiple files.

Target files:
- `ios/Taption/UI/Release/VideoTimelinePanels+ModePresentation.swift`
- `ios/Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift`
- existing rendering owner remains `ios/Taption/UI/Release/VideoTimelinePanels.swift`

### D. Keyboard-hide regression handling stays in the same batch only when mode fallout is involved
- Keep explicit keyboard hide / focus shield / retention fixes local to:
  - `EditorCanvasView+Keyboard.swift`
  - `EditorTextInputNavigationController.swift`
  - `KeyboardNavigationOverlayPolicy.swift`
  - `EditorCanvasView+Mode.swift`
- Do not spread keyboard-hide policy into unrelated layout helpers.

## Defer

These are explicitly out of scope for the current refactor discussion batch:

1. Replacing or retyping `EditorWidgetLayoutBuilder.specs()` globally
2. Expanding `EditorWidgetKind` to represent every frame-only slot
3. Reworking `BottomMenuBarView` / transport safe-area ownership beyond the current landscape frame adapter
4. Folding portrait editing and iPhone fallback into the same frame-layout system
5. Large `ContentViewModel` file split or session-object physical decomposition
6. Rewriting touch/gesture logic inside:
   - `TimelineTrackpadView`
   - `TimelineViewportCanvas`
   - `SubtitleBoundaryDragging`
   unless a specific regression requires it

## Regression Gates To Lock Before Broader Refactor

Required minimum gates:
- `git diff --check`
- `EditorUIModeTests`
- `EditorFrameLayoutTests`
- `EditorWidgetLayoutTests`
- `TimelineTrackpadSurfaceLayoutTests`
- one focused landscape editing UI smoke
- connected iPad install / launch when the batch changes user-visible editor composition

Claims we should avoid until stronger proof exists:
- “all four modes are fully stabilized”
- “keyboard hide is fully resolved across all edit-entry paths”
- “frame-system refactor is complete”
- “VideoTimelinePanels split is behavior-neutral everywhere”

## Current file grouping for review

### Group 1: iPad mode and layout derivation
- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Mode.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
- `ios/Taption/UX/Common/EditorUIMode.swift`
- `ios/Taption/UX/Common/EditorWidgetLayout.swift`
- `ios/Taption/UX/Common/EditorWidgetLayout+KeyboardEditing.swift`
- `ios/Taption/UX/Common/EditorWidgetLayout+PadLandscape.swift`
- `ios/Taption/UX/Common/EditorWidgetLayout+PadPortrait.swift`

### Group 2: landscape editing frame path
- `ios/Taption/UX/Common/EditorFrameLayout.swift`
- `ios/Taption/UX/Common/EditorFrameLayout+LandscapeEditing.swift`
- `ios/Taption/UI/Release/EditorFrameHostView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift`
- `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`

### Group 3: timeline mode presentation and controls
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels+ModePresentation.swift`
- `ios/Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift`
- `ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/TimelineContexts.swift`

### Group 4: keyboard-hide / edit-session seams
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
- `ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
- `ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift`

## Next discussion checkpoint

When new Jammini handoff files land, classify each item as:
- `accept now`
- `accept with edits`
- `defer after release-critical closeout`
- `reject`

The next concrete planning task is to convert this grouping into a short execution order with owner-by-owner validation gates.

# 2026-06-18 iPad UI/UX 4-mode refactor

We will make iPad editor presentation resolve through one derived mode value while keeping existing iPhone fallback behavior.

## Proposed Changes

### 1. Add a derived iPad UI mode source of truth
- Add `EditorUIMode` with landscape/portrait normal/editing cases.
- Resolve editing from `EditorMode.isEditing`, active keyboard focus, or retained text-navigation routing.
- Pass the resolved mode from `EditorCanvasView` into timeline/video/bottom widget composition without storing duplicate state.

### 2. Split mode-specific presentation code
- Keep shared `EditorWidgetLayout` entrypoints in the original file.
- Move landscape, portrait/fallback, and keyboard-editing frame calculations into focused extension files.
- Move timeline mode-presentation branching into a dedicated `VideoTimelinePanels+ModePresentation` helper.

### 3. Preserve current landscape editing behavior
- Keep the right video rail, zoom/special column, keyboard-attached playback, and bottom-left `ㄴ` width handle tied to `.landscapeEditing`.
- Keep portrait integrated editing tied to `.portraitEditing`.
- Keep phone/keyboard-focused fallback on the existing `EditorWidgetLayoutMode` path.

## Verification Plan

- Add `EditorUIModeTests`.
- Extend `EditorWidgetLayoutTests` and `TimelineTrackpadSurfaceLayoutTests` for the four-mode contracts.
- Run `git diff --check` and focused unit/UI smoke slices.

# 2026-06-18 landscape edit bottom-left width handle

We will add a landscape edit-mode-only bottom-left `ㄴ` handle for horizontal width resizing.

## Proposed Changes

### 1. Reuse the existing landscape split preference owner
- Show a second L-shaped handle only while the landscape editor is in editing mode.
- Position it at the lower-left corner of the right video/control rail, just above the keyboard-side surface.
- Dragging this handle changes only the left/right width split; it must not change top panel height.

## Verification Plan

- Add focused layout tests for the edit-mode bottom-left handle frame and horizontal-only preference.
- Run `EditorWidgetLayoutTests`, the focused landscape video-rail UI test, and `git diff --check`.

# 2026-06-18 landscape subtitle-edit right video rail

We will adjust only the iPad landscape subtitle text-editing layout so the right-side video widget becomes the visual endpoint for the timeline surfaces.

## Proposed Changes

### 1. Reserve a right video/control rail during landscape text editing
- Expand the landscape keyboard-editing video widget down toward the keyboard edge.
- Clamp waveform, subtitle segment, and global-canvas hosting surfaces before the right video rail.
- Keep portrait editing and non-keyboard landscape layout unchanged.

## Verification Plan

- Add focused layout assertions for the landscape endpoint contract.
- Run the focused layout test slice and a syntax/diff check.

# 2026-06-18 edit-mode interaction smoke proof

We will add a narrow UI smoke test for the requested editor interactions and keep any app-side fix limited to invisible interaction/observability plumbing.

## Proposed Changes

### 1. Cover the live interaction path directly
- Reuse the existing UI-test diagnostics helpers for keyboard hide counting.
- Verify timeline edit-mode cursor buttons, diamond boundary dragging, rapid next navigation, and silence-segment edge selection.
- Expose the same `selected yes/no` accessibility value on silence timeline tiles so the selection proof is observable.
- Route silence edge taps through a location-aware gap tap gesture so edge selection does not depend on the large gap frame or UIKit overlay timing.
- Keep the visible UI unchanged while adding only the observability needed for the proof.

## Verification Plan

- Run the new focused UI test slice.
- Keep the already-passing iPad-derived rapid next burst proof as supporting evidence.

# 2026-06-18 landscape subtitle-edit zoom and move controls visibility

We will make the landscape subtitle-edit control stack visibly show the subtitle navigation buttons and the zoom toolbar above them.

## Proposed Changes

### 1. Keep the keyboard-side control column visually complete
- Verify the current simulator layout against `trackpad_control_layout` diagnostics.
- Adjust only the landscape keyboard-editing control column if the zoom toolbar is present in metrics but not visible in screenshots.
- Preserve portrait integrated edit behavior and the keyboard-attached playback transport.

## Verification Plan

- Run focused layout/UI checks for the trackpad control column.
- Relaunch the iPad simulator with the local fixture and capture a fresh landscape subtitle-edit screenshot.

# 2026-06-18 landscape subtitle-edit surface height trim

We will reduce only the iPad landscape timeline text-editing surfaces by 10%.

## Proposed Changes

### 1. Apply one landscape text-editing height scale
- Reuse a single 90% height scale for the waveform/ruler surface, subtitle segment panel, and global canvas target height.
- Keep portrait text editing, non-editing layout, subtitle row block height, and normal global canvas layout unchanged.
- Leave the keyboard-attached playback transport behavior from the previous patch intact.

## Verification Plan

- Extend focused layout tests for landscape text-editing segment height and global canvas scaling.
- Run focused layout tests, the edit-mode video tap UI test, `git diff --check`, and a generic iOS build.

# 2026-06-18 edit-mode video tap playback toggle

We will lock the existing edit-mode video tap path with a focused UI assertion.

## Proposed Changes

### 1. Repair and verify center video taps while editing
- Route edit-mode center video taps through the center playback tap target while explicitly bracketing the tap with keyboard-preserving touch state.
- Stop using the video widget tap as an edit-dismiss capture surface so playback taps are not intercepted before they reach the video tap target.
- Keep the landscape keyboard-editing top panel at a tappable minimum height so the video tap target is not clipped to 1pt.
- Keep the top video/subtitle widgets above waveform and segment widgets when compact keyboard-editing frames overlap.
- Extend the edit-mode video tap UI test to assert the footer playback state changes from play to pause, then back to play.
- Keep the software keyboard visible after both taps.

## Verification Plan

- Run the focused UI test for edit-mode video-panel tapping.
- Install the verified build to the connected iPad as requested.

# 2026-06-18 edit-mode playback widget keyboard edge

We will keep the main playback widget attached to the software keyboard edge whenever timeline text editing is active.

## Proposed Changes

### 1. Lock playback transport to keyboard during text editing
- Remove the landscape-width heuristic from the keyboard-edge lock condition.
- Keep the existing 90% scaled playback transport and hidden main menu behavior.

## Verification Plan

- Rebuild/install to the iPad simulator.
- Capture a fresh edit-mode screenshot and verify the playback transport sits directly above the software keyboard.

# 2026-06-18 iPad keyboard hide recurrence from latest device logs

We will keep this fix limited to keyboard-hide classification during timeline text editing.

## Proposed Changes

### 1. Preserve navigation-driven keyboard hides
- Treat a software keyboard hide as navigation-preserving when a recent keyboard-preserving special/cursor interaction is still within the focus-acquisition window.
- Do not queue `explicit_keyboard_hide` or suppress same-segment refocus for that path.

### 2. Keep true keyboard-hide exits intact
- Leave settled focused sessions without recent navigation as explicit hides so the iPad keyboard hide key still exits editing.

## Verification Plan

- Add focused policy coverage for recent navigation focus acquisition.
- Run the keyboard navigation policy test slice and `git diff --check`.

# 2026-06-18 landscape edit-mode density trim

We will tighten only the iPad landscape timeline text-editing layout so the keyboard-side controls have more usable room.

## Proposed Changes

### 1. Shrink the waveform/ruler surface in landscape text editing
- Keep the subtitle-segment row and global canvas sizing unchanged.
- Reduce the waveform widget height by 10% only for landscape keyboard editing.
- Render the waveform ruler at 90% vertical scale in the same mode.

### 2. Keep playback available while hiding the main menu strip
- In the same landscape keyboard-editing mode, hide the main bottom menu buttons.
- Keep the playback transport visible above the keyboard and display it at 90% scale.

## Verification Plan

- Extend focused layout tests for the landscape keyboard-editing density mode.
- Run the focused layout tests and a generic iOS build.

# 2026-06-18 landscape special controls + portrait navigation regression

We will fix the reported editor-control regression without broad UI redesign. The bug surface is limited to the timeline subtitle-segment panel while text editing is active.

## Proposed Changes

### 1. Keep the landscape touch-widget surface visible during keyboard editing
- Update the landscape keyboard-lift visible height so the subtitle segment panel keeps enough vertical space for the touchpad, special buttons, and cursor/navigation controls above the software keyboard.
- Preserve the existing portrait integrated path and normal non-editing layout.

### 2. Keep special navigation routed through the text-input controller during transient focus states
- Resolve the keyboard navigation mode from the active focus mode, the registered text-input mode, or the current editing IDs before rendering the special controls.
- Let `VideoTimelinePanels` treat the controller's preserved navigation state as a valid text-editing route so portrait cursor controls do not fall back to non-text controls while UIKit is between text views.

## Verification Plan

- Add focused layout/policy tests for the landscape keyboard-editing surface and the transient text-navigation route.
- Run the focused test slices for `EditorWidgetLayoutTests`, `TimelineTrackpadSurfaceLayoutTests`, and `KeyboardNavigationOverlayPolicyTests` if the patch touches those contracts.

# 2026-06-15 portrait integrated edit mode

We will add public iPad portrait support as a dedicated integrated edit-mode surface based on the user-provided reference image. Landscape behavior remains intact, while portrait edit mode stacks the editor/video/timeline area and the input area at roughly 50/50 height.

## Proposed Changes

### 1. Public orientation scope
- Update `TaptionOrientationPolicy` and compatible-device docs from `iPad landscape only` to `iPad landscape + portrait integrated edit mode`.
- Keep iPhone out of scope.
- If an external hardware keyboard is detected, preserve the existing landscape-only editing path.

### 2. Portrait integrated edit layout
- Add a portrait-specific keyboard/edit layout path in `EditorWidgetLayoutBuilder` and `EditorCanvasView+Widgets`.
- Keep video, subtitle editor, waveform, timeline, playback, zoom, trackpad, and special buttons available.
- Use a 50/50 reference split; only adjust within safe-area/keyboard constraints.

### 3. Portrait input controls
- Persist a setting for portrait keyboard/touchpad order.
- Add a portrait-only touchpad menu at the top-left with:
  - keyboard position swap
  - keyboard lock
- Keyboard lock blocks text mutation only; navigation/playback/trackpad/special controls keep working.
- Any portrait touchpad/special/playback input exits text editing.

## Verification Plan

- Add focused unit tests for portrait orientation policy/settings/layout.
- Add focused UI or layout tests for portrait integrated edit input order and lock/menu visibility where feasible.
- Run focused tests plus generic iOS build.

# 2026-06-15 AV1 HEVC extractor-friendly refactor

We will keep Taption's current AV1 -> H.265 behavior intact while moving the real transcode pipeline out of `ContentViewModel` and into a Core media service. The goal is to make later extraction into a standalone converter app mostly a packaging problem instead of a UI/state untangling problem.

## Proposed Changes

### 1. Move the transcode engine into Core

#### [ADD] [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
- Introduce a Core-owned `AV1HEVCTranscodingService` that accepts a source + output directory request and emits progress/session lifecycle events.
- Keep AVFoundation export, reader/writer fallback, frame-generator fallback, and libVLC fallback inside the service boundary so they can be moved later without dragging `ContentViewModel` state with them.

### 2. Leave only UI orchestration in `ContentViewModel`

#### [MODIFY] [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- Convert the view-model extension into a thin wrapper that owns prompt dismissal, progress/state updates, automation logging, cancel handling, and post-success editor loading.
- Keep sibling-copy behavior in the wrapper because it belongs to Taption's current editor import contract rather than the pure transcode engine.

#### [MODIFY] [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- Replace direct export-session/output URL state with one active service reference so the UI no longer reaches into the engine internals.

## Verification Plan

### Automated Verification
- Run AV1-adjacent focused tests and a generic iOS build:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoPlaybackCodecRegistrationTests -only-testing:TaptionTests/BurnedSubtitleVideoEncodingPolicyTests -quiet
  xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```

# 2026-06-15 subtitle editor mode restructuring + AV1 sibling output contract

We will rebuild the subtitle editor mode navigation path so repeated `up/down` movement no longer churns UIKit first-responder state on every tap, and we will keep the floating pad outside the subtitle-segment/global-canvas surface while preserving timeline touch interactivity during editing. In the same batch, AV1 transcode success will keep loading the temp-compatible HEVC asset for editing, but it will also best-effort copy a renamed HEVC sibling file next to the original source and record that runtime rule in `lesson_n_learned`.

## Proposed Changes

### 1. Coalesce vertical text-focus transfers instead of stacking them

#### [MODIFY] [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- Add a queued/coalesced vertical-navigation target so rapid `up/down` taps collapse into the newest destination instead of opening overlapping focus transfers.
- Keep keyboard retention alive while a queued destination exists, then commit the deferred focus jump only after the current target has actually become first responder.

#### [MODIFY] [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- Route subtitle editor `up/down` through one unified timeline-edit path and let the controller serialize the actual focus handoff.
- Use the same live subtitle array for panel/timeline editing so segment rows and global canvas stay touchable while the text session remains alive.

### 2. Harden keyboard hide / edit-mode teardown

#### [MODIFY] [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- Replace eager `keyboardWillHide` / `keyboardDidHide` teardown with `KeyboardNavigationOverlayPolicy` gates so first-entry focus acquisition and queued vertical transfers do not get mistaken for a real editor dismiss.
- Clear stale `keyboardHideBeganWithActiveTextInput` when a new text view successfully regains focus.

### 3. Keep the floating pad away from the subtitle segment surface

#### [MODIFY] [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- Add an avoidance clamp for the lifted `subtitleSegmentsWidgetFrame` so the floating pad never parks on top of subtitle segments/global canvas.
- Prefer above/side relocation candidates before falling back to the raw keyboard-only clamp.

#### [MODIFY] [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- Feed the lifted subtitle-segment frame into the floating-pad clamp so edit-mode touch surfaces remain reachable.

### 4. Save a renamed HEVC sibling after AV1 transcode success

#### [MODIFY] [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- Keep the editor session loading the temp HEVC output.
- After success, best-effort copy `{OriginalName}_HEVC(.ext)` into the original folder, using numeric suffixes on collision and logging copy success/failure without breaking the edit session.

#### [MODIFY] [docs/lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/lesson_n_learned.md)
- Record the AV1 contract: transcode inside the app temp compatibility directory first, then optionally copy a renamed sibling next to the source instead of targeting external folders directly during export.

## Verification Plan

### Automated Tests
- Run focused navigation/policy tests and a generic iOS build:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UX/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/UX/KeyboardNavigationOverlayPolicyTests -quiet
  xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```

### Manual Verification
- Enter subtitle edit mode repeatedly and confirm it no longer exits immediately.
- Hammer the floating `up/down` controls and confirm focus advances without keyboard-only freezes.
- Confirm subtitle segments/global canvas remain touchable during subtitle editing and the floating pad does not cover the segment surface.
- Transcode an AV1 file and confirm the editor opens the converted asset while a renamed HEVC sibling file is created next to the original source when folder write access is available.

# 2026-06-15 FableCodex clean-room workflow adoption

We will adopt a few useful operating habits from the public FableCodex workflow into Taption's local agent docs without importing AGPL code, scripts, or long-form prompts. This batch is docs-only and keeps the existing Dex/Jammini ownership model intact.

## Proposed Changes

### 1. Tighten `AGENTS.md` operating rules

#### [MODIFY] [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)
- Add a clean-room rule for borrowing only workflow ideas from external agent repos.
- Add `smallest discipline first` routing so narrow asks do not trigger oversized process.
- Add an unknown-cause debugging contract: reproduce first, keep multiple hypotheses, and use the cheapest discriminating check.
- Add an evidence checkpoint / final verification gate rule for multi-track or long autonomous work.
- Add a conclusion-first closeout rule so in-scope work is not deferred into a vague “next step”.

### 2. Mirror the same rules in collaboration docs

#### [MODIFY] [docs/cooperation.md](file:///Users/u_mo_c/Documents/taption/docs/cooperation.md)
- Define shared routing discipline for Dex/Jammini packets.
- Add a debugging protocol for ambiguous regressions.
- Add a closeout contract that treats `done` as verified done.

### 3. Surface the workflow in the docs hub

#### [MODIFY] [docs/README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md)
- Promote `docs/cooperation.md` into the main reading order and describe its routing/debugging/evidence role.

## Verification Plan

### Documentation Review
- Review the diff for scope, wording, and consistency with the current delegate-first contract.
- No build or tests are required because this batch is documentation-only.

# 2026-06-15 AV1 import transcode prompt + software playback removal

We will stop routing AV1 media through the SwiftVLC software playback path. Instead, AV1 imports will be intercepted before the editor opens, the user will be prompted to transcode to H.265 (HEVC), and the transcode session will preserve source orientation, resolution, and frame rate while using the highest compatible HEVC export preset.

## Proposed Changes

### 1. Prompt before opening AV1 media

#### [MODIFY] [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)
- Detect AV1 during file/photo import before calling `openLoadedMedia`.
- Show the existing AV1 transcode popup instead of opening the source directly.
- Keep XCTest/preview bootstrap on the immediate path so existing fake-file tests remain deterministic.

#### [MODIFY] [AV1TranscodingAlertPromptState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/AV1TranscodingAlertPromptState.swift)
- Carry the source display name so the transcoded HEVC load can preserve the original title in the editor.

### 2. Preserve source geometry/fps during HEVC transcode

#### [MODIFY] [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- Build the HEVC export session from the best compatible HEVC preset for the source size.
- Apply a video composition that preserves the source transform, render size, and nominal frame rate.
- Stop clearing the current loaded session when the user cancels the prompt or cancels an active transcode.

#### [MODIFY] [SharedEditorPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorPopupViews.swift)
- Align the popup copy with the real contract: same resolution, same frame rate, highest available HEVC quality.

### 3. Remove the AV1 software playback runtime path

#### [MODIFY] [VideoPlaybackCodecRegistration.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift)
- Make supplemental AV1 decoder registration a no-op because AV1 now always routes through transcode instead of direct playback.

#### [MODIFY] [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift)
- Make the AV1 software playback hooks inert and keep only cleanup behavior.

#### [MODIFY] [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- Remove the active SwiftVLC AV1 rendering branch so the video panel only renders the standard player path.

## Verification Plan

### Automated Tests
- Run codec/seek policy smoke tests and generic iOS build:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoPlaybackCodecRegistrationTests -only-testing:TaptionTests/PlaybackSeekPolicyTests -quiet
  xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```

### Manual Verification
- Import an AV1 file and confirm the editor does not open it directly.
- Confirm the popup appears immediately and explains HEVC conversion.
- Transcode the file and verify the loaded result keeps the original resolution/orientation/frame rate.
- Cancel the prompt and confirm the current session is preserved.

---

# 2026-06-15 subtitle segment editor unification + 4-way floating navigation

We will finish the editor-mode unification by making the subtitle side panel enter the same timeline subtitle-segment edit mode, collapse the floating keyboard controls into one shared `up/down/left/right` pad, and treat silence gaps as first-class neighbors in the segment editor chain without destroying the existing idle gap-row UI.

## Proposed Changes

### 1. One edit-mode path only

#### [MODIFY] [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)
- Route subtitle-panel text editing through `beginTimelineSubtitleTextEditing` / `handleTimelineTextFocusChanged`.
- Stop feeding the panel the legacy subtitle-editor focus ID and use the timeline edit ID as the single source of truth.

#### [MODIFY] [EditorCanvasView+SubtitleEditorEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift)
- Keep the legacy bridge function names alive for compatibility, but have focus handling resolve as `.timeline` so panel and segment editing share the same keyboard-navigation state.

### 2. One floating pad only

#### [MODIFY] [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- Make timeline edit mode use the same four-way diamond layout as the old subtitle-editor overlay.
- Enable vertical navigation for the unified timeline edit path.

### 3. Gap rows join the edit chain without losing their idle controls

#### [MODIFY] [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift)
- Preserve the existing `silenceRow` layout while idle.
- When a gap row is the active/focused edit target, render the normal subtitle text row instead so it behaves like a connected subtitle in the segment editor.
- Remove gap-only focus guards so transfer, keyboard retention, and selection callbacks stay symmetrical.

#### [MODIFY] [SubtitleEditorRowComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowComponents.swift)
- Register text inputs as `.timeline` navigation participants.

#### [MODIFY] [SubtitleEditorTapGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorTapGesturePolicy.swift)
- Allow gap rows to use the same double-tap text-entry contract as ordinary subtitle rows.

#### [MODIFY] [ContentViewModel+SubtitleSegmentEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift)
- Keep the existing “gap becomes manual subtitle when text is entered” behavior.
- Prevent blank commits from converting an empty gap into an empty subtitle row.

## Verification Plan

### Automated Tests
- Run the focused edit/navigation tests and a generic iOS build:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleEditorTapGesturePolicyTests -only-testing:TaptionTests/ContentViewModelTests -quiet
  xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```

### Manual Verification
- Enter editing from the subtitle panel and confirm the floating pad is always a single `up/down/left/right` cluster.
- Move up/down through neighboring subtitles and silence gaps and confirm the selection/edit chain stays alive.
- Double-tap a silence gap row, type text, and confirm it turns into a real subtitle.
- Enter and exit a gap row without typing and confirm no empty subtitle is created.

---

# 2026-06-15 AV1 Deactivation, Keyboard Dismiss Hardening & Gap Text Editor Unification

We will resolve the AV1 playback freeze/blockages on the iPad by copying the imported AV1 video file into a local app container temp directory (`TaptionTemporaryWorkspace/VideoCompatibility`) before passing it to libVLC (SwiftVLC), which bypasses sandbox/security scoping limitations of libVLC's helper threads. We will also unify silence segments (gaps) to render text inputs, accept text focusing, and convert to real subtitle segments when edited, preventing the keyboard from resigning.

## Proposed Changes

### 1. AV1 Codec Deactivation (Giving up AV1 Custom Playback)

#### [MODIFY] [VideoPlaybackCodecRegistration.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift)
- Change `isAV1CodecLabel` to always return `false` so the app bypasses SwiftVLC-based software playback entirely and falls back to standard `AVPlayer` (`LightweightVideoPlayerView`) for all video files.

#### [MODIFY] [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- Revert the custom ID reset `.id("\(ObjectIdentifier(av1SoftwarePlayer))_\(isEditing)")` to `.id(ObjectIdentifier(av1SoftwarePlayer))` since AV1 software player will be inactive, and delete any leftover static overlay references.

### 2. Unconditional Edit Mode Exit on Keyboard Dismissal

#### [MODIFY] [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- In `handleKeyboardWillHide()`, if `pendingSubtitleEditorTransferTargetID` is `nil` (meaning no focus transfer is in progress), unconditionally call `dismissActiveSubtitleEditor()` to exit edit mode and restore the default normal layout in sync with keyboard slide down.
- In `finalizeKeyboardDismissIfNeeded()`, if `pendingSubtitleEditorTransferTargetID` is `nil`, unconditionally call `dismissActiveSubtitleEditor()` to ensure edit mode is terminated when keyboard did hide.

### 2. Gap Text Editor Unification & Keyboard Retention

#### [MODIFY] [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift)
- In `body`, always render `subtitleRow` instead of branching to `silenceRow` on `segment.isGap`.
- Remove `guard !segment.isGap else { return }` checks in `onChange(of: isTextFocused)`, `onChange(of: forceTextFocus)`, and `onAppear` so gaps can accept text focusing.

#### [MODIFY] [ContentViewModel+SubtitleSegmentEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift)
- In `updateSubtitleText(for:to:)`, if the segment is a gap, convert it to a real non-gap subtitle segment and insert it into the `subtitles` array.
- In `updateSubtitleTiming(for:startText:endText:)`, if the segment is a gap, convert it to a real non-gap subtitle segment and insert it into the `subtitles` array.

#### [MODIFY] [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- In `selectionCenterFrame(for:)`, remove the `!segment.isGap` guard so gaps can be recentered during focus/navigation.

#### [MODIFY] [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- In `selectAdjacentSubtitle(direction:)`, allow the initial fallback `currentID` to resolve to gap rows.

### 3. Silence Segment/Gap Absorption Removal

#### [MODIFY] [ContentViewModel+SilenceSegmentEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SilenceSegmentEdit.swift)
- In `deleteSilenceSegment(_:)`, comment out/disable the `deleteSilenceSegmentByAbsorbingSubtitleNeighbors` call so deleting a gap row does not absorb it into adjacent subtitle segments.

#### [MODIFY] [ContentViewModel+ImportCorrection.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift)
- In `absorbingShortImportedSilenceGaps(in:fps:)`, remove the loop that collapses 1/2/3-frame silence gaps into the previous subtitle segment, returning the segments directly.

## Verification Plan

### Automated Tests
- Run unit tests and verify build success:
  ```bash
  xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```

### Manual Verification
- Deploy to the connected iPad Pro using `ios/Scripts/install_connected_device.sh`.
- Verify AV1 video plays smoothly when clicking Play.
- Verify AV1 video scrubs while paused and updates the preview immediately.
- Select a gap row, verify it shows a text field, cursor gains focus, and the keyboard stays up.
- Type text into a gap row and confirm it converts to a normal subtitle.
- Delete a gap row and verify it does not extend/absorb neighbors.

---

## 2026-06-14 subtitle move opposite direction edge alignment fix

1. Fix the `finalTargetFrame` calculation in `SubtitleFrameTrackGestureManager+Drag.swift`'s `finishBoundaryDrag` for `behavior == .singleEdgeMove`.
2. Map the target frame to the edge expected by the ViewModel (`resolvedFrameAdjustment`):
   - If `edge == .start`, use the `startFrame` of `segmentMoveInsertionCursorRange`.
   - If `edge == .end`, use the `endFrame` of `segmentMoveInsertionCursorRange`.
3. Use the already computed `segmentMoveInsertionCursorRange` (with `segmentMoveInsertionCursorFrame` as a fallback) to respect snapped positions and avoid raw finger frames.
4. Add focused unit test coverage in `ContentViewModelTests+Edit.swift` verifying dragging in the opposite direction of the selected arrow (left arrow dragged right, right arrow dragged left).
5. Verify build correctness, run unit tests, and deploy to the connected iPad for manual confirmation.

## 2026-06-14 explicit-gap close popup suppression

1. Make an explicit `[subtitle][gap][subtitle]` boundary drag snap to the far gap boundary across the entire immediate-neighbor band instead of opening a merge/overwrite popup.
2. Keep magnet-off behavior unchanged: single-gap close remains a magnet behavior, so no forced attach when the user disabled snapping.
3. Add gesture-manager regression coverage for dragging the end arrow through the gap and into the next subtitle: preview and finish must both attach to next start and never request a proposal.
4. Re-run focused gesture/timeline/content tests plus generic iOS build.

## 2026-06-14 left move preview-cursor commit lockstep

1. Preserve the working left-move UX: when the red guide is shown at the covered row's trailing boundary, release must commit to that same cursor, not the raw finger frame inside that row.
2. Make `singleEdgeMove` finish hand off `segmentMoveInsertionCursorFrame` to the ViewModel when available.
3. Add a gesture-manager regression where the finger is inside `78` but the preview cursor is at `78`'s end, proving release target uses the preview cursor.
4. Re-run focused move gesture/timeline tests and keep the existing single-gap-close changes intact.

## 2026-06-14 single-gap boundary close no-overwrite follow-up

1. Treat `[subtitle][silence gap][subtitle]` boundary-close as a snap-only contract across live drag preview, release commit, and direct ViewModel adjustment paths.
2. Reuse one target-frame normalization before `adjustedRows` so near-boundary release jitter cannot trim/overwrite the neighboring real subtitle.
3. Add focused regressions for live `finishSubtitleBoundaryDrag` and update/finish sessions receiving a one-frame overshoot at the next subtitle start.
4. Re-run focused ContentViewModel and timeline-row tests, then build/install only if the user asks for device proof.

## 2026-06-14 move guide and gap overwrite regression restore

1. Fix arrow-driven rightward segment move so the red guide resolves to the covered row boundary instead of staying inside the next subtitle.
2. Restore the lesson-learned contract for single silence-gap close: no overwrite action, no merge/overwrite popup, just attach to the gap boundary.
3. Add focused regression coverage for the screenshot-shaped rightward `singleEdgeMove` path and direct boundary adjustment across one gap.
4. Re-run the move/index/content-model focused suites, quiet generic iOS build, and connected-iPad install/launch.

## 2026-06-14 subtitle move right covered-row guide parity

1. Keep the leftward move UX as the source of truth: when the move cursor is over a timeline row, the red dotted guide must resolve to that row's insertion boundary instead of the nearest unrelated boundary.
2. Route rightward whole-segment moves through the same covered-row boundary path before falling back to generic nearest-boundary snapping.
3. Add a focused regression test where the rightward cursor is inside the next subtitle but closer to its start, proving the guide still snaps to the next subtitle's trailing boundary.
4. Re-run the focused move-manager tests and a quiet iOS build.

## 2026-06-14 subtitle rightward move insertion index fix

1. Modify `gapInclusiveMoveInsertionIndex` and `subtitleOnlyMoveInsertionIndex` in `SubtitleSegmentIndexing.swift` to resolve the rightward move insertion index based on `targetStartFrame` (which represents the segment's resolved start position) instead of the edge-shifted `cursorFrame`.
2. Ensure leftward move calculation is completely untouched (preserving its original and correct behavior).
3. Update `SubtitleSegmentIndexingTests.swift` to align the test expectations with the corrected start-frame threshold logic.
4. Re-run focused indexing unit tests, verify build correctness, and deploy to the connected iPad.

## 2026-06-14 subtitle move finish-preview lockstep hotfix

1. Make whole-segment move finish commit the exact last previewed move resolution instead of recomputing from the release frame.
2. Preserve the red dotted guide as the source of truth for final reorder so release-time smoothing cannot jump one subtitle farther.
3. Add a focused gesture-manager regression test using the owner screenshot timing pattern where preview sits on one boundary but release drifts past the snap midpoint.
4. Re-run the smallest move tests that cover gesture finish + reorder semantics.

## 2026-06-14 boundary-cursor whole-segment move rewrite

1. Stop whole-segment arrow move from deciding reorder position off the raw dragged start frame before boundary snapping has resolved the visible move cursor.
2. Move subtitle-only reorder index math into `SubtitleSegmentIndexing` and make it count the resolved boundary cursor symmetrically for both left and right move mode.
3. Add focused proof for the latest owner screenshots: left move should snap to the circled boundary instead of one subtitle earlier, and right move should commit before the subtitle to the right of the red guide.
4. Re-run focused move/index tests, quiet generic iOS build, and connected-iPad install/launch.

## 2026-06-14 subtitle move left covered-row guide hotfix

1. Stop left-move cursor snapping from choosing the nearest boundary when the cursor is already over a subtitle or silence row.
2. Snap covered-row moves to that row's end boundary so dragging over "Here 78" shows the red guide at the white-circled boundary before "78".
3. Add policy and gesture-manager tests for the screenshot frame layout.
4. Re-run focused move tests, generic iOS build, and connected-iPad install/launch.

## 2026-06-14 subtitle move guide source-of-truth follow-up

1. Restore whole-segment move finish semantics so `targetStartFrame` means the moved segment's destination start, not the red cursor frame.
2. Render the move-mode red dotted guide directly from `segmentMoveInsertionCursorFrame` so the visible guide is the same insertion boundary used by the live move resolution.
3. Update focused index/reorder/snap-guide tests to cover the user scenario with start-frame commit input and cursor-frame display output.
4. Re-run the focused move tests, generic iOS build, and connected-iPad install/launch.

## 2026-06-14 subtitle move commit cursor-index hotfix

1. Make whole-segment move commit use the same gap-inclusive cursor frame that draws the red dotted insertion guide.
2. Stop rightward commits from adding the moved segment duration a second time when resolving destination index.
3. Add focused tests proving a right move inserts before the subtitle to the right of the red guide, and that leftward moves keep a visible cursor range.
4. Verify with move/index tests, generic iOS build, and connected-iPad install if the patch lands.

## 2026-06-14 subtitle editor edit visibility + mode split refactor

1. Stop subtracting the full software-keyboard height from the top subtitle-editor panel; clamp it only when the panel actually intersects the keyboard.
2. Split subtitle-editor edit-mode entry/layout ownership and subtitle-segment edit-mode entry/layout ownership into separate `EditorCanvasView` extension files.
3. Keep shared focus-transfer/keyboard-navigation policy in the common keyboard file so existing focus-retention fixes remain authoritative.
4. Prove with focused widget-layout/keyboard tests, a quiet generic iOS build, and connected-iPad install/launch.

## 2026-06-14 subtitle move index rewrite

1. Add a dedicated subtitle index policy that separates gap-inclusive display/move indices from gap-excluding export cue indices.
2. Store the index snapshot in `ContentViewModel.TimelineCache` so subtitle load/update keeps both index maps resident with the derived timeline rows.
3. Rewrite whole-segment move insertion/reorder math to use gap-inclusive row order for cursor, preview, and commit.
4. Keep SRT export numbering gap-free through the same index policy and prove the four left/right gap/no-gap move examples with focused tests.

## 2026-06-14 AV1 edit-entry freeze + keyboard-hide cancel rewrite

1. Keep the AV1 SwiftVLC drawable stable across subtitle edit/keyboard layout changes by keying the player view only to the actual SwiftVLC player identity.
2. Replace keyboard-did-hide finalization with an explicit "hide began from active text input" guard so transient keyboard hide notifications during first focus acquisition cannot cancel edit mode.
3. Remove the hidden subtitle-editor preload text input so selected display rows do not create a competing UIKit text view before real edit entry.
4. Prove with focused keyboard/focus tests, generic iOS build, connected iPad install/launch, then commit/push clean.

## 2026-06-14 move-mode destination rewrite + double-tap focus hardening

1. Replace split segment-move preview/finish math with one resolved destination model so the red dotted guide, yellow move box, and committed reorder all share the same cursor-derived frame.
2. Change whole-segment cursor snapping to the nearest real subtitle boundary, then make the final commit use that same cursor range instead of recomputing a direction-biased insertion.
3. Keep first double-tap subtitle edit entry out of the hidden keyboard-retention responder path while preserving the focus-acquisition shield for stale blur protection.
4. Prove the rewrite with focused move/focus tests, a quiet generic iOS build, and a clean commit.

## 2026-06-14 01.00.04 release closeout

1. Sync the shipping version surfaces to `01.00.04 (29)` across `AppVersion`, Xcode project settings, release tests, and current-truth docs.
2. Keep the current dirty worktree intact, verify the touched editor/move/focus/routing batch with the smallest focused proof set, and record the exact results.
3. Commit the full intended dirty batch, push `main`, reinstall on the connected iPad, and finish with a clean worktree plus updated closeout notes.

## 2026-06-14 subtitle editor double-tap focus-acquisition rewrite

1. Replace the fragile "pending transfer only" protection with an explicit subtitle-editor focus-acquisition shield that stays alive from double-tap entry until the new text view claims first responder and stale blur/hide notifications have safely drained.
2. Route subtitle-editor blur handling, keyboard-hide dismissal policy, and transfer cleanup through that shared shield so double-tap entry cannot collapse back to `.normal` during the async `becomeFirstResponder` gap.
3. Prove the rewrite with focused `EditorTextInputNavigationControllerTests` and `KeyboardNavigationOverlayPolicyTests`, then rebuild and reinstall on the connected iPad for real software-keyboard validation.

## 2026-06-14 subtitle editor visible-target + AV1 edit-mode resume hotfix

1. Give the subtitle editor panel an explicit visible-target subtitle ID so entering timeline segment edit mode always scrolls the matching row into view even when selection state itself does not change.
2. Keep that visible-target priority aligned with the current editing mode by preferring timeline-edit ID, then subtitle-editor ID, then selected/active subtitle fallback.
3. Recreate the SwiftVLC AV1 video surface when subtitle edit-mode dismissal interception toggles so the software video view does not stay visually frozen after keyboard-driven edit entry/exit layout changes.
4. Prove the behavior with focused `SubtitleEditorScrollFollowPolicyTests`, a quiet generic iOS build, and then reinstall on the connected iPad because the owner already asked for device download/install.

## 2026-06-14 arrow-only whole-segment move simplification hotfix

1. Temporarily disable subtitle-body drag and subtitle-body long-press whole-segment move entry so the only remaining move-mode path is the boundary-arrow yellow-hold flow the owner approved.
2. Make the arrow-driven whole-segment preview box anchor to the same red dashed guide frame that the move preview uses, with leftward moves treating the red guide as the box start and rightward moves treating the red guide as the box end.
3. Hide boundary-adjusted neighbor chrome during that arrow-only move preview so only the approved red guide line plus the yellow box remain visible.
4. Prove the narrowed contract with focused `SubtitleFrameTrackGestureManagerTests` coverage and a quiet iOS build.

## 2026-06-14 subtitle segment editor visibility + double-click hotfix

1. Lift the subtitle-segment editing viewport high enough to keep both the segment track and the global canvas visible above the iPad software keyboard, using the same panel metrics that drive the live layout.
2. Keep subtitle-editor double-click entry reliable by switching the display-text overlay from the fragile manual second-tap filter to explicit UIKit single/double tap recognizers.
3. Re-run the narrow keyboard-lift policy tests and a quiet iOS build so the hotfix is proven without expanding into broad simulator coverage.

## 2026-06-14 delayed keyboard-hide focus retention hotfix

1. Treat delayed `keyboardWillHide` notifications from a previously resigned subtitle text view as stale when either subtitle-editor or timeline text focus is already active again.
2. Keep the software keyboard hide key as a real edit-exit path only when no text input focus, floating navigation interaction, or pending transfer is active.
3. Prove the policy with `KeyboardNavigationOverlayPolicyTests` plus a quiet generic iOS build.

## 2026-06-14 segment drag-and-drop viewport hotfix

1. Make subtitle body drag movement map to raw drag translation for fixed-length segment moves so crossing gaps/segments and reordering is consistent regardless of finger contact point.
2. Keep silent-gap traversal behavior tied to the global magnet toggle: when magnet snapping is disabled, gap attachment/snap previews must stay off and only move-range preview should remain.
3. Reveal the moving segment range directly from timeline content coordinates during drag so dragging beyond the current viewport keeps the box visible like a drag-and-drop interaction.
4. Validate with focused move-manager tests for snap-off behavior, neighbor reordering preview, and then a quiet target build.

## 2026-06-14 segment-move gap-only movement preview alignment hotfix

1. Make segment-move gap-direction drag explicitly suppress gap-attachment snap feedback, so the dragged segment keeps moving as a fixed-length yellow box while traversing silence.
2. Preserve existing subtitle-boundary red-line preview for subtitle-side snaps even when gap suppression is active, so only gap-only movement mode switches to box-only preview.
3. Align segment move commit behavior with the move-preview magnet policy (including gap-suppression expectations) so preview and finish results match by default.
4. Verify with focused `SubtitleFrameTrackGestureManagerTests` and `ContentViewModel` behavior-focused checks for segment move near silence before wider release verification.

## 2026-06-14 floating left-right cursor retention hotfix

1. Keep floating keyboard left/right cursor buttons from ending the text navigation interaction before the touch-ended phase.
2. Preserve both timeline subtitle-segment edit mode and subtitle-editor row edit mode when the cursor is already at the text start/end and cannot move further.
3. Prove the fix with focused text-input navigation tests plus a quiet generic iOS build.

## 2026-06-14 magnet-off single-gap attachment split hotfix

1. Treat single-gap attachment as magnet behavior: when magnet snapping is disabled, boundary drags must not force the dragged edge onto the far subtitle boundary.
2. Keep one-gap overwrite popup suppression separate from magnet attachment, so exact/inside-gap closes remain quiet while real subtitle overlap still routes through the overwrite/popup contract.
3. Prove the split with focused boundary-adjustment and gesture-manager tests before any wider validation.

## 2026-06-14 AV1 pause/scrub preview surface hotfix

1. Treat SwiftVLC's video surface as the only live AV1 preview during pause, seek, and timeline drag; keep generated thumbnails out of those paths so a stale first-frame image cannot cover the player.
2. Preserve the initial AV1 media-open thumbnail only as a load-state fallback, then clear it on any live AV1 seek or playback state change.
3. Prove the change with a focused iOS build and the closest playback/timeline model tests available in this repo.

## 2026-06-14 Jammini active conversation auto-discovery hotfix

1. Replace the duplicated Jammini conversation lookup in `ios/Scripts/jammini_delegate.sh` and `ios/Scripts/jammini_watchdog.sh` with one shared resolver that can detect the active Dex root conversation and the active/nearest Jammini Teamwork conversation for the current Taption workspace.
2. Prefer Antigravity's real active-conversation signal first, then fall back to the workspace/repo conversation graph so older or off-screen project roots do not steal routing from the current active Taption thread.
3. Re-run `jammini_watchdog.sh --status`, `jammini_delegate.sh --dry-run`, and an actual `jammini_watchdog.sh --ack-probe` check so both canonical root and worker handoff IDs are proven from the local Antigravity state.

## 2026-06-14 undo-redo haptics + single-gap fast-flick overwrite threshold hotfix

1. Trigger one consistent medium haptic on successful subtitle undo/redo across multi-finger, floating-button, and keyboard-driven edit-history paths without double-firing on the two-finger/three-finger gesture layer.
2. Keep move-mode entry haptics explicit on both subtitle-body long-press and boundary-arrow long-press entry paths through the same shared medium-impact helper.
3. When a boundary drag crosses exactly one silence gap, keep partial overlap with the neighboring subtitle attached as a plain snap; only allow overwrite/popup once the dragged edge reaches the far boundary of that neighboring subtitle.
4. Prove the batch with focused edit-history and boundary-drag tests plus a quiet build.

## 2026-06-13 phase-2 aggressive ownership refactor

1. Replace the three timeline drag session optionals in `ContentViewModel` with one `TimelineDragSession` enum so boundary, segment move, and selection move cannot be active at the same time.
2. Collapse timeline/subtitle-editor focus-loss handling in `EditorCanvasView+Keyboard.swift` into one shared text-focus handler while preserving keyboard-hide and hardware-Enter exit contracts.
3. Reduce export-render loop memory pressure in `SubtitleVideoExportRenderer` / `BurnedSubtitleVideoExportRenderer` by scoping per-frame CoreGraphics/CoreImage objects and reusing stable renderer resources.
4. Prove each behavior-preserving refactor with focused drag/keyboard/export tests plus a generic iOS build before any commit/push.

## 2026-06-13 repo-wide hotfix cleanup and state ownership refactor

1. Re-audit the current clean `main` for hotfix-shaped code across structure, state ownership, algorithms, state machines, and memory/performance lifecycle before changing behavior.
2. Delegate bounded support reviews to Jammini roles (`한결`, `서린`, `유진`) and let Dex adopt only concrete, low-risk findings with focused proof.
3. Start with behavior-preserving refactors that remove resource/state ownership from oversized ViewModel/UI seams; first target is AV1 SwiftVLC playback lifecycle extraction out of `ContentViewModel`.
4. Keep UI/UX contracts unchanged unless the owner explicitly asks for a behavior rewrite, and prove each adopted refactor with focused tests plus generic iOS build.

## 2026-06-13 SwiftVLC AV1 software playback + subtitle interaction hotfix

1. Route AV1 source preview through SwiftVLC/libVLC only when the loaded media codec is AV1, keeping ordinary AVFoundation playback unchanged and keeping burned-subtitle export output on HEVC/H.265.
2. Broaden subtitle-segment long-press move entry so any non-gap subtitle segment can enter fixed-duration whole-segment move mode from body or arrows.
3. Double the subtitle editor text-line spacing/margin from the current visual value and prove the behavior with focused policy/build tests.

## 2026-06-13 single-gap overwrite popup suppression hotfix

1. Restore the boundary-drag contract so covering exactly one silence gap does not open the merge/overwrite popup and instead just deletes the gap and attaches the subtitle boundary.
2. Preserve the original boundary-drag source and drag context when a long hold promotes the arrow from detached `singleEdge` to `singleEdgeMove`, so a slow hold cannot rebase popup logic onto an already-previewed subtitle state.
3. Prove the fix with focused gap-close merge-proposal tests and add the contract to lessons learned.

## 2026-06-13 AV1 playback compatibility + HEVC export hotfix

1. Add a narrow runtime compatibility seam so AV1-backed MP4 inputs can open for playback and waveform/metadata loading without replacing the user's original selected source.
2. Route subtitle-burned video export through the same compatibility override when present, while keeping the final rendered codec on the HEVC / H.265 path.
3. Prove the batch with focused compatibility-policy and export-source tests instead of broad simulator coverage.

## 2026-06-13 text edit touch-dismiss removal hotfix

1. Remove touch-driven edit dismissal for both `EditorMode.editingSubtitleEditor` and `EditorMode.editingTimeline`, including the global outside-touch detector plus trackpad/video widget intercept paths.
2. Keep software-keyboard hide as the only iPad on-screen-keyboard exit path, and keep hardware Enter as the explicit external-keyboard exit while removing hardware Escape-based teardown.
3. Prove the contract with focused touch-dismiss policy tests and the existing keyboard-hide regression coverage, then record the UX rule in lessons learned.

## 2026-06-13 timeline keyboard lift regression hotfix

1. Restore the timeline subtitle-segment edit contract so the segment panel lifts above the iPad software keyboard again when `EditorMode.editingTimeline` is active.
2. Re-anchor both the root keyboard safe-area ignore rule and the subtitle-segment panel bottom inset to the same shared keyboard-edit policy so timeline and subtitle-editor modes cannot drift apart again.
3. Add a focused keyboard policy regression test plus a lesson note that explicitly protects this timeline keyboard-lift UX from future changes.

## 2026-06-13 ads internal-channel fallback hotfix

1. Restore `AppEnvironment.isInternalBuild` so clearing `adminModeOverride` on launch no longer drops the internal build channel to release-only behavior.
2. Re-enable internal-channel sample-ad fallback for banner, interstitial, and rewarded flows by fixing that shared environment contract instead of patching each ad owner separately.
3. Prove the fix with focused monetization tests that cover internal-channel launch state plus sample-ad fallback paths.

## 2026-06-13 boundary arrow visual-size hotfix

1. Reduce only the visible subtitle-boundary arrow icon size so the arrows look smaller on the segment edge.
2. Keep the existing subtitle-boundary arrow touch target unchanged so drag/tap hit reliability does not regress.
3. Prove the change with focused boundary-handle visual and arrow-layout tests.

## 2026-06-13 whole-segment long-press deferral hotfix

1. Disable the screen-hold whole-segment move entry again so subtitle-body long-press no longer enters move mode or shows the yellow move chrome.
2. Remove the current user-facing whole-segment move wording from active help/term docs and mark the feature as deferred instead of currently available.
3. Move the feature to the long-term roadmap for a later gesture redesign, then prove the rollback with focused policy, chrome-style, and help tests.

## 2026-06-13 floating keyboard dismiss-safe zone hotfix

1. Treat the full floating keyboard control frames for both subtitle-editor and timeline edit modes as dismiss-safe touch zones so near-miss taps on the floating controls cannot collapse text editing.
2. Keep actual button activation behavior unchanged while making the overlay window swallow touch misses inside those control frames instead of letting them fall through to outside-dismiss handlers.
3. Prove the geometry with focused `KeyboardNavigationOverlayPolicyTests` coverage for both control layouts.

## 2026-06-13 whole-segment long-press reorder hotfix

1. Restore subtitle-body long-press entry so holding anywhere on a subtitle segment arms whole-segment move mode with yellow arrows and haptic feedback.
2. Keep ordinary whole-segment dragging fixed-length and collision-clamped, but switch to local cut-style reordering once the dragged segment center crosses an adjacent subtitle center.
3. Show the requested yellow dashed border only while the long-press move is actively dragging, then prove the behavior with focused policy, chrome-style, and subtitle-move tests.

## 2026-06-13 magnet strength display-range hotfix

1. Rebase the settings-menu magnet-strength display scale so the former stored `-5` level appears as displayed `0`, then expose the displayed range as `-10 ... 10`.
2. Keep the runtime snapping math on the stored strength step while extending the weaker-side stored clamp enough to support the new displayed negative range.
3. Prove the mapping and clamp changes with focused `EditorInterfaceSettingsTests` and snapping-threshold tests.

## 2026-06-13 text edit keyboard-specific dismiss hotfix

1. Close both `EditorMode.editingSubtitleEditor` and `EditorMode.editingTimeline` when the iPad software keyboard hide action dismisses an active text-edit keyboard session.
2. Keep external-keyboard Enter exit on the existing hardware-key path for both subtitle-editor rows and timeline inline editing.
3. Prove the change with focused keyboard-navigation policy tests for software-keyboard hide dismissal rules.

## 2026-06-13 silence-segment boundary arrow removal hotfix

1. Disable direct boundary-arrow editing for silence segments so gap rows no longer render left/right arrow handles.
2. Keep subtitle-segment boundary arrows unchanged while removing the silence-segment arrow drag path with the same policy gate.
3. Prove the change with the smallest focused presentation-policy tests covering gap-vs-subtitle arrow visibility.

## 2026-06-13 subtitle body long-press removal hotfix

1. Disable the subtitle-segment body long-press move/merge entry path so holding on a subtitle no longer spawns the stray purple preview segment.
2. Keep existing tap, double-tap edit entry, and ordinary drag/selection paths unchanged while also blocking debug-only forced long-press preview hooks from surfacing the removed behavior.
3. Prove the removal with the smallest focused policy test plus a compile-focused test run on the touched long-press owner path.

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

## 2026-06-12 Jammini ACK route visibility

1. Update `ios/Scripts/jammini_delegate.sh` so delegated packets require both a root-thread `ACK | ...` and an immediate worker-thread `WORKING | ... | packet received` receipt line in Jammini's own conversation.
2. Extend `ios/Scripts/jammini_watchdog.sh` with an ACK probe mode that sends a bounded receipt-check packet and verifies both the root ACK and worker-chat receipt from local Antigravity message state.
3. Sync `docs/cooperation.md` so the receipt-visibility rule and the new probe workflow stay aligned with the helper behavior.

## 2026-06-12 banner ad + save-ad 20 percent hotfix

1. Make the release home-banner load path retry once the banner view is attached to a real root view controller so free-mode top banners cannot get stuck before the first request.
2. Keep the existing 20 percent SRT save-ad contract, but expose its hit/skip reason in runtime logging and prove both branches with deterministic focused tests instead of flaky random coverage.
3. Validate the batch with monetization-focused tests and the smallest install/build proof needed for the connected iPad flow.

## 2026-06-12 subtitle timeline/editor hotfix batch

1. Restore timeline subtitle-segment double-tap entry into `EditorMode.editingTimeline` by removing the recent tap-routing regression without widening unrelated gesture behavior.
2. Stop subtitle-editor navigation arrows from collapsing edit mode on short one-line subtitles by keeping focus transfer or no-op behavior inside `EditorMode.editingSubtitleEditor`.
3. Revert exact single-gap overwrite popup behavior so covering one silence gap simply deletes the gap and attaches/extends the dragged subtitle, while real subtitle overwrite still keeps the popup contract.
4. Defer whole-segment subtitle-body long-press move until a later UX redesign reintroduces it with stable preview anchoring, correct touch targeting, and reorder proof.
5. Increase multi-finger undo/redo haptic visibility and update the magnet-strength scale owners/tests once the requested `-10 ... 10` mapping is locked.
6. Prove the batch with focused timeline/editor unit tests instead of broad simulator coverage.
# 2026-06-16 Taption 01.00.09 aggressive refactor + review + release

We will execute `01.00.09` as a focused release-hardening batch, not a public-scope expansion. The public scope stays `iPad landscape + iPad portrait integrated edit mode`, while `Common / Release / Beta` ownership, edit-session state, and public-path lifetime rules are tightened before ship.

## Ordered Passes

### 1. Findings freeze and cutline audit
- Re-scan release owners for dead code, stale async owners, gating drift, and long-file split seams.
- Classify findings into `release-now`, `release-safe-later`, and `post-release`.
- Sync the current cutline truth into active docs before further file movement.

### 2. Edit-session and gating consolidation
- Replace thin parallel edit flags with one `EditorEditingSession` source of truth under `EditorMode`.
- Move `Common / Release / Beta` visibility decisions into a testable gating policy owner instead of scattered `surfaceMode == .beta` checks.

### 3. Public-path lifetime cleanup
- Remove remaining public-path `Task.detached` usage where parent cancellation/teardown must be preserved.
- Keep waveform, speech-region, and voice-recording export work explicitly owned and cancellable.

### 4. File-boundary restructuring
- Split long files by ownership seam, starting with `AppUIStrings` and touched edit/gating owners.
- Avoid cross-boundary merges between `Common`, `Release`, and `Beta`.

### 5. Release closeout
- Run focused edit/gating validation and generic build.
- Sync docs, version/build truth, release note, and handoff surfaces.
- Leave deeper `ContentViewModel` physical session-object breakup as `release-safe-later` unless a focused gate fails.

## 2026-06-20 edit-mode playback cursor follow hotfix

1. Keep the shared normal playback subtitle-focus sync, but let `.editingTimeline` consume playback-driven `selectedSubtitleID` changes as real text-transfer targets instead of suppressing them.
2. Preserve the existing scrub/global-canvas suppression and keep playback gap selections from stealing the inline text cursor.
3. Prove the patch with focused policy tests plus the existing landscape/portrait timeline playback UI coverage.
