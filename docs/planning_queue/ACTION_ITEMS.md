# ACTION_ITEMS

Only durable unfinished outcomes belong here. Live shift state comes from the
current request and current-session evidence; candidate-specific gates belong in
the active release note; proof methods belong in repository skills. Remove an
item when its outcome is complete. Git retains completed history.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- Source and focused simulator proof are in `main`. The only open gate is the
  installed-candidate physical motion proof, owned by `PV-006`; installation
  and version readback alone do not close it.

### RB-002 — Cut the first stable public candidate

- Freeze the intended source scope only after release blockers are closed,
  reconcile all active worktrees, then perform one candidate version/build cut
  immediately before the requested physical install, archive or TestFlight
  cycle.
- All required source, test, build, install/readback, physical interaction and
  distribution evidence must identify the same candidate revision. Apply the
  public-candidate gate in `docs/quality_validation/VALIDATION.md`.

### RB-003 — Prove `.finalier` package durability under faults

- The versioned `.finalier` package, generation save, media relink and
  Consolidate Media are shipped (`FinalierProjectStore`, schema in
  `docs/project_reference/boundaries/project-storage.md`); no legacy
  `.aissproj` compatibility exists by owner decision.
- Fault injection is proven in `FinalierPackageIOTests` (a kill at every publish
  step, write and I/O failure at every operation, low storage, cancellation, a
  corrupt newest generation) and `FinalierProjectStoreTests`.
- Remaining: prove on a physical device that the last valid generation survives
  interruption, low storage, a crash during publish and an iCloud conflict, and
  that a protected external bookmark relinks after the source volume returns.
  Record the evidence in `ios/Reports/PKG015F504/`.

### RB-004 — Sign off reviewed Korean public localization

- `build_localization.py report` shows every Korean shipping entry authored
  (0 N/A). Remaining: one owner review pass of the authored Korean on shipping
  UI, Help, recovery/error, model lifecycle, privacy/consent and accessibility
  surfaces, then closeout with a same-candidate zero-missing report. English
  remains the source language; runtime Apple translation is not Korean truth.
- Two passes done on 2026-10-28, both on the authored source under
  `Language/screens/` rather than the generated catalog — editing the catalog is
  silently undone by `build_localization.py write`.
  **First pass** (mechanical, 3,643 entries): two real defects, `변경사항 없습니다`
  → `변경 사항이 없습니다.` and `자막영상` → `자막 영상` in four places including the
  shipping menu title. Everything else the sweep flagged was not a defect —
  106 entries identical to English are codec/brand/format tokens, 107 with no
  Hangul are the same set, and the 11 placeholder mismatches are Korean
  legitimately dropping the plural suffixes `{value2}`/`{value4}`.
  **Second pass** (linguistic, this one): the feature *Split* had two names. The
  shipping UI says `자막 분할` / `클립 분할` / `분할 적용·취소`, but the Help
  guidebook said `자막 나누기`, `클립 나누기`, `나누기 창`, `나누기 및 병합` — and
  `guide-04-06-split.body` used `자막 분할 창` and `나누기 창` for the same popup in
  one sentence. Fourteen occurrences across four files now say `분할`, so Help
  teaches the word the button carries. `무음을 컷으로 나누기 스위치` became
  `무음 컷 분할 스위치` to match `silenceCutSplitTitle`.
  Checked and left alone, because they are not drift: `컷`(noun) / `자르기`(verb) /
  `분할`(split) mirror the English cut/split distinction and map consistently;
  `비디오` appears only in the panel name `비디오 플레이어` and `비디오 클립`;
  `작업` in project strings is Korean for "work" (`저장한 작업`), not a second word
  for project. An earlier tally that looked like `내보내기` vs `보내기` was my own
  bug — `보내기` is a substring of `내보내기`.
  **Visual pass, 2026-10-29, physical iPad Pro 12.9 in Korean**
  (`KoreanCopyVisualCaptureUITests`, launch arguments only): the five guide
  steps that carry a changed title or callout and the export menu render
  without truncation — `자막 분할`, `Shift로 분할 창 열기` with `분할 창` /
  `분할 위치`, `클립 분할`, `투명 자막 영상 내보내기`, their table-of-contents
  rows, and the `자막 영상 출력` button all fit. Found while looking, not caused
  by the copy change: `guide-07-08-silence-cuts` shows an *English* captured
  screenshot in Korean Help, and `guide-04-06` / `07-02` / `10-03` still show
  the capture placeholder, so their body text was not on screen to judge.
  Not captured on glass: `변경 사항이 없습니다.` — reaching it means pressing Save
  in the Auto Caption menu, which on the owner's device makes the visible Caption
  Queue adopt the settings. `AutoCaptionSettingsUITests` now matches the new
  wording instead of the old `변경사항 없습니다`.
  The guide those passes checked was deleted on 2026-11-03, so the guide findings above no
  longer apply. The tutorial, welcome and chapter copy in
  `Language/screens/help_tutorial_core.json` is new and has had no owner read.
  Still open: the owner's own review pass this item requires.

## Osmo collection workflow

### COL003F295 — Persist and edit a 21-video collection

- Shipped: the collection manifest and child-project store
  (`TaptionCollectionManifest`, `BatchCaptionCollectionStore`), proxy-to-original
  linking (`CameraProxyVideoAsset`, `BatchCaptionQueueOriginalMediaResolver`,
  `SmartCutOriginalSourceAdapter`), active-child save on card switch and
  restart with surviving media. Owners are in
  `docs/project_reference/boundaries/batch-queue.md`.
- Before a combined cut output, duration (within one frame), FPS and rate-exact
  frame-boundary mapping are checked (`BatchCaptionQueueOriginalMediaResolver`,
  `SmartCutOriginalSourceAdapter`). Nothing compares the frames themselves, so a
  proxy offset from its original by a frame or two still passes.
- Remaining: prove frame correspondence between each LRF proxy and its original
  MP4 on the owner's pairs; support the final-video return from LumaFusion/Final Cut
  and test the actual exchange formats independently (selecting a file does not
  prove project compatibility).
- Acceptance: inventory and pair the owner's 21 original MP4s and LRFs from My
  iPad/Downloads on the device; the existing 20-proxy evidence does not close
  this gate.

## Physical verification

### PV-001 — Representative frame-exact editing pass

- On the owner's representative long project, verify direct touch and trackpad
  drag, reversal, playback, pinch/zoom, subtitle move/trim, clip trim, normal ↔
  edit transitions, software keyboard and real hardware keyboard states.
- Exercise packaged clip trim, split, move and delete plus dissolve add, resize
  and removal, then save/reopen. Preserve exact source/project frames, clip
  identity/order, transition duration, subtitle identity/timing and media
  metadata throughout the round trip.
- Judge video, ruler, waveform, playhead, clips, subtitle blocks/text,
  selection and highlights at one canonical project frame. Confirm transient
  presentation updates per input sample and one document/undo/save commit on
  release.

### PV-002 — VAD-to-final-boundary timing quality

- Run Auto Caption on representative real speech on the candidate SHA/build and
  retain the device log plus the generated subtitle artifact.
- Confirm the processing record is exactly `VAD -> Whisper using VAD
  boundaries -> language packaging once -> word/speech-edge refinement ->
  learned readability timing -> short-gap resolution (verified local boundary
  model, otherwise deterministic 50:50 integer-frame VAD-gap midpoint) ->
  exact-cut finalizer once -> publish`;
  there must be no second model, timing or snap pass hidden in a post-publish
  callback.
- For each selected utterance, compare the previous speech end and next speech
  start from VAD with the final subtitle frames. Prove that the previous cue end
  and incoming cue start meet at the verified model frame or, when no verified
  value exists, the deterministic 50:50 VAD-gap midpoint; long silence remains
  unchanged.
- For every claimed neural result, require `boundary_dl`/`value`,
  `actual_neural_inference=true`, model version `1.0.0` and the bundled artifact
  SHA in runtime metrics and persisted provenance. Separately exercise one
  unavailable or invalid model result and prove the recorded source switches to
  `midpoint_50_50` rather than claiming neural inference.
- Check exact-cut sovereignty, final frame boundaries and visible subtitle
  timing. Record each boundary source/status plus the model/VAD/packaging identifiers,
  candidate SHA/build and representative media so a later run can be compared
  rather than inferred.

### PV-003 — Export and professional-editor handoff

- Reopen a FINALiER project and validate its current video, subtitle and FCPXML
  outputs with first/middle/last editable caption text and timing, linked media,
  clip order and in/out ranges.
- Keep native LumaFusion package compatibility unclaimed until a documented
  schema or accepted user-owned sample passes. Repeat the burned-subtitle export
  lane on required iPhone hardware and keep codec, orientation, duration/FPS,
  audio, styling, cancellation, memory and thermal evidence separate.

### PV-004 — Distribution and account closeout

- Complete archive, TestFlight/App Store processing, metadata, screenshots,
  review notes, price, privacy declarations and submission readiness only for
  the selected public candidate. Account-side state does not close source or
  physical behavior gates.
- The app gives `support@bokkiyaw.com` for privacy requests (2026-11-06, owner), support
  and bug report Bcc; the public site still needs the same change. Confirm both mailboxes receive mail
  before a public candidate. The App Store Connect app name must also read FINALiER.
- The app's marketing/support URL is now `https://bokkiyaw.com/finalier/` and its privacy URL
  `https://bokkiyaw.com/finalier/privacy/` (2026-11-07, owner). The site must serve both
  (draft pages: `ios/Reports/HLPTUT1106/web/`), and App Store Connect must carry the same URLs
  before the old `github.io` pages are retired.
- The FINALiER page on bokkiyaw.com has no app screens yet. Take them from a candidate with
  the bundled sample only; production deploy belongs to the site's owner session.

### PV-005 — Physically validate the adopted sealed cut analysis v1.1

- On representative 4K iPad and iPhone media with natural camera motion,
  angle changes and similar-but-different backgrounds, retain same-revision
  accuracy, elapsed, thermal, memory, cancellation, progressive-split ordering
  and false-positive evidence. Record the loaded v1.1 runtime tag/source, exact
  frame sets, and decoded/candidate/verified/rejected counts; higher sensitivity
  may equal (but must not lose or move) lower-level detections. The synthetic Mac
  fixture closes the algorithm contract but does not close physical-device,
  real-footage or long-video performance.

### PV-006 — Validate retained-page and waveform-cache performance on iPad

- On the installed candidate, exercise settled playback, rapid bidirectional
  direct-touch and trackpad drag, pinch release and a memory-pressure
  contraction with representative long media. Verify no blank lane, stale
  raster, frame drift or visible resolution downgrade.
- Join `waveform_surface_state` and `materialization_window_resolve` by
  `retained_page_generation`, `retained_frame_lower` and
  `retained_frame_upper`. The ruler/waveform host, subtitle GPU page and
  subtitle materialization interval must report the same capacity and packet
  boundary, including immediate contraction under pressure and stable capacity
  during ordinary interaction.
- Preserve cold extraction, memory-hit and disk-hit `waveform_loaded` rows.
  Confirm `cache_work_main_thread=false`, bounded
  `in_flight_extraction_count`, resident and eviction bytes, mapped-read and
  atomic-write latency, prune counts, I/O failure status and actual stale-result
  rejection. A shared extraction must persist its result once per extraction.
- Retain the current-session device log and motion recording. Installation and
  version/SHA readback alone do not close this physical behavior gate.
- Candidate 349 also changed three waveform/track behaviors that only simulator
  compilation and existing suites have seen. Observe each on the installed
  build: a nil Metal drawable replays the latest presentation once per
  generation (a paused waveform converges without a new input); a resident
  buffer result dropped because the adaptive byte limit moved is prepared again
  at the current limit (speech overlay appears after a memory-pressure change);
  and backgrounding during a boundary drag or selection move cancels the preview
  and leaves the next sweep selectable.

### PV-007 — Physically validate Clip Reorder scrolling and delayed lift

- The source contract (shared filmstrip position, 0.5-second lift, original
  position badges, Reset without commit, hidden playback widget during the
  mode, filmstrip top on the special-buttons line) is shipped under
  `UI/Release/Features/ClipReorderMode/`; only the physical gate is open.
- On the same installed iPad and iPhone candidate, validate slow and fast
  horizontal swipes beginning on selected and unselected thumbnails, subtitle
  columns and the upper region; stationary selection; the exact lift threshold
  and red-border transition; seek tracking; direction reversal; first/last
  bounds; edge auto-scroll; first-visible thumbnail latency and zero persistent
  blanks; 213-clip responsiveness; first-subtitle alignment; compact-width
  layout.
- Playback evidence: while Clip Reorder is active, confirm the main playback
  widget stays hidden for the entire mode and the stored Top/Bottom setting is
  unchanged; after exit, confirm normal Bottom playback is inside the touchpad
  with the mirrored 10pt margin.
- Filmstrip geometry evidence: confirm the thumbnail top edge aligns with the
  special-buttons start line on both device classes while preserving the
  existing seek, lift, scroll and Reset/Confirm behavior.
- Confirm Reset is disabled before a change and during an active lift, restores
  the entry order and stable selection without document, Undo or save mutation,
  and leaves Confirm as the single commit. Installation or build success alone
  does not close this physical touch gate.

### PV-008 — Physically validate timeline edits made during a cut analysis

- Source (`CUTGAP1112`): a cut analysis keeps running and keeps the user's
  edit when clips are split, hidden, trimmed or reordered during the run;
  `VideoClipAnalysisTimelineProjection` places later cuts on the footage they
  were found in, precise recovery heals superseded cuts in place, and a
  timeline edit splits the analysis into linear undo steps.
- Proved on iPad Pro with a 14-minute screen recording at the top step: a
  manual split and a clip hide during the run survive completion, the 478
  drawn cut markers match the expected set, and two undos walk back the later
  analysis cuts and then the hide. An untouched run still yields the same 485
  cuts.
- Still open, unit-tested only: cancelling a run after an edit (no automation
  path cancels mid-run), a trim and a reorder during the run, and redo after
  these undos. Not examined: a timeline that already had hidden clips when the
  run started.
- Known limits to decide on: a cut inside a clip hidden during the run is not
  applied, so restoring that clip later leaves it uncut; in a run that resets
  existing splits, cancelling after an edit does not bring the earlier splits
  back without further undo. Report: `ios/Reports/CUTGAP1112/result.md`.

### PV-009 — Physically validate side-by-side cut-analysis units

- Source (`CUTGAP1112`): `VideoCutAnalysisWindowedRunner` starts bounded units
  in source order and runs up to four side by side on the foreground lane,
  consuming results strictly in order. `VideoCutAnalysisExecutionPolicy`
  limits the count by device memory (7 GB and up four, 5 GB and up two, below
  that one) and returns to one under heat, memory or interaction pressure.
- Proved: on iPad Pro, four 70-second segments at the top step ran 2.48x
  sooner with identical detected frames (`C1_concurrent`); on the simulator,
  the 30-minute 4K source gave the same 230 cuts, 91 seeds and 27 windows one
  at a time and four at a time (`sim_side_by_side`).
- Still open, needs the iPad: the full 30-minute run through the product
  runner (`P1_p9_wide4`) for wall time, cut identity against the earlier
  one-at-a-time run, long-run heat and real peak memory. The simulator sampled
  1,581 MB with four units against 243 MB with one, so the memory thresholds
  are provisional until a device figure exists; a 6 GB or smaller iPhone has
  not been measured at all. Not examined: the recovery stage and the editor
  path with units side by side.
- Resume: `zsh Reports/CUTGAP1112/build_tests_host.sh`, install over the
  existing test host, then `zsh Reports/CUTGAP1112/app/run_app_long2.sh
  P1_p9_wide4 9 standalone_manual 0
  AISS_CUT_ANALYSIS_BENCHMARK_FORCE_EXTERNAL_POWER=1` from `ios/`. Report:
  `ios/Reports/CUTGAP1112/result.md`.

## Bug

### BUG-002 — Physically close similar-speaker A/B quality

- The source and simulator lane is complete: the device harness requires an
  explicit built-in or FluidAudio engine and paired ground truth, records full
  engine/model provenance, scores speaker ids after permutation matching,
  requires complete labeled-sample coverage, preserves canonical subtitle
  truth and cancels a timed-out run. Do not replace these gates with a selected
  model label or an arbitrary accuracy threshold.
- Run both engines on the same representative two-similar-voice media and
  labeled sidecar on one candidate SHA/build. Retain the logs and compare
  separation confidence, cluster scores, minority-window share, assigned and
  unassigned samples, permutation-invariant accuracy, false merges/splits,
  elapsed time, memory and thermal state.
- Close this item only when each log proves the requested engine actually ran,
  ground-truth measurement is complete, subtitle text/order/ids/timing remain
  exact and the representative failure is characterized well enough to accept
  the current policy or approve a separate policy change.

### BUG-003 — Physically close reopened-project video-info diagnostics

- The source and simulator lane is complete: an unread reopened presentation
  emits `video_info_opened` as pending, then one
  `video_info_metadata_reconciled` event from the exact displayed rows. Missing
  source references fail closed as unavailable, and dismissing during a read can
  restart without leaving the popup on `Checking…`. Public diagnostics mask the
  displayed-row payload and exact location while internal device proof keeps
  the values needed for comparison.
- Reopen a representative saved project on the installed iPad candidate and
  compare the visible container, codec, bitrate, pixel/color, HDR and audio rows
  with the reconciled event from the same popup session. Also dismiss during one
  read, reopen and confirm the metadata settles exactly once.
- Close this item only after a fresh same-candidate log proves there is no stale
  `status=ok` empty snapshot, no indefinite pending state and no disagreement
  between the visible rows and recorded snapshot.

### BUG-004 — Physically close the unified Learning popup

- The source and simulator lane is complete: Settings and Learning consume one
  `PrimaryEditorPopupLayout` contract for compact/regular size, panel inset,
  stack density, header/footer geometry, scroll budget and shared scrim/chrome.
  Focused layout, source and host tests preserve Learning actions, state and
  accessibility routing.
- On the same candidate, open Settings and Learning on one physical iPad and
  iPhone. Compare their measured panel geometry and chrome within each device
  class; verify rotation/compact constraints, scroll-to-last-row reachability,
  footer clearance, close control, tap targets and keyboard/safe-area behavior.
- Close this item only when the physical pair has matching geometry and chrome
  without clipped content or a regular-size fallback on compact width.

### BUG-006 — Measure suspected launch and lifecycle costs before changing them

- Measured with no change warranted: `TaptionApp.init` is 15–51 ms on the owner
  iPad (`ios/Reports/BUG006/result.md`). The 22 `@Published betaDeviceTest*` probes
  have no shipping writer: each write is behind a probe request or an automation
  seam, so they cause no `objectWillChange` churn outside a test.
- Unmeasured suspicions: the E5RT purge branch when a purge is deferred; a leaked
  batch worker model (`BatchCaptionQueueProcessingAdapter` owns a worker
  `ContentViewModel`, see `ContentViewModelTests+ReleasedModelRun.swift`);
  `ContentViewModel.deinit` does not name 19 `Task` properties (save/export tasks
  may be left running on purpose; the others were classified as weak or must-finish);
  the playback refresh in `TimelineViewportCanvas` writes `localPlayheadFrame` from
  an unordered `DispatchQueue.main.async` (at most one frame stale; a naive guard
  risks the earlier frozen-initial-window bug).
- Known and accepted: the editor `ContentViewModel` is owned by `ContentView`
  as a `@StateObject`, so a run in flight finishes before the model is freed;
  `ContentViewModelReleasedModelRunTests` keeps that case as a `withKnownIssue`.
  Revisit only if multi-window scene teardown during a run shows up in a
  measurement.

## Performance

Physical performance gates belong under Physical verification; the current
retained-page and waveform-cache gate is `PV-006`. Open build-cost outcomes
(none changes shipped behavior; each needs a Release archive plus the dependency
graph report and `Scripts/validate_version.sh` before it lands):

### PERF-001 — Trim build and test link surface

- The single `#huggingFaceTokenizerLoader()` call in `LocalLLMRuntime.swift`
  pulls the swift-syntax macro plugin into app and archive builds. Deferred
  2026-11-02: a hand-written loader would copy the macro's tokenizer bridge, and no
  test without an installed model can show it behaves the same.

## Feature

Feature implementation is frozen until all Release blocker outcomes close
unless the owner explicitly changes priority. The owner lifted the freeze on 2026-11-03
for FEAT-001, FEAT-009, FEAT-012, FEAT-014, FEAT-017 and FEAT-022 only (`HLPLND1103`).
All six are in source, with simulator evidence and a partial iPhone 18 run (`SUPDGN1104`, `MEDMGR1104`, `STYPRS1104`,
`REVPKG1104`, `AVTPCK1104`, `THMPOL1104`). Each entry keeps its
remaining gates. Uploaded 364 cannot take a preset name on iPhone portrait; 365 carries the fix
(`ios/Reports/DEVTST1104/result.md`).
Every new feature must first satisfy `docs/project_reference/FEATURE_BOUNDARIES.md`.

### FEAT-001 — Theme and editor-chrome polish

- Consolidate the planned theme-specific contrast, restrained accent usage,
  warm-neutral surface hierarchy, waveform identity, typography hierarchy and
  shared transport/bottom-menu component treatment under one palette and
  metrics ownership change. Preserve interaction, hit targets, accessibility
  and shared iPad/iPhone behavior.
- `THMPOL1104` (2026-11-04, in source, uncommitted): measured first. The
  5,402 text/graphic pairs of all 36 built-in themes and the custom seed
  already clear 4.5:1 / 3:1 (`ios/Reports/THMPOL1104/contrast-before/`), and
  typography already resolves through the semantic tokens, so no contrast or
  type change was needed. Two owner-level changes only: `popupBorder`
  (`EditorChromePalette.swift`) is the theme ink at a wash instead of the
  primary accent, so popup command rows, secondary popup buttons and the
  playhead bubble stop competing with the one primary button and the
  selected state; and the default theme's `timeline.waveform.onDark` is a
  warm parchment (`#E3D9B6`) instead of cool grey so the waveform reads as
  gold-family rather than as a second near-white ink. Ownership is
  unchanged. Before/after PNGs and the pair table: `ios/Reports/THMPOL1104/`.
- Open: owner visual review on device (gate not closed by simulator
  screenshots); the default theme's cool-neutral surfaces, the transport
  island's per-leaf hues (play/pause/edit are search-mode signals pinned by
  tests) and bottom-menu vs transport weight were measured and deliberately
  left as authored.

### FEAT-002 — iPhone portrait editing restructure

- The portrait layout is in source (`IPHN019A1`; iPad and landscape unchanged):
  bottom sheets, collapsible five/nine-button transport pill (six while the
  keyboard covers the key column; 36 pt, key column always visible, above the touch-widget line), three guaranteed subtitle rows
  with a one-row-per-step preview-height handle, centered preview through the
  status-bar strip with a floating top rail, compact time tags, raised tab
  icons, 22 pt zoom strip, wordmark-height splash logo. Owner decisions: keep
  the sub-44 pt touch targets (zoom/toggle 22); the Release env probes and the
  pacer reset stay.
- `PHNCHR1105` is on `main` after 365 and in no uploaded candidate. It moves
  undo and redo out of the portrait tab row, gives Save and Export full tab
  slots, and fits More icons, segmented tabs and popups to the iPhone width.
  Portrait was checked on simulators at 375 and 402 pt. iPhone 18 Pro Max has
  only a landscape capture, on a build before the final Bold toggle inset,
  because UI automation timed out there
  (`ios/Reports/PHNCHR1105/result.md`). The pill now rests above the on-screen
  keyboard, checked on the simulator only. Still open: portrait, popups and the
  keyboard pill on a physical iPhone, popups on a physical iPad, the Release
  stack gate after the keyboard fix, and the first pencil tap after a fresh
  launch, which dropped the keyboard on the simulator. IPHNUX1107 found the
  cause: `SubtitleEditorKeyboardOverlayModifier` branched the canvas, so focus
  rebuilt the editor. It is fixed and passed 15/15 on the simulator; not yet
  checked by hand on a device.
- Candidate 351 (`825b48109`) is uploaded to TestFlight (Internal only; ASC
  processing unconfirmed; `ios/Reports/REL018/result.md`). The iPad Pro 12.9
  and iPhone 18 Pro Max still carry the earlier uncut `16448a7c4` build; no
  portrait layout has been observed by touch on any device. Next, in order: (1) observe by touch on
  the iPhone (device queue): collapsed and expanded pill, handle, top rail over
  the preview, tab row, keyboard editing, landscape, VoiceOver hints/value;
  (2) subtitle list as a three-detent sheet, direct timeline pinch, other
  iPhone sizes. Focused Help is `FEAT-002H`; the regression baseline is
  `ios/Reports/BUG005/result.md`.
- `IPHNUX1107` (2026-11-07, on `main`, not in any candidate) restructures the iPhone editor like a commercial mobile editor:
  - A top bar: Home, title, undo, redo, Save, Export.
  - A six-category tool dock in portrait and landscape.
  - Bottom sheets for the primary and overlay popups.
  - An 18-popup EN/KO inventory test (`ios/Reports/IPHNUX1107/popup-matrix.md`).
  - Done so far: simulator checks, the Release stack gate, the 18-popup EN/KO inventory on the physical iPhone 18 Pro Max, the editor opening on the iPhone 11 Pro, and iPad key-column and menu non-regression on the physical iPad Pro 12.9.
  - Still open:
    - Touch observation by hand on a physical iPhone, including the first pencil tap and the key column without undo and redo.
    - The gesture-anchored, prompt and system popups.
    - `PhoneSurfaceScreenshotUITests` and `PhonePopupInventoryUITests` can fail a relaunch with "start-ch2 never became ready". Only the inventory test retries it.
  - Owner decisions: keep the landscape split as is (subtitle list left, preview right; 2026-11-07); iPhone undo and redo live only in the top bar (2026-11-08); the close/hide tool lives in the Project category and the playback menu always shows all buttons (2026-11-09, `PHNCLS1108`).
- Define a reviewed iPad/iPhone role matrix before hiding or simplifying any
  advanced surface. Project data, edit meaning and reopen/export results remain
  identical; changing the current shared-public-behavior contract requires
  explicit owner approval and device-specific accessibility/QA evidence.

### FEAT-002H — Focused touch-widget and segment-editing Help (`HLPTW1029A`)

- Owner decision 2026-10-29: Help teaches only the touch widget and segment
  (subtitle and clip) editing, in detail and animated; Shortcuts, legal
  documents and version notes stay. Owner decision 2026-11-03 (`HLPLND1103`
  lane C): the catalog-driven tutorial replaces the focused pages, so the
  90-step guide, the recorded tutorial, the topic reference, the focused
  gesture and segment pages, the try-it sandbox and the feature animations were
  deleted with their bundles (`Resources/HelpGuide`, `HelpNatureBlue[KO]`,
  `Assets.xcassets/HelpGuide`), copy, tests, UI tests and capture scripts. The
  `HLP015G503` capture work is closed; its start states
  (`HelpStartStateCatalog`, `HelpStartStateSeam`, `HelpCaptureSession`) stay for
  the device UI tests.
- Steps 1-5 (chapter cards, gesture pages, segment scenes, map, summary,
  mistakes, practice pad, method tabs, comparison page) shipped in
  `ios/Reports/HLPTW1029A/result.md` and were superseded by the catalog-driven
  tutorial (`HelpTourCatalog`, Help home tabs); their code and the open
  per-page audit (`HelpFocusedPagesUITests`) were deleted on 2026-11-03.
  Remaining Help surface: Help home (Get Started, Touch Widget checklist,
  Shortcuts), legal documents, version notes.
- Tell tour: a spotlight, connector and callout card, replayed from Help's Get Started
  tab. `HelpCoreTutorialSubtitleUITests` asserts a spotlight on screen with the card clear
  of it at every step on iPad portrait, iPad landscape and an iPhone simulator
  (`HelpCoreTutorialCardLayout`).
- Owner decisions 2026-11-03 (`HLPLND1103`), on candidate 00.03.55 (361):
  the first start is one welcome screen, the six `HelpTourCatalog.firstRun` steps and a
  finish card, and replaces the 2026-11-02 "tour then tutorial" order. Help lists every
  touch widget function as chapters with saved progress. Each step advances only on its
  exact action; a wrong action keeps the card and says what happened. The control column
  move is taught. The lasso is not: no touch control and no tutorial step. Its keyboard
  shortcut path was left as it was.
- The stop at step 2 reproduced on the owner iPad on 359. Cause: a long press toggles precise
  search and the mode outlasts the drag, so a held drag on one step turned it off on the
  next. Navigation steps now start in normal search; the UI test passes on the simulator.
  The named gesture test passed on the owner iPhone 18 Pro Max (`IPHCRS1103`); the iPad rerun
  has not run: the runner timed out enabling automation mode.
- 360 crashed on opening any media on iPhone: the Release editor overflowed the 1 MB device
  main stack (`ios/Reports/IPHCRS1103/`). Fixed in 00.03.55 (361). Peak on the first-run path
  is 768-832 KB. `build_testflight.sh` now stops at `check_release_stack.sh` (896 KB).
- Open: `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit` fails after its Hide keyboard tap
  (not Return; `ios/Reports/RTNKEY1104/`). With `AISS_FORCE_TIMELINE_INLINE_EDIT` on the iPad
  simulator the keyboard comes back within 1-5 s and the field stays, also with the seam made
  one-shot. The owner's iPad through the pencil does not bring the keyboard back. `SubtitleEditingTerminalExitTrigger`
  says a hide ends editing, so also check on a device whether editing really ends.
  Pencil entry traces show no user hide classified on the simulator; the collapse to a 68.5 pt bar may be
  simulator behavior (unproved). Next: `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` on a device.
- Shortcut practice (`HLPTUT1106`): nine steps cannot be driven by the simulator harness and need a physical keyboard: delete, slice, slice confirm, popup confirm, merge previous, popup cancel, soft break, commit text and edit text.
- Remaining: physical iPad and iPhone pass of the first start, every chapter and the Help
  popup by hand, in light theme, and a VoiceOver pass. Measure the cost of `tutorialAnchors`
  updating `ContentView` state while the tour is hidden before changing it.

### FEAT-003 — Native LumaFusion package compatibility

- Implement or claim native package compatibility only from a vendor-documented
  schema or accepted user-owned sample. Prove relinked media and editable
  first/middle/last text and timing before shipping the claim.

### FEAT-004 — Pexels stock-video search and clip import

- Add optional manual search and caption-derived query suggestions, filters,
  preview, explicit selection, download progress/cancel and ordinary local-clip
  import. Keep network credentials out of the app and retain required source,
  creator and license metadata.
- Automatic insertion, picture-in-picture, multi-track editing and generative
  ranking remain separate scopes requiring explicit approval.

### FEAT-005 — Add a canonical Transcript domain

- Preserve recognition model/version/provenance, language and word-level text,
  start/end frame, confidence, speaker and alternatives independently from
  editable subtitle segmentation and styling.
- Persist recognition engine, model hash/version, word-timing source, VAD
  source and speaker source so STT1/STT2 candidates can be compared without
  silently merging or replacing the original evidence. Route uncertain words
  and provenance mismatches into FEAT-006 Review.
- Derive Subtitle tracks, edit decisions, Script, Translation and Word Motion
  from immutable Transcript snapshots without destroying the original speech
  evidence when a subtitle is edited.

### FEAT-006 — Unify Review, QC, glossary and AI Cleanup candidates

- Build one sequential Review queue over existing lint, damage-scan, overlap,
  recognition-confidence, timing and speaker evidence, then add missing CPS,
  line length/count, gap, safe-area, cut-crossing and terminology checks.
- Add candidate-only detection for Korean filler words, repeated speech and
  user-configurable long silence thresholds. Each finding must show its exact
  time/frame, transcript evidence or duration, confidence and optional speaker,
  then offer play, explicitly approved remove/shorten, keep or ignore-and-next.
- AI must never modify the timeline by itself. It may recommend removal, B-roll,
  a cut transition or scene separation, but only an explicit user action may
  route a finding into FEAT-007's reversible edit-decision path. A deterministic
  automatic fix is still user-invoked and must preview its affected range.
- Reuse one project glossary for STT correction, search, translation and TTS
  pronunciation. Speaker-specific Cleanup filtering may follow the same
  candidate contract; automatic rough cut, Storyboard and Voice Timing linkage
  remain deferred until the owner separately approves them.

### FEAT-007 — Non-destructive transcript-based video cleanup

- Convert approved transcript sentence deletion, long-silence shortening,
  filler-word removal and repeated-take selection into reversible edit
  decisions rather than destructive media writes.
- Show affected frames and before/after duration, support individual and batch
  application, and preserve exact VAD/cut/frame boundaries and undo. Never
  interpret detection confidence alone as approval to edit.

### FEAT-008 — Deliver Word Motion v1

- Start with word timestamps, active-word highlighting, numeric/amount/brand
  emphasis, a bounded motion-preset set, word-level color/size/font overrides,
  saved style presets and glossary-driven preset assignment.
- Defer free paths, 3D, Pencil handwriting, stroke animation and arbitrary
  asset substitution to FEAT-020 and FEAT-021 until this packet-based first
  phase passes timeline, export, memory and Reduce Motion gates.

### FEAT-009 — Add a user-facing Media Manager

- Consolidate existing recovery routes into Missing Media, Relink Media,
  managed-media copy, proxy copy, unused-media cleanup and cache-size controls.
  Offer filename, duration, geometry and content-identity candidates without
  silently accepting the wrong asset.
- Support Photos, Files and external SSD sources while preserving security
  scope and the native package's external-versus-managed media choice.
- `MEDMGR1104` (2026-11-04): Project menu → Media Manager popup
  (`UI/Release/Features/FinalierMedia/FinalierMediaManager*.swift`) lists the
  saved project's records (status, mode, size, frames/fps, geometry, timeline
  use), relinks at any time behind a filename/duration/FPS/geometry/fingerprint
  comparison with explicit confirmation on any warning, copies into the project
  with progress and a working cancel, removes unreferenced external references
  after confirmation (never the file), and shows/clears the existing temporary
  workspace. Simulator proof only. Open: managed-blob removal (no package API;
  listed, not removable), proxy copy as a user action, Photos relink, external
  SSD physical proof, byte-level copy progress, audio-only probe (asks for
  confirmation in the Media Manager; the open-time relink sheet still accepts
  it unvalidated), relink of a managed record still rewrites it as external.

### FEAT-010 — Expand reliable export profiles and media contracts

- Add explicit original, YouTube, vertical, square, H.264, HEVC,
  intermediate-quality, transparent-caption, subtitle-only, Final Cut and
  LumaFusion handoff profiles only where the receiving format is proven.
- Define VFR/PTS, HDR/color transfer/bit depth, audio format/loudness, free-space
  preflight, background interruption and partial-file recovery contracts before
  exposing each profile.

### FEAT-011 — Add limited audio lanes and pluggable voice synthesis

- Keep FINALiER bounded to Original Audio, Narration/Recorded Voice, AI Voice
  and Music/SFX lanes with owned mute/solo, gain, fades, normalization, limiter
  and music ducking semantics; do not expand into a general-purpose multitrack
  NLE.
- Model noise reduction and voice enhancement as optional, non-destructive,
  versioned effects with bypass, preview and export parity. Never replace or
  rewrite the original recording to apply an audio finishing operation.
- Place preset, cloned-local, cloned-remote and system-fallback providers behind
  `VoiceSynthesisEngine`. Persist consented `VoiceProfile` provenance and route
  generated audio through the owned Voice Clip installation path.
- Add Korean number/date/unit/proper-name normalization, sentence or bounded
  duration chunking, silence/crossfade assembly and deterministic cache keys.
  Provider selection remains blocked on EXP-002.

### FEAT-012 — Add consented support diagnostics export

- In source (`SUPDGN1104`): reviewed, consented package with version/SHA, device/OS, model
  versions, resource state, event codes and count/hash project structure, sent through
  Mail or the share sheet. Physical Mail and share proof remain.
- Upload cancellation, server retention and server deletion wait for a server, which
  does not exist.

### FEAT-013 — Incrementally extract legacy feature Stores

- Owner decision 2026-11-03 (`HLPLND1103`): extract in staged, behavior-preserving waves
  across the app rather than waiting for a feature or bug to require each boundary. This is
  still not a rewrite. Timeline core stays under one writer and gets file splits only.
  No wave has started.
- Move project, media, timeline, transcript, subtitle, speech-analysis,
  speaker, style, motion, audio and export state out of shared mutable
  `ContentViewModel` ownership in those waves.
- Each extraction must introduce explicit commands, immutable generated
  snapshots, cancellation and stale-result ownership, persistence compatibility
  and focused tests before removing the old path. Do not mix extraction with
  unrelated UI changes.

### FEAT-014 — Add reusable Style Presets and Brand Kit

- Store reviewed caption typography, color, background, speaker treatment,
  safe-area and Word Motion defaults as reusable project-independent presets.
- A Brand Kit must remain editable, versioned and portable without rewriting
  canonical subtitle text or timing. Preview, project reopen, video burn-in and
  professional-editor export must resolve the same preset generation.
- `STYPRS1104` (2026-11-04): the preset overlay that already
  existed in `SubtitleStylePanelView+Presets.swift` had no entry point and a
  fixed 360/460 pt card; the store was an unversioned bare array. Now: My
  Defaults → Style Presets opens a viewport-sized overlay with save, apply,
  rename, duplicate, delete behind confirmation, Brand Kit export (share sheet)
  and import (Files picker, 1 MB bound, strict decode, clamped values).
  Library is one versioned app-storage document with a save generation; a
  newer or unreadable file is never overwritten. Apply goes through
  `applySubtitleStylePreset` → `applySubtitleStyleSettings` plus a style-only
  undo entry, so preview, project snapshot and export read the same value
  (`ContentViewModelTests+StylePresets`). Word Motion defaults stay out until
  FEAT-008 exists; no in-app kit name editor. Evidence:
  `ios/Reports/STYPRS1104/result.md`.
- Uploaded 364 and 365 do not announce preset messages to VoiceOver. `main`
  restores it from `23a06a865` (`PHNCHR1105`); only a source test covers it, so
  listen to it in the VoiceOver pass.

### FEAT-015 — Add independent Translation tracks

- Derive each language track from a named Transcript or Subtitle source while
  preserving the original text, word timing, speaker identity, provenance and
  user edits. Never overwrite the source track with a translated result.
- Support per-segment review, glossary reuse, stale-source detection, explicit
  retranslation and export-language selection. Local processing remains the
  default; any remote provider requires separate consent, privacy and license
  approval.

### FEAT-016 — Complete editor accessibility

- Provide VoiceOver subtitle navigation and frame-adjustment actions, complete
  keyboard-only editing, Switch Control hit targets, high-contrast and
  non-color-only state, and an explicit Dynamic Type support range.
- Reduce Motion must preserve edit meaning while disabling or simplifying
  motion-caption previews. Canvas and Metal surfaces require equivalent
  accessibility elements and ordered Review-queue navigation on iPad and
  iPhone.

### FEAT-017 — Add an offline review package

- Export a self-contained, privacy-preserving review artifact with proxy or
  owner-approved media, captions, timecoded findings and comments that can be
  reviewed without a FINALiER cloud account.
- Reimport comments through stable project and segment identities, show
  conflicts instead of overwriting newer edits, and exclude source media or
  transcript content unless the owner explicitly selected it for the package.
- `REVPKG1104` (2026-11-04): Project menu / phone More menu →
  Review Package popup (`UI/Release/Features/ReviewPackage/`, core in
  `Core/Common/Review/`). Exports one self-contained HTML the reviewer opens in
  any browser offline (strict CSP with hashed script, every project string
  escaped, no remote URL, localized en/ko): cue numbers, frame-derived
  timecodes, findings, a comment box per cue and a Save button that downloads
  one comments file. Caption text/speakers and media are opt-in, off by
  default, with a plain statement of the contents; media is the timeline's
  referenced originals zipped beside `index.html` through `NSFileCoordinator`.
  Export saves first, builds from the in-memory FPS-corrected subtitles and
  shares through the share sheet; the temp file is removed afterwards. Import
  (Files picker, bounded 2 MB, strict records, bad records counted) is refused
  for another project; comments are reconciled by segment id plus frames and a
  salted text hash into current/changed/vanished and stored per project in app
  storage. Reimport never edits subtitles. Simulator proof only. Open: a
  rendered proxy instead of the originals, comment resolve/reply state, seeking
  the playhead from a comment, physical-device proof, legacy FCPXML projects
  without a sidecar re-key rows on open so their comments show as conflicts.

### FEAT-018 — Defer Storyboard and Publishing handoff until core stability

- After project durability, Transcript, Review, text-based editing and Word
  Motion are stable, derive storyboard cards and publishing metadata from
  immutable project snapshots without becoming a second project authority.
- First scope is an exportable handoff package and platform-ready metadata.
  Direct account connection, upload, scheduling, cloud collaboration and
  generative video remain separate scopes requiring explicit owner approval.

### FEAT-019 — Add independent Script, Recording and Voice Timing domains

- Keep Script separate from Subtitle and Transcript so narration edits never
  overwrite the recognized speech record or the displayed caption track.
- Recording must own capture sessions, permissions, interruption recovery and
  alternate takes, countdown, live waveform, replace, trim and preview.
  Voice Timing/VoiceFit must align an approved recorded or generated Voice Clip
  to a target range without silently changing canonical transcript, subtitle or
  timeline timing. Prefer silence, phrase-pause and sentence-break adjustment
  before a bounded speech-rate change; never use whole-clip speed stretch as
  the default fit policy.
- Route recording and synthesis through explicit provider/runtime boundaries,
  immutable handoff artifacts and focused reopen, cancellation, memory and
  frame-accuracy proof before exposing the workflow publicly.

### FEAT-020 — Add advanced Word Motion paths and per-word animation

- Extend the v1 word packet with exact start/end frames, style, effect, energy
  and animation metadata. Support bounded per-word position, rotation, scale,
  entry and exit motion paths while preserving one canonical frame-to-X map.
- Touch, trackpad and Pencil manipulation must publish transient presentation
  state on every input frame and commit document, undo and save state once on
  release. Reopen, preview and export must resolve the same generation.
- Gate free-path editing and richer effects on timeline performance, memory,
  accessibility and Reduce Motion behavior; 3D remains a separately approved
  extension rather than part of the first advanced phase.

### FEAT-021 — Add Pencil handwriting and reusable keyword assets

- Provide guided Apple Pencil capture for word or partial-word vector assets,
  preserve editable stroke order, and allow reviewed keyword assets to be
  recommended or explicitly substituted without changing canonical text.
- Support reusable asset metadata, alignment guides, style/effect assignment,
  deterministic project packaging and collision-safe import. Stroke animation
  must reproduce the stored order and timing in preview, reopen and export.
- Keep automatic replacement opt-in and reversible, with keyboard, VoiceOver,
  memory-pressure and unsupported-device fallbacks defined before release.

### FEAT-022 — Add a structured Custom AI Avatar Pack workflow

- The implemented foundation owns strict 1,800-by-1,800, 5-by-5 Talking and
  Expression sheets, 360-pixel circular-safe tiles, Talking-only registration,
  optional Expression data, immutable content-fingerprint versions, the
  `고정 / 말하기` modes and deterministic 1-through-25 preview/talking order.
  `Avatars/Talking` with optional same-named `Avatars/Expression` import,
  approved built-ins, project embedding, cue-level manual performance, slow
  FCPXML reopen and video export now share this identity.
- Arbitrary-square import and normalization are in source (`AVTPCK1104`,
  simulator proof only): `SpeakerAvatarSheetNormalizer` applies orientation,
  bounds the read (64 MB, 8,192 px, ImageIO downsample), splits the square into
  logical 5-by-5 cells, renders non-destructive scale / X / Y with reset and
  per-tile replacement, and reports per-tile edge / safe-circle / empty
  diagnostics plus an opaque-background check before the strict validator. The
  Avatar Packs popup (Project menu, phone More menu) owns the draft and the
  library list. Open: Photos album as a source for the new popup (the Style
  panel importer keeps its album route), a per-tile adjustment, device proof.
- Keep Avatar Generation separate from Avatar Processing and Pack Management.
  Add versioned reference sheets, style-specific provider-neutral prompts,
  copy/save guidance and disclosure without requiring one external provider or
  uploading the original identity photo from FINALiER.
- The `.taptionavatar` library contract is in source (`AVTPCK1104`):
  `SpeakerAvatarPackLibrary` renames (display name only; character and version
  immutable), duplicates (new `avatar-pack-` character, same fingerprint
  version), deletes (pack plus its synced Talking/Expression PNGs; a project
  keeps its embedded copy and `restore` reinstalls it), exports and strictly
  imports the fixed-role container (`SpeakerAvatarPackFile`: bounded lengths,
  SHA-256 per sheet, schema 1 manifest, re-validated sheets, version must equal
  the content fingerprint, no entry names). Legacy image-sheet packs are covered
  by `SpeakerAvatarPackLibraryTests`. Cross-device sharing beyond the file
  itself stays open.
- The `AvatarCharacters` working-set commit is one journaled directory
  transaction (`AVTPCK1104`): journal after the generation commit, park the
  previous directory, install the stage, remove the parked copy, remove the
  journal; `recoverInterruptedCommits` runs before every stage and restore.
  `SpeakerAvatarProjectAssetTransactionTests` interrupts after each step, in
  isolation and through `FinalierProjectStore.publish`, and proves the opened
  project still restores its pack. No `.finalier` format change was needed; the
  package generation remains the only truth and the working copy converges to it.
- Add subtitle intent/emphasis and VAD/audio-energy role selection only after
  the import/library transaction is proven. Keep semantic-role output,
  silence-neutral behavior and per-subtitle override without changing
  canonical subtitle or audio truth.
- Before public release, collect representative iPad and iPhone proof for
  import, reopen, export, memory pressure, thermal behavior, accessibility and
  provider/source/reference licensing. Automated policy, persistence, export,
  performance and malformed-sheet coverage does not replace those device gates.

### FEAT-023 — Build the Word Motion Composition and reusable asset layer

- Derive stable `WordSlot` presentation objects from FEAT-005 Transcript words
  without mutating recognition evidence. Each slot owns exact start/end frames,
  confidence and energy references plus position, size, rotation, scale,
  anchor, opacity, shadow, stroke, inherited sentence style and explicit
  word-level overrides.
- Store entry, active and exit motion as frame-addressed tracks. Free motion
  paths use editable Bezier geometry; waveform energy may drive only bounded,
  previewable parameters. A timing or energy change must invalidate the exact
  dependent generation rather than silently shifting canonical words.
- Build a versioned Motion Library over the FEAT-008/020 primitives, beginning
  with a small proven set such as Bounce, Slide, Elastic, Pop, Typewriter, Wave,
  Orbit, Follow Path and Handwriting. Templates expose parameters and Reduce
  Motion alternatives instead of baking opaque animation output.
- Extend FEAT-021 assets into reusable Word, Word Group and Sentence
  compositions that can include handwriting paths, style, motion and effects.
  Define link-versus-copy semantics, project-independent identity, versioning,
  collision-safe import and an explicit update preview before changing an
  existing project's composition.
- Offer rule-based candidates first for number, price, brand, person, place,
  warning and highlight roles. A later LLM adapter may explain and rank motion,
  map, logo or card suggestions, but it must preserve provenance, never apply
  automatically and always allow accept, modify or ignore per occurrence.
- One immutable composition packet must drive editor preview, Metal/SwiftUI
  presentation, reopen and export so word geometry and timing cannot diverge
  between surfaces. Direct touch and Pencil changes publish transient state on
  every input frame and commit document, undo and save once on release.
- Deliver in phases: exact Word Slots and simple presets, then reusable group/
  sentence assets and recommendations. Particle systems, unrestricted 3D and
  scene-level documentary graphics remain separate resource-gated work under
  EXP-003. Named publishers are inspiration only; do not copy protected visual
  identity or advertise a third party's style as a FINALiER preset.

### FEAT-024 — Add language-aware Subtitle Reflow

- Derive a new Subtitle segmentation proposal from an immutable Transcript or
  existing Subtitle snapshot without changing its source. Support maximum
  characters per line, two-line limit, CPS, minimum/maximum display duration,
  minimum gap, punctuation, semantic phrase, cut boundary and speaker-change
  priorities.
- Use explicit language policies rather than one universal heuristic; begin
  with separately tested Korean and English rules and record the policy version
  that produced each proposal.
- Preview affected text, lines and exact frame ranges before applying. Preserve
  user locks, speaker identity and canonical media boundaries, create one undo
  transaction, and route unresolved overlap, timing, CPS and line-break findings
  back to FEAT-006 Review.

### FEAT-025 — Complete a capability-driven TTS and Voice Profile workflow

- Build the user workflow only on FEAT-011's replaceable
  `VoiceSynthesisEngine`; provider selection remains owned by EXP-002. Expose
  voice, local/server mode, language, speed, pitch, emotion and streaming only
  when the effective engine capability proves support. Distinguish generation
  progress from actual playable PCM streaming.
- Add a guided Voice Profile enrollment flow with rights/consent disclosure,
  environment and microphone checks, prompted recording, SNR, clipping,
  silence, reverberation, speaker-count and duration validation, a generated
  test sentence and explicit user acceptance before saving the profile.
- Persist stable profile identity, type, language, engine/model version/hash,
  protected reference and derived-data locations, consent version/time,
  local/server processing mode, disclosure and license snapshot. Encrypt
  sensitive data, never include voice content in diagnostics, and make one
  irreversible delete remove reference, normalized audio, prompts, embeddings,
  temporary files, synthesis caches and confirmed server copies.
- Implement Script-to-Speech as normalized, pronunciation-aware, bounded
  sentence chunks routed through the existing Voice Clip/recording artifact
  installation path. Keep visible Script and Subtitle text unchanged; store
  separate Global, Project and Voice Profile pronunciation dictionaries with a
  deterministic precedence and support Korean numbers, dates, units, mixed
  proper names, URLs and user overrides.
- Link each generated sentence and word timing to stable Script, Subtitle and
  Voice Profile identities. Use engine timing when proven or an explicit
  forced-alignment result otherwise. Support selected-sentence preview,
  segment-only regeneration, changed-segment invalidation and a TTS-first mode
  that derives a proposed Subtitle/Word timeline from the generated audio
  without replacing existing tracks automatically.
- Key synthesis caches by normalized text, pronunciation, profile, engine,
  model version, language and supported controls. Preserve unaffected timeline
  placement when one segment regenerates, and route duration mismatch through
  FEAT-019 VoiceFit rather than applying unbounded speed changes.
- Reuse or extend the existing model lifecycle owner for download, pause,
  resume, integrity verification, delete, update and rollback. Every artifact
  records model ID/version, SHA-256, source, size, minimum app/device, separate
  code and weight licenses, output rights, attribution and redistribution
  duties; a provider label never establishes production approval.
- Acceptance requires preset and consented clone paths to prove preview/final
  parity, exact segment installation and reopen, cancellation, interruption,
  offline/fallback truth, first-audio latency, real-time factor, peak RSS,
  thermal and low-power behavior, memory return, long-form continuity, partial
  regeneration, deletion and current App Store archive/license gates on every
  supported device tier.

### FEAT-026 — Add multilingual Dubbing Tracks and Voice Library orchestration

- Derive each Dubbing Track from a named Script, Subtitle or FEAT-015
  Translation Track while preserving stable source segment IDs, language,
  speaker, Voice Profile, engine/model provenance and stale-source state. Never
  overwrite the original audio, source text or another language track.
- Provide a capability-driven Voice Library for installed preset voices and
  consented user profiles. Voice names and categories come from verified model
  manifests rather than fictional hard-coded voices; support preview, rename,
  duplicate semantics, irreversible delete and storage size. Treat profile
  export/import as protected identity data requiring encryption, rights
  confirmation and explicit disclosure before implementation.
- From a selected subtitle or script segment, offer Generate Voice, preview and
  explicit Replace, Append or Cancel choices. Store alternatives as versioned
  Voice Clips, preserve unaffected placement during regeneration, and apply
  FEAT-019 VoiceFit only after showing the proposed silence, pause, rate or
  downstream-boundary effect; never shift later subtitles automatically.
- Allow a user to map one approved Voice Profile to each diarized speaker and
  reuse that mapping across selected language tracks. Speaker identity may
  suggest a mapping but cannot enroll, clone or assign a voice without consent.
- Expose manual emotion and intensity only when supported by the effective
  engine. Later text-based emotion analysis remains a candidate suggestion with
  preview and per-segment override; it must not claim support from a model label
  or silently change approved delivery.
- Keep the default product route local-first and show Offline only after the
  selected engine actually runs without network access. Any remote synthesis
  requires explicit opt-in, transfer disclosure, cancellation and confirmed
  server deletion; it is not an invisible fallback from a failed local run.
- Generate the final mix through FEAT-011's bounded Original, Narration, AI
  Voice and Music/SFX lanes with non-destructive mute, solo, ducking and export
  parity. Multi-language reopen/export proof must cover source linkage, word
  timing, stale translation, model removal and missing Voice Profile recovery.
- Automatic facial lip-sync and a marketplace for sharing or selling cloned
  voices remain separate, explicitly approved scopes. Neither proceeds without
  identity verification, consent withdrawal, ownership, output rights,
  moderation, revocation, biometric-data handling and App Store policy review.

### FEAT-027 — Preserve deleted clips and share one hidden-clip view

- Review 2026-10-30 fixed: the `.finalier` save, its sidecar metadata and the
  crash-recovery backup wrote the drawn (projected) subtitles beside stored
  clips, so a hidden clip's rows were lost on disk; they now take
  `correctedStoredSubtitlesForCurrentFPS()`, and only user exports project. The
  drawn transition snapshot is rebuilt with the stored one in the transitions
  and details setters. Anchored strip→stored translation no longer jumps when
  the stored edge is inside a hidden stretch (the old +5 expectation wrote the
  edge inside the hidden clip; it is 125 now).
- The drawn rows, their hit-test index and the drawn extent are memoized on the
  clips revision and the subtitle cache (`DrawnTimelineRowsCache`,
  `theDrawnRowsAreProjectedOnceUntilASubtitleOrClipChanges`). Still open: measure
  a body pass with ~1,000 captions and one hidden clip on the iPad. The SRT save
  and export are drawn (owner decision 2026-11-01); only the crash-recovery backup
  keeps stored rows.
- The format half is shipped: `timeline.json` is `finalier.timeline.v2`, a clip
  carries an optional `is_deleted`, and the v1 reader treats the missing key as
  "not deleted"
  (`docs/project_reference/boundaries/project-storage.md`, `FEAT-027` proof
  `FinalierDeletedClipModelTests`). The display half is shipped in the kit as
  `FinalierTimelineMapping`/`FinalierTimelineGeometry`.
- Shipped in this app beyond the format: the flag round-trips through
  publish→open with its full-timeline frames —
  `aPublishedProjectKeepsADeletedClip` asserts `isDeleted == [false, true]` and
  frames `[0, 60]`/`[60, 120]`. The Save/Open item below is therefore done, and
  the `isDeleted` comment no longer claims a gap-closing that does not exist.
- Step 1 of the engine half landed 2026-10-26: `NLETimelineClip` now carries
  `isDeleted` (engine contract `01.29.00`). It is defaulted `false`, preserved by
  `remapped`, and **read by nothing** — `delete` still removes the clip and
  closes the gap. So this is a field, not the model change: a value carrying
  `true` would still behave like footage.
- Step 2, the readers, landed 2026-10-26 (contract `01.30.00`):
  `NLETimelineIndex` treats a tombstone as indexed but invisible —
  `clip(id:)` still finds it so a restore can, `videoClip(at:)` answers `nil`
  anywhere inside its hole *including the hole's first frame* (the legacy
  boundary rule would otherwise report the previous clip there, which is how a
  tombstone starts looking like footage), and `totalFrames` still measures the
  full extent so deleting the last clip does not shorten the timeline.
  `videoClipCount` keeps its old meaning and `visibleVideoClipCount` is new.
  `NLEClipEditProjectionCache.ClipRecord` now carries the flag with
  `decodeIfPresent ?? false`, so an archive written before the key decodes as
  footage rather than as a project of tombstones.
  No timeline without tombstones changes behaviour: all 277 pre-existing engine
  tests pass unmodified.
- Step 3, the writer, landed 2026-10-26 (contract `01.31.00`): the engine can
  now produce the flag. `NLESingleVideoTrackCommand.markDeleted` hides a clip
  where it stands — frames, order and source range untouched, so the hole is
  exactly the clip's own span and the timeline keeps its length — and `restore`
  reverses it. Both report `NLEClipVisibilityResult` through
  `NLESingleVideoTrackOutcome.visibilityChanged`, and repeating either in the
  same direction fails with `.operationUnavailable` rather than succeeding as a
  no-op. The commands that cannot preserve a hole refuse while one exists:
  `move`/`moveToIndex` repack from a positionally indexed gap list and would
  consume a hole by index, and `trim`/`addCut` would resize or split a hidden
  clip. `delete` stays coherent with holes because it shifts later clips,
  tombstones included, so a hole travels with its clip. A timeline of nothing
  but tombstones is valid output, not an empty track. `delete` is unchanged, so
  nothing in the app behaves differently yet: no caller issues `markDeleted`,
  and the app adapter has no `visibilityChanged` outcome to map to (that gap is
  closed by step 4a below).
- Step 4a, the app plumbing, landed 2026-10-26: `AISSProjectMappedClip` already
  carried `isDeleted` and the project format already round-tripped it, but
  `packageClip` and `rebuild` in `NLESingleVideoTrackEngineAdapter` both dropped
  it. Nothing produced a tombstone, so nothing broke — the moment the editor
  issues `markDeleted`, dropping the flag on the way out of the engine would
  resurrect every delete on the next unrelated edit. Both now carry it, the app
  editor vocabulary gained `.markDeleted`/`.restore` and a `visibilityChanged`
  outcome (`NLEMulticlipTimelinePlanner.ClipVisibilityResult`), and the adapter's
  temporary `nil` → `.operationUnavailable` fallback is gone. A ripple trim moves
  a hole with its clip and keeps its width — that is now asserted rather than
  assumed.
- Step 4b-i, the drawn timeline, landed 2026-10-26: `NLETimelineDisplay`
  converts a project's clips into "how many frames are drawn" and "where does a
  full-timeline frame land". The seconds arithmetic is not reimplemented — it
  delegates to the kit's `FinalierTimelineMapping`, because "both apps use the
  same algorithm" is only true if there is one implementation. Two decisions are
  pinned by tests: only deleted spans collapse (a gap between two visible clips
  keeps its width, or every project that already has a gap would change shape),
  and an all-deleted project draws nothing — `FinalierTimelineMapping` spells
  "nothing is removed" as `kept: []`, so handing it an empty list would have
  returned an identity mapping and drawn the whole timeline.
- Step 4b-ii, adopting it in the editor, is the next slice. The first design —
  threading the mapping through every coordinate conversion — was measured and
  rejected; see the decision below. The measurements that killed it are still
  worth keeping: `TimelineViewportLayout.make` (`TimelineViewportCanvas.swift`)
  is the single construction point for the frame↔x transform and feeds the
  canvas, the clip strip and the playhead overlay; `NLEClipStripTimelineLayout.
  contentX`/`clipGeometry` (`VideoTimelinePanels.swift`) is the strip's only
  conversion pair, reached through `NLEClipStripView.contentX(forFrame:)`; and
  `TimelineViewportCanvas.swift` constructs `TimelineFrameXTransform` at 5 other
  sites. Playback and export would have needed the same treatment separately.
- Step 4b-ii adopts it in the editor by **projecting the clips once**, not by
  threading the mapping through every coordinate conversion (owner decision
  2026-10-26). `NLETimelineDisplay.projectedClips` drops the hidden clips and
  shifts every later clip left by the width of the holes before it, and
  `displayTime` does the same for a point in time. The result is a hole-free
  timeline, which is the invariant the editor, the playback composition and the
  export path already assume — so they keep working on drawn frames without being
  changed at all. Threading the mapping instead was rejected after measuring: it
  would need `TimelineViewportLayout` (which is frame-space agnostic and takes
  `totalFrames` from each caller), the zoom content width (which comes from the
  scale, so compressing frames silently zooms the whole timeline in), the
  composition builder (which inserts at explicit timeline positions, so dropping
  a tombstone there leaves a hole playback freezes on) and the player's
  time-to-frame conversion, each of which can drift independently.
  The cost of the projection is double bookkeeping: the view model has to hold
  the stored clips and the drawn clips, and subtitles and speech ranges need the
  same projection. A projected clip must never be handed back to the edit engine,
  which would see a timeline with no holes and close the user's deletes for good.
- Step 4b-ii(b), projecting the time-based data, landed 2026-10-26:
  `projectedSubtitles` and `projectedSpeechRanges` apply the same mapping.
  A subtitle inside a delete collapses to no length and is dropped; one that
  crosses the edge is shortened rather than moved, because both endpoints go
  through the same mapping; indices are renumbered from one so a reader does not
  see holes in the numbering. Speech ranges that a delete pulls together become
  adjacent and are merged, because two touching ranges would draw a seam through
  audio that has none. All three results are display values.
- Step 4b-ii(c), rebuilding the stored timeline from the drawn one, landed
  2026-10-26: `storedClips(fromDrawn:tombstones:)` is the inverse of
  `projectedClips`, which is what lets the editor hold the hole-free working set
  without losing the delete. The drawn clips supply identity and length, the
  mapping supplies where each one starts, the tombstones are re-inserted
  untouched, and the result is sorted back into stored order and renumbered.
  Only the start is mapped: the end is the start plus the drawn length, because
  `FinalierTimelineMapping.timeline` deliberately puts a position that sits
  exactly on a join on the footage *after* it — right for scrubbing forward and
  for a clip's start, wrong for its end. Mapping the end stretched a clip that
  finishes where a delete begins all the way across the hole, and
  `aClipEndingWhereADeleteBeginsDoesNotStretchAcrossTheHole` now pins it. The
  length substitution is sound because holes are whole clips, so no kept clip
  can contain one and a clip's drawn length equals its stored length.
- Step 4b-ii(d), the view model's two timelines, landed 2026-10-26: the view
  model exposes `nleTimelineDisplay`, `nleTimelineDrawnClips` and
  `nleTimelineDrawnTotalFrames`, memoized together and keyed on
  (`nleTimelineClipsRevision`, normalized fps), so a view body that asks for both
  neither rebuilds the mapping nor re-sorts the clips. Nothing consumes them yet.
  The next slice is pointing the drawing surfaces and the playback composition at
  the drawn clips, and its size is measured rather than guessed: `nleTimelineClips`
  is read at 2012 sites and written at 32, so "every consumer asks the display" is
  not a slice. The seams that matter are narrow — `ContentView` already computes a
  single `presentedNLEClips` local and hands it to the one `EditorCanvasView`
  construction, the clip strip is built in one place, the viewport canvas in two,
  and the edit engine is reached from 6 `NLESingleVideoTrackEditor.apply` call
  sites. The engine, the document and undo keep reading the stored clips; only
  drawing, the strip, the canvas and the composition switch.
- Step 4b-iii, switching the editor to the drawn timeline, landed in part on
  2026-10-26 (part a: the clip, envelope and composition path). Three
  measurements each shrank the "narrow edit" further, and the third is decisive:
  - `nleTimelineClips` is read at 2012 sites and written at 32, so handing drawn
    coordinates to every consumer is not a slice. The seams that matter are
    narrow — one `EditorCanvasView` construction, one clip strip, two viewport
    canvases, 6 `NLESingleVideoTrackEditor.apply` sites — but they are not the
    whole problem.
  - The drawn *length* cannot be served from one place either. The canvas extent
    reaches the editor as `timelineSnapshot.timelineTotalFrames`, which
    `buildTimelineCache` derives from `canvasVideoState.totalFrames` — the video
    envelope, not the clips. `editableTimelineTotalFrames` is then a `max` of
    three domains (`timelineTotalFrames`, `videoState.totalFrames`,
    `nleTimelineTotalFrames`), so shortening one of them does not shorten the
    timeline; the envelope has to move first.
  - `nleTimelineTotalFrames` is read by drawing (`+NLECompositionRebuild`,
    `+NLEWaveform`) **and** by persistence (`+FCPXMLSave`). One property cannot
    answer "how long is the drawn timeline" for one caller and "how long is the
    stored timeline" for the other, so the two totals have to be split explicitly
    before either is switched — otherwise an export silently truncates a hidden
    clip.
  So the switch is all-or-nothing across clips, length, composition and the video
  envelope, and it needs a device pass. It must still land *before* the delete
  switch: issuing `markDeleted` while the stored clips are drawn would leave the
  deleted clip on screen.
  What part (a) changed, each edit the identity while nothing is deleted:
  `refreshNLETimelinePresentation` builds the video envelope from the drawn clips
  and the drawn length — it is the one place an NLE edit sets `videoState`, so it
  is where a hidden clip stops counting; `scheduleNLEMultisourcePlayerRebuild`
  builds the playback composition from the drawn clips, because a composition
  built from the stored ones would keep the hole and playback would freeze on it;
  and `ContentView` hands the drawn clips to the one `EditorCanvasView`
  construction. The canvas extent needs no edit of its own: `TimelineCache` is
  built from `canvasVideoState.totalFrames`, so it follows the envelope once the
  envelope moves.
  Still on the stored timeline after part (a): the waveform (`+NLEWaveform`,
  closed by part (b) below), the subtitle domain (the open decision below), and
  `+FCPXMLSave`, which must keep reading the stored extent — which is why there
  are now two totals rather than one property asked to mean two things.
  Evidence for "identity": the full `TaptionTests` run (8133 tests) failed 17,
  none of them NLE. Eight of those fail on `HEAD` as well — same suites, same 221
  tests, same 7 Swift Testing failures plus the XCTest orientation one — and the
  other ten pass under that lighter load on *both* trees, so they are
  load-sensitive rather than caused by the switch.
- Step 4b-iii(b), the waveform, landed 2026-10-26. The waveform is not drawn
  from the clips at all — it lives in the composition's timeline domain, and the
  clip strip that sits above it was already switched by part (a). What was wrong
  was the *peaks*: they are either decoded from the composition asset (drawn,
  because part (a) made the composition drawn) or assembled from resident source
  peaks by laying each clip out at its timeline position (`NLEWaveformDerivedAssembly.assemble`),
  and the assembly read the stored clips. With a tombstone that puts the hidden
  clip's audio back at frames the drawn timeline no longer has, and the waveform
  comes back longer than the timeline it is drawn on —
  `aHiddenClipContributesNoAudioToTheDrawnWaveform` pins it: the drawn assembly is
  exactly the first clip's half of the stored one, so the missing tail is the
  hidden audio rather than a rounding difference.
  Five call sites had to agree, so the rule was given a name instead of being
  repeated: `nleWaveformTimelineClips` is the drawn clips, with the reason in one
  doc comment. It is read by the derived assembly, the coverage recovery that
  feeds it, the save-time rebuild when the surface is empty, the fingerprint that
  names the peaks, and the whole-source promotion check.
  The fingerprint half is a real bug rather than a tidy-up: part (a) started
  building the composition cache key from the drawn clips, so the two places that
  still built it from the stored clips were computing a *different* key from the
  one project-open asks for. A project with a delete would have saved its peak
  asset under a key nothing looks up, and paid a full decode on every reopen.
  Two places deliberately keep the stored clips: source-domain hydration from the
  project bundle, because a tombstone's source peaks are needed the moment it is
  restored, and the promotion diagnostics, which describe the project rather than
  the drawing. The two `timeline_total_frames` log fields now report the drawn
  extent, because that is the length of the waveform being loaded.
- Step 4c, the delete switch, landed 2026-10-26. `hideFocusedNLEClip` issues
  `markDeleted` instead of `delete`, so the app finally writes a tombstone. The
  strip and the composition were already drawing the drawn clips, so what changes
  on screen is the length and nothing else.
  Three things the switch forced, each found by a test rather than by reading:
  - **The target had to move to drawn coordinates.**
    `focusedNLEClipDeletionTargetResolution` resolved the playhead against the
    stored clips while the playhead is a drawn frame, so after a hide it could
    name the hidden clip itself. Both halves of the answer — the selection and the
    playhead — are drawn values.
  - **No timeline-range cleanup.** Nothing moves, so there is nothing to ripple.
    Shifting subtitles or speech ranges here would write the shift into the
    document and make the restore lossy, which is the opposite of the point. The
    cleanup helpers stay for the gap-snap path, which really does remove timeline;
    `+NLETimelineRangeCleanup` records which of them are now uncalled.
  - **`nlePlaybackMinimumTimelineFrames` was padding the composition to the stored
    length.** It returned `max(nleTimelineTotalFrames, filler, stored subtitle
    tail)`, so after a hide the composition was built 30 frames longer than the
    drawn timeline — three video tracks instead of one, `duration_sec` 2.0 instead
    of 1.0 — and playback would have run into black where the delete is. It now
    returns the drawn total and the drawn subtitle tail. This was invisible while
    nothing produced a tombstone, and it is exactly the class of bug the switch was
    expected to surface.
  The last visible clip cannot be hidden: `refreshNLETimelinePresentation` refuses
  a zero length, so an all-hidden project would leave the video envelope stale.
  The engine can express that state; the editor cannot, so the app does not ask.
  Restore has no tap target of its own, because the strip draws the projected
  clips and a hidden clip is therefore not on screen. `NLETimelineDisplay.hiddenMarkers`
  gives the hide a place to live — one marker per collapse point, in drawn frames,
  carrying the clips hidden there — and the strip draws it as a chip on the join.
  One tap restores the earliest clip hidden at that point, so a run of hidden clips
  comes back one at a time and each tap is one undo entry. Undo covers the same
  ground through `NLETimelineEditSnapshot`, which already carried `isDeleted`.
  The chip has to reach the strip through both editor routes, and each route
  builds its own `WaveformPanelView`: the portrait one was wired first and the
  landscape one kept the `[]` default, which put the chip in portrait and nowhere
  else. A defaulted parameter is invisible to the compiler, so
  `bothEditorRoutesHandHiddenClipMarkersToTheStrip` reads both construction sites.
  The confirmation dialog is gone: a hide is reversible, so asking first was
  friction. `VideoPlayerClipDeletionConfirmation` became `VideoPlayerClipHideTarget`,
  which carries only the clip id and name the button's accessibility label needs.
- What 4c exposes and does not fix: the subtitle domain. Half of it closed
  2026-10-27. **The export half is shipped**: `correctedSubtitlesForCurrentFPS()`
  now projects its list onto the drawn timeline, so a burned export writes the
  times the composition actually has. That one accessor is what roughly twenty
  export, save and report paths ask, which is why the projection went there
  instead of at the call sites — a path that forgot it would have written stored
  times into a shorter composition, and nothing would have failed. The
  write-back path (`applyFrameQuantizationOverlapCorrectionIfNeeded`) is the one
  caller that must not project, because it assigns over `subtitles`, so it reads
  the new `correctedStoredSubtitlesForCurrentFPS()` and
  `DrawnSubtitleDomainSourceContractTests` fails if a future path assigns the
  projected list back over the stored one. Negative control: dropping the
  projection from the accessor fails that guard and nothing else.
  **The speech marks are drawn now (2026-10-27).** `waveformSpeechRangesOnDrawnTimeline`
  projects them and the strip paints that, because the waveform is the
  composition's and the composition is drawn: a mark kept at stored time sat
  under footage the delete had removed. It is a read-only surface — the only
  interactive consumer of the list is the strip's magnet snapping, and that wants
  the drawn ranges because the frame it snaps is already drawn. Ranges a delete
  pulls together are merged by the projection, which is what keeps a continuous
  sound from being drawn with a seam in it. The two `withKnownIssue` blocks that
  pinned this are now assertions.
  **The subtitle rows are drawn now too (2026-10-28).** The strip reads
  `timelineSubtitlesOnDrawnTimeline` and hit-tests with
  `timelineSubtitleFrameIndexOnDrawnTimeline`, so a row hidden with its clip is
  gone and the rows after it move left with the footage. The return trip is the
  part that made this a separate commit: the strip speaks drawn frames and every
  write is a stored frame, so four entry points translate —
  `finishSubtitleBoundaryDrag`, `finishSubtitleSegmentMove`,
  `finishSubtitleSelectionMove` and `applySubtitleSegmentUXCommitPlan`. The
  translation is *anchored* (`storedStripFrame(_:anchoredAt:storedAnchor:)`)
  rather than a bare point inverse, and that is not a stylistic choice: at a join
  the mapping has to pick a side, and for an end edge it picks the far side of the
  hole, so a point inverse would stretch a row across a delete on a press that
  moved nothing. Taking the same choice twice cancels it —
  `anEdgeOnAJoinIsNotStretchedAcrossTheHole` pins that, with the bare inverse's
  answer (120) asserted next to the anchored one (60) as the negative control.
  The commit plan needed one more thing: the `SubtitleSegmentUXSourceRevision` it
  carries was hashed over the strip's own list, so the guard now compares against
  the drawn list instead of the stored one. That keeps the guard's meaning — it
  catches the source moving under the drag — instead of rejecting every commit.
  Silence blocks were the surprise. They are synthetic rows that the document
  never holds, and the actions they trigger (`addSubtitleFromSilenceSegment`,
  `deleteSilenceSegment`, `splitSilenceSegment`) validate identity against
  `timelineSubtitles`, so a projected row would either fail closed or, for a
  persisted gap, merge the wrong end. `storedStripRow(_:)` resolves the row
  first: by id for a real row or a persisted gap, and by its neighbours for a
  synthetic one, because the real rows either side keep their ids through the
  projection. `splitSilenceSegment` also translates the playhead and the requested
  split frame, which are drawn too.
  Still open: nothing on the row path. `waveformSpeechRanges` stays stored
  regardless: the cut engine, VAD, the speaker-avatar pass and every clip remap
  read it in engine time.
  **Closed 2026-10-28.** The strip's length is now `max(drawn video, drawn
  subtitle extent)` and the time-edit popup keeps the stored total, as two separate
  numbers instead of one shared one. `buildTimelineCache` takes
  `drawnSubtitleExtentFrames`, which *replaces* the stored extent rather than
  flooring it — a row a delete took away must not lengthen the strip — and is
  `nil` while nothing is deleted, so every project that never used a delete keeps
  exactly the arithmetic it had. The drawn extent is folded into the cache
  signature instead of added as a fourth field, because it moves only when the
  clips move and a stale key would leave the strip at the old length after a
  delete or a restore.
  The popup is the one surface here that speaks stored frames: it opens from the
  subtitle editor panel, which lists stored times, and commits stored frames. It
  gets `storedTimelineTotalFrames` through a new `subtitleTimeEditTotalFrames`
  parameter on `EditorCanvasView`, defaulted so preview and test construction
  sites stay source compatible. Bounding it with the drawn total would have
  rejected a row that sits after a delete — the same stored/drawn split as the
  gestures, one layer up.
  **Closed 2026-10-28 as well.** `handleTabShortcutPressed` and
  `handleTrackpadNearestSubtitleBoundaryPressed` now search with
  `storedPlayheadFrame`, derived once from the drawn `videoState.currentFrame`.
  The decision the row path did not need: the nearest-boundary search is **stored**,
  because the lookup context is built from `timelineSubtitles` and every write is a
  stored frame — converting the playhead is the only reading that leaves one
  domain on each side. The inverse is the plain point conversion, not the anchored
  one the drag path uses, because there is no edge to hold in place: a playhead
  exactly on a join resolves to one side and both sides are the same pixel. The
  log keeps both numbers (`playhead_frame`, `stored_playhead_frame`) so a future
  disagreement is visible instead of inferred. `theBoundaryAlignmentGesturesSearchWithTheStoredPlayhead`
  guards the *use* at each call site, since the drawn `playheadFrame` legitimately
  stays for logging.
- Owner decision, taken 2026-10-27: a hidden clip takes its subtitles with it.
  A row inside the hole is dropped rather than slid onto the surviving footage.
  `NLETimelineDisplay.projectedSubtitles` already implements that reading and
  `NLETimelineDisplayTests` pins every case of it.
- What is still missing before the feature is complete: the visual half of the
  device pass, and the strip-length wart above. Every *measured* device assertion
  now passes, so what is left there is a picture nobody has looked at, not a
  number nobody has checked. `markDeleted` is
  the only writer now, so every projection is no longer the identity — but
  `aTimelineWithNoDeletesHasExactlyTheStoredLength` still pins that the identity is
  exact at 23.976, 24, 25, 29.97, 30, 59.94 and 60fps, because the editor derives
  the timeline length from `displayFrameCount` and a frame-rate round trip that
  landed one frame off would reshape every non-integer-fps project.
- The device pass is half done, and the missing half is the picture.
  `nle_clip_editing_assertions` on the iPad Pro passed sub-case 3 and its new 3b on
  2026-10-26, and passed them again on 2026-10-28 against the speech-mark and
  subtitle-row commits: the hide left one drawn clip, `nleTimelineHiddenMarkers`
  was non-empty, and restore brought the count back to two and cleared the marker —
  all through the real composition and AVPlayer. Both snapshot labels are still
  `skipped_console_surface` (`editor_not_front_surface`), so the picture remains
  unseen.
  The run's two failures are sub-case 4's, and the attribution recorded here
  earlier was wrong. `nle_dissolve_subtitle_round_trip` logs every subtitle term
  true — `add_subtitles_changed`, `add_subtitle_ids_preserved`,
  `add_playhead_centered`, `add_active_subtitle_synced`,
  `resize_preview_subtitles_unchanged`, `resize_subtitle_ids_preserved`,
  `resize_subtitles_reprojected`, `delete_subtitles_restored` — and the two terms
  it proves false are the duration comparisons: the player item stays at 5400 while
  the projected timeline is 5385 after a 15-frame dissolve and 5376 after a 24-frame
  one. `nle_multiple_dissolve_projection` is the same number twice: expected 5370,
  projected 5370, player 5400.
  So this is not the subtitle domain. `nlePlaybackMinimumTimelineFrames` was
  `max(drawn clip total, filler, drawn subtitle tail)`, and none of the three knew
  about a dissolve: the fixture builds subtitles out to the canonical 5400, so the
  tail was 5400 and the composition was built to 5400 whatever the projection
  said. It is the same defect 4c fixed for deletes — the composition outliving the
  timeline — with the transition overlap as the cause instead of the tombstone.
  **Fixed 2026-10-28.** The length is now
  `max(drawn clip total − accepted overlap frames, filler) + subtitle excess`,
  where the excess is `max(0, stored subtitle tail − max(stored clip total, filler))`.
  Three things about that shape are deliberate. The overlaps come off the *drawn*
  clip total rather than off `projection.totalFrames`, because the planner lays
  clips end to end and a project with an explicit gap is not end to end — the
  drawn total already respects the gaps, so subtracting exactly the frames each
  accepted overlap removes is the same arithmetic in both shapes. The subtitles
  contribute only the part that hangs *past* the end of the picture, measured in
  stored frames on both sides: a row that ends with the last frame is inside the
  film and must add nothing, which is precisely the term that used to put the
  composition back to 5400. And the subtraction happens before the filler is
  maxed in, because filler is outside the clips and an overlap cannot shorten it —
  the same order the clip observer uses when it caches `nleTimelineTotalFrames`.
  A transition whose pair is not adjacent on the drawn timeline is rejected by the
  planner and contributes nothing, which is the right reading: a dissolve into a
  clip that is not on screen cannot be played.
  Re-run on the iPad (2026-10-28, `nle_clip_editing_assertions`): **0 failures**,
  the first clean run of this plan. `nle_dissolve_subtitle_round_trip` now reports
  `add_player_duration_frames = 5385` and `resize_player_duration_frames = 5376`
  against a projected 5385/5376 (was 5400/5400), and
  `nle_multiple_dissolve_projection` reports `player = 5370`, `projected = 5370`
  (was 5400). Sub-cases 3 and 3b still pass. Five new unit tests pin the
  arithmetic (`ContentViewModelTests+PlaybackCompositionLength.swift`) plus one
  mixed delete-and-dissolve case in the drawn-strip file; 778 tests across
  `ContentViewModelTests` and `NLEWaveformDerivedAssemblyTests` pass.
  The log also cannot say whether `videoState.totalFrames` or an unexpected
  `overlaps.count` was hiding a second false conjunct, because both are folded into
  the projection-validity terms and never logged. The clean re-run answered that
  without the extra logging: both duration comparisons are now true, so there was
  no second cause.
  The chip has now been seen on a screen, and it works from two of the three
  places it can appear. `HiddenClipMarkerRestoreUITests` (`TaptionUITests`)
  drives the shipping app on the iPad through three hides — a middle clip, the
  head and the tail — and in each case requires the chip to exist, to report how
  many clips it hides, to sit where the collapse point is, to be reachable by a
  finger at that pixel, and to bring the footage back. On 2026-10-28 the join and
  the tail pass; the head fails, and that failure is a finding rather than a
  flake (below). This is the lane DEX-177 asked for: the beta tests host still
  answers `betaDeviceTestEditorIsFrontSurface() == false`, so a device XCUITest
  is the only route to a screenshot of the editor.
  Seeing it found a defect no unit test could see. On a hard-cut timeline the
  editor resolved its transition projection from the *stored* clips
  (`ContentView`), and `NLEClipTransitionStripProjection.blocks` rewrites every
  strip block's frames from `projection.clips`. Hiding a middle clip therefore
  drew the surviving later clip at its stored start — a hole exactly the width of
  the hidden clip — while the strip's total was the drawn one, so that clip was
  also drawn short: `strip_value = 2|177|0-59,118-236`, with the drawn clips
  correctly `0-59,59-177` on the model side. The chip sat on a join the strip no
  longer had, 455.0pt off the nearest clip. Fixed by giving the coordinator a
  drawn projection beside the stored one: drawing uses the drawn one, and the
  transition write-back keeps the stored one, so a hide still cannot drop a
  transition whose clips exist. `NLEClipStripDrawnTimelineTests` pins the
  display→block→geometry chain and the wiring, and the join case now passes on
  the device.
  **The chip is innocent, and the head case is not about hit-test priority at
  all.** It is about where the tap is sent. The overlay already logs every touch
  it captures (`nle_scrub_touch_captured_diag`), and for the tap this test makes
  it wrote:
  `touch_x=304 touch_y=70.5 inside_any_exclusion=false bounds_w=1180
  exclusion_rects=590,47,393,47;983,47,786,47;579,0,72,94;913,0,72,94
  surface_role=waveform_panel`.
  So the pass-through rects the overlay is holding start at x 590, and the touch
  it captured was at x 304 — 286 pt to their left, which is why
  `inside_any_exclusion=false` is *correct* for that touch. The overlay was not
  eating a touch on the chip; the touch was never on the chip. It was at 304
  because that is where the chip's accessibility frame said it was
  (`chip_frame=(287, 422.5, 34x47.5)`), and `304` is `295 + 9`, i.e. the centre of
  a chip clamped onto a content origin of 295. The corrected reading is in the
  root-cause paragraph below; the paragraphs between here and there are the
  superseded one and are kept only because they show which measurements were
  taken before the answer was known.
  What ruled the strip's own controls out, measured rather than assumed: a clip
  *body* tap scrubs through `onEdgeAutoScrollFrameNudge` → `onScrubToFrame`, and a
  failed chip tap leaves the playhead exactly where it was, so the clip body never
  got the touch; and a tap 2pt inside the chip's left edge — inside the leading
  trim handle's 72pt column, outside the clip body's 295 edge — does not restore
  either, so the trim handle never got it either. Both probes are now permanent in
  `HiddenClipMarkerRestoreUITests`, so the next reader does not have to re-derive
  them. The accessibility tree taken at rest still shows the chip at
  `(287.0, 422.5, 34x47.5)` with the trim handle at `(284.0, 420.5, 72x52)` and
  the clip button at `(295.0, 422.5, 393.5x47.5)` over it, and `isHittable=false`
  — that is a *symptom* of the stale frame, not the cause: in the run that passed
  the same chip reported `isHittable=true`.
  The model is not the reason either. `restoreHiddenNLEClip` only flips the
  visibility flag through `NLESingleVideoTrackEditor.apply(.restore)`, which is
  index-agnostic — `NLESingleVideoTrackEngineDeletedClipTests` restores the
  middle clip and gets the exact same clip array back, and nothing in that path
  looks at whether the clip is first, middle or last.
  One earlier claim in this file was wrong and is corrected here: the ~9pt the
  head chip sits to the right of the join is not a ruler-vs-fraction mismatch.
  The chip's x and the block geometry come from the same
  `NLEClipStripTimelineLayout.contentX`, and the offset is the clamp — the chip
  keeps half an 18pt glyph on the content, because half a chip on the leading
  edge is a chip the owner cannot see. That is deliberate, and the tail chip is
  clamped the same way and works.
  **Root cause, 2026-10-28. The "two layouts" guess above was wrong, and so was
  the "scrub overlay eats it" reading.** There is one layout. The strip now
  publishes the layout it was handed, and in the failing run it reads
  `2|177|0-59,59-177|0|offset=590|content=1180` — *identical* to the overlay's.
  So the pass-through holes were never 295 pt from the rail.
  What is 306 pt away is the **accessibility frame**. In one session, measured
  three ways: the strip's layout says content origin 590; the residency probe's
  `UIView.convert(bounds, to: nil).minX` for a view at content x = 0 reports 590
  (`timeline_retained_lane_residency`, `probe_screen_min_x`, `verdict=aligned`);
  the screenshot shows the playhead, the clip's left edge and the restore chip
  together at x≈590 — and `XCUIElement.frame` reports the same rail at
  `(284, 420.5, 1191x58)` with the chip at `(287, 422.5, 34x47.5)`, over blank
  canvas. `287` is exactly `295 - 8` and `284` is `295 - 11`, where
  `590 - 59/236 * 1180 = 295` is the offset of the playhead frame the page was
  last placed for: the accessibility tree is one placement behind the pixels.
  So a finger at the chip works, and the accessibility tree — VoiceOver, Switch
  Control, XCUITest — points 306 pt into empty space. That is the shape of every
  report DEX-177 collected, including `isHittable=false` on a plainly visible
  button, and it is why no test could ever press it.
  **The owner of the rect is now identified, and it is not SwiftUI.** The strip
  carries a debug-only probe that publishes its own screen rect from
  `convert(bounds, to: nil)`, and one run reads both answers for the same
  element: `strip_screen_probe=minX=590.0 width=1180.0` against
  `strip_frame=(284.0, 420.5, 1191x58)`. The pixels, the layout and the view's
  own geometry agree on 590/1180; only the accessibility tree says 284/1191, and
  even its *width* is the 11 pt page pad rather than the content. So the rect is
  lost in UIKit's conversion of the hosted SwiftUI elements — not in the layout,
  not in the scrub overlay, not in the chip, and not in `convert`.
  Four remedies measured and rejected, all reverted except the first:
  1. settle the resting offset — closed as its own invariant
     (`TimelineRetainedRestingOffsetRefreshPolicy`, 7 tests), but the pixels were
     already right, so it changes nothing here;
  2. `UIAccessibility.post(.layoutChanged)` after a settled placement — rect
     unchanged;
  3. that plus `contentController.view.setNeedsLayout()` — rect unchanged,
     `isHittable` flipped to true;
  4. place the page *before* rebuilding the hosted root, so the rects would be
     baked at the new position — rect unchanged. Reverted: it reorders a path
     whose comments carry several hard-won invariants, and it bought no measured
     benefit.
  Two independent holes were closed on the way and are kept: the resting-offset
  re-placement above, and `strip.nle_clips` now publishing
  `count|totalFrames|blocks|markers|offset|content`, plus the probe element
  `probe.nle_strip.screen_frame` that answered this question and will be needed
  for the next one. Both are behind `AISS_ENABLE_KEYBOARD_HIDE_DEBUG` and
  launch-frozen.
  **What the next attempt has to change is the instrument, not the hypothesis.**
  Everything reachable from SwiftUI and from the public UIView geometry has been
  ruled out, so the next measurement has to come from inside the accessibility
  system itself: dump the hosted page's `accessibilityElements` and each
  `UIAccessibilityElement.accessibilityFrame` at the moment the strip is drawn at
  590, which says whether the element's frame is wrong or its conversion is. If
  the frame is wrong, the element needs an owner that recomputes it — e.g. an
  explicit `accessibilityFrame` override on the hosting controller, or giving the
  clip chrome its own `UIViewRepresentable` host whose frame is real rather than
  transformed. If the conversion is wrong, the page's resting placement has to
  stop being a UIKit transform, which is a change to the retained-page
  architecture and needs its own round.
  One thing worth saying plainly: the *feature* works. A person can see the chip
  and press it. What is broken is that assistive technology and automation cannot
  find it, and DEX-177's acceptance criteria include a real user being able to
  use it — so this stays open, but it is an accessibility-tree defect, not a
  restore-affordance defect.
  **Closed on 2026-10-29: the conversion was wrong, and the resting placement is
  no longer a transform on the hosting view.** The measurement asked for above
  was taken on the iPad (A16) simulator. Each identifier matched exactly one
  element, so this is not a stale copy. The same probe view answered 590 once it
  computed `accessibilityFrame` itself with
  `UIAccessibility.convertToScreenCoordinates(bounds, in:)`. With the default
  frame, the probe and the chip both still said 287. So the frames inside the
  hosted graph do not follow a transform set on the hosting view.
  `TimelineRetainedSettledPlacementPolicy` now places a settled, unstretched page
  by its viewport's `bounds.origin`, the way a scroll view moves hosted content.
  Live ticks, pinch and stale-zoom placements keep the layer transform.
  On the iPad (`dex177-ax`), all three cases pass. The head chip's accessibility
  rect now equals its drawn rect (`chip_ax=675`, drawn `minX=675`,
  `ax_vs_drawn_delta_x=0.0`, previously -341.5), and the tap aimed at the
  accessibility rect restores the clip. VoiceOver itself has not been tried on
  glass.
  Two debug affordances were added to make this class of bug visible at all,
  both behind `AISS_ENABLE_KEYBOARD_HIDE_DEBUG`: `strip.nle_clips` publishes
  `count|totalFrames|block frames|marker frames|offset|content`, and
  `screen.editor` publishes `drawnTotal`, `drawnClips` and `hiddenMarkers`. A
  screenshot can show that two boxes do not meet; only these say whose frames are
  wrong. The channel that actually cracked it was already there: the scrub
  overlay's `nle_scrub_touch_captured_diag` automation record carries the touch
  point, the exclusion rects it held at that moment, and whether the point was
  inside them. Reading it should be the first move for the next report of "a tap
  on the timeline did nothing", because it distinguishes "refused" from "never
  arrived" without a hypothesis.
- Remaining, in this app: nothing structural. The switch, the projection and the
  restore are in, and the flag goes out in `timeline.json` as a v2 clip key. The
  sibling side honours it in both directions now — see below.
- **Reversed on 2026-10-28, and this is the one that closes the round trip.** BOKKI's
  `FinalierImport` used to skip a record whose `is_deleted` is true. It now imports
  it as a deleted cut. The recorded reason for the skip — "that editor has no
  restore" — was wrong, and once it was corrected the skip had nothing left
  holding it up: `EditorModel.toggleDeleteOfTarget` flips `isDeleted` back,
  `TimelineView` draws a deleted cut, and `cutAtPlayhead` / `targetCut` return
  one, so a tombstone that arrives as a deleted cut is a state that editor
  already knows how to show and undo. The narrower argument ("a tombstone from a
  file has no history to restore *to*") is true but does not decide anything: the
  person who deleted the cut is the one opening the file, and "the delete is
  still there, undo it if you want" is the honest reading of the flag.
  Three parts of the change are not mechanical:
  `TimelineClip` carries the flag and `project(from:)` puts it on the `Cut`
  instead of acting on it, which is the whole difference between honouring the
  flag and obeying it; the transition rebuild now looks for the first *kept* cut
  after the left one rather than the immediately next record, because a
  tombstone between two kept cuts is the gap a dissolve bridges and the old
  adjacency check silently dropped every dissolve with one in the middle — the
  exact shape this editor's own export writes now; and the note changed from
  "not imported; this editor cannot restore them" to "shown as deleted cuts;
  restore one to bring it back", which is both true and actionable, with a
  Korean rendering in `FinalierImporter` since the note carries a count.
  Still refused, on a narrower ground than before: a file whose *every* record
  is a tombstone. Nothing in it is playable, and an editor with no footage and
  no player item is a state this editor has never been asked to show. The error
  text no longer claims a restore is impossible — it names FINALiER as the way
  back. `testADeleteSurvivesTheRoundTripAndCanBeUndone` covers the whole cycle
  (export → read → the cut is still deleted → restore → the film is whole), and
  `testImportReadsWhatExportWrote` now pins three cuts with the middle one
  deleted instead of the two it used to see.
- BOKKI's `FinalierExport` now writes the flag (2026-10-28), and the change is
  bigger than one line because the flag only means something if the frames mean
  something. A deleted cut keeps its frames and is written with `is_deleted`, so
  the package describes the timeline the editor holds instead of the film that
  survives; `total_frames` and the subtitles moved to that same timeline, which
  is the domain this app's writer already uses (`keptTime(forTimeline:)` was the
  projection step, and both readers apply their own). A project with nothing
  deleted is byte-identical to what it wrote before — the key is written only
  when true — except for the schema string, which is now the kit's
  `TaptionFinalierTimelineSchema.current` instead of a local `finalier.timeline.v1`
  literal: a v1 file carrying a v2 key is a version claim the file does not
  honour, and the literal is exactly the drift the kit was created to stop.
  Two consequences that had to be handled rather than noticed later:
  `Result.clipCount` is the kept count, because the UI says "N clips" and a
  tombstone is not one; and a deleted cut's video is now listed in `media.json`
  and copied by `CloudFolder`, because an importer that validates `source_ref`
  would otherwise report the tombstone as "not video" — a false explanation for a
  clip someone removed. That copy usually costs nothing: BOKKI's own deleted cuts
  are trimmed slivers of a clip that is already being copied. 150/150 engine
  tests pass, including two new ones (`testADeletedCutTravelsWithThePackage`,
  `testAPackageWithNoDeletesCarriesNoTombstone`) and the export test whose pinned
  numbers were the old behaviour.
  The import's note no longer says "deleted in FINALiER", because this editor
  writes the same flag now and a package can be one it saved itself.
- **The round trip is closed.** "A project saved by this app loses its tombstones
  the moment the sibling editor re-saves it" was true until the import change
  above, and it was never a writer problem: BOKKI's import dropped the record, so
  by the time its export ran there was nothing left to write. Both directions now
  keep the flag — this app writes it and reads it back as a restorable clip,
  BOKKI writes it and reads it back as a deleted cut — so a delete made in either
  app survives a save, a reopen and a re-save in the other.
- Order was not optional: both READERS had to honour the flag before either WRITER
  produced it. All four now do. This app's `NLETimelineIndex`/`NLEClipEditProjectionCache`
  hide a tombstone while keeping its frames and the video panel's `markDeleted` /
  restore drive it; BOKKI's `FinalierExport` writes the key and its
  `FinalierImport` turns it back into a deleted cut. The symmetry is now exact:
  both apps read a tombstone as a cut that is still there and still restorable.
- Acceptance: one project with a deleted clip publishes, opens in the sibling
  app, shows the same display duration and the same visible frames in both, and
  survives a delete → save → reopen → undo cycle on a physical device. Frame
  identity of the surviving clips is the contract; total display width is not.
- **DEX-177 (2026-10-29, physical iPad): the three hidden-chip cases pass.** The
  earlier "saw 1" failure was the harness, not the strip: the restored Caption
  Queue previewed its first DJI job over the just-split sample. The test now
  arms `TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW` through the existing
  `suppressRestoredCaptionQueuePreviewForUITests()` helper. Run `dex177-k`:
  head, join and tail pass. The accessibility offset those runs measured
  (`ax_vs_drawn_delta_x=-341.5`) was fixed by the settled placement above: run
  `dex177-ax` reads `0.0` at all four head samples and a tap at the accessibility
  rect restores the clip. The head test keeps `hidden_chip_head_timeline` as the
  permanent measurement. Still open: pressing the chip with VoiceOver and Switch
  Control actually on. Report: `ios/Reports/DEX-177/result.md`.

## Experiment

### EXP-001 — Opt-in speech-detail timeline visualization

- Use a separate worktree and Draft PR to evaluate a default-Off stack of Mel
  spectrogram, spectral-flux onset evidence, RMS envelope, existing waveform
  and an optional thin voice-state strip. It is an editing aid, not recognized
  words, speaker identity or a replacement for VAD/Whisper truth.
- Evaluate an optional Speech Rhythm View that compresses speech, silence,
  filler and emphasis into clearly differentiated bands and overlays only the
  Cleanup findings awaiting review. It must not replace the canonical waveform
  by default or imply that a candidate was accepted.
- Demand-driven analysis must reuse one bounded PCM/cache pipeline, remain off
  the main actor, preserve one frame mapping and leave Standard mode unchanged.
  Synthetic DSP tests prove math only; usefulness, alignment and resource cost
  require representative iPad/iPhone evidence before any merge decision.

### EXP-002 — Select replaceable Korean TTS providers

- Evaluate Supertonic 3 only as an isolated preset-local candidate because its
  official repository announced archival and support termination. Evaluate
  Qwen3-TTS Base as the remote voice-clone priority and a pinned native port as
  a high-end-iPad beta; evaluate Piper Plus only as a long-term FINALiER-owned
  Korean-model path and sherpa-onnx only as a replaceable ONNX runtime.
- Keep `AVSpeechSynthesizer` as an unapproved preview/fallback candidate until
  output rights are confirmed. Keep the owner-excluded providers in
  `.agents/skills/taption-speech-ai/references/tts-engine-candidates.md` out of
  source and model downloads.
- Keep Chatterbox as P2 research rather than the default local engine. Evaluate
  Nano and Multilingual variants separately and do not claim offline execution,
  emotion control, multilingual coverage or PCM streaming until the pinned
  native runtime and selected weights prove those exact capabilities.
- No candidate advances without separate code/weight/output-license proof,
  consent and deletion behavior, Korean quality, real-time factor, peak RSS,
  download size, cancellation, interruption, offline, thermal, long-form and
  App Store archive evidence.

### EXP-003 — Prototype Vox Studio AI as a text-to-motion documentary engine

- Treat `Vox Studio AI` and `Text to Motion Documentary` as working names that
  require trademark and brand-confusion review. Do not copy another publisher's
  protected visual identity or claim equivalent quality without measured proof.
- Start only after the current release blockers and FEAT-018's project,
  Transcript, Review, Word Motion and Storyboard prerequisites are stable. Use
  a separate worktree and Draft PR; this experiment must not redefine FINALiER
  Studio's shipping product or destabilize its subtitle editor.
- Accept a user script first, then evaluate provenance-preserving article URL,
  PDF, video-link transcript and generated-summary import. Separate the source
  into Hook, Problem, Background, Explanation, Evidence, Comparison and
  Conclusion; derive editable scenes, keywords, entities, numbers and evidence
  links without presenting inferred facts as source truth.
- Define one versioned, renderer-neutral Scene Graph as the canonical draft:
  background, camera, text, icons, images, maps, charts, diagrams, animation,
  audio, subtitles, timing, asset provenance and user locks. Generated scene
  drafts must remain editable, reversible and reproducible from pinned inputs.
- Map comparison, chronology, geography, quantitative data, structure,
  sequence, explanation and mechanism to bounded Split Screen, Timeline, Map,
  Chart, Diagram, Flow, Icon and Infographic templates. Maps, vector tiles,
  icons, photos, B-roll, fonts, music and effects must come through replaceable
  adapters with source, creator, license, attribution and download consent.
- Prototype camera and object motion as explicit tracks rather than destructive
  effects: zoom, pan, dolly, orbit, tilt, rotation and push; text, shape, SVG and
  image presets; numeric emphasis; parallax and depth only where the target
  device can preview and export deterministically.
- Reuse FEAT-011/019 voice artifacts and FEAT-008/020 Word Motion timing for TTS,
  subtitles and emphasized words. Music and effect sounds are recommendations
  with preview, mute, replacement and explicit application; never auto-publish
  or overwrite approved audio.
- Prove one rendering path and MP4/MOV export before evaluating Canvas, WebGL,
  Metal, Core Animation, Lottie, Rive or Remotion adapters. GIF, PNG sequence,
  SVG, HTML, Lottie/Rive and Final Cut, Premiere, Resolve, Motion or After
  Effects interchange require separate round-trip and format-ownership proof.
- Measure the `AI drafts 90%, user refines 10%` vision as scene acceptance rate,
  manual correction time, factual error rate, asset-license completeness,
  render determinism, peak memory, thermal cost and export success. The AI may
  generate an initial project, but the user remains the final editorial owner.

### EXP-004 — Evaluate a provider-neutral Voice Transformation feature

- Working name `Voice Transformation` / `음성 변환`: transform an existing
  managed Voice Clip into a new alternative Voice Clip (whole clip or selected
  speakers) without changing source media, subtitle text/timing, speaker IDs
  or `SpeakerVoiceProfile` (a recognition centroid, never a cloning model).
- Patterns to implement independently in Swift: immutable conversion request
  snapshot (source, model, engine, parameters, speakers; changed inputs fail
  closed), model/source hashing and provenance manifest, synchronized A/B
  preview, deterministic long-audio chunking, atomic artifact publication after
  full decode/duration/sample/hash validation, durable cancel/retry with no
  partial final artifact, one document mutation and undo record only on
  explicit install.
- Output must keep the input's exact frame duration and canonical sample count;
  all inference is local unless a separately approved remote provider is
  chosen. A fake engine proves the lifecycle before any real engine is admitted.
- The reference analysis (VoxWeave, AGPL-3.0; RVC MIT at the pinned revision)
  approves no runtime, model, weight or dependency: no AGPL/GPL source, Python
  runtime, PyTorch pickle or GPL FFmpeg enters FINALiER. Each candidate engine
  needs its own license, output-rights, security, App Store and physical-device
  performance proof. Start only after the Release blockers close.

## Documentation drift

None open. Add one named outcome here only when live source, the active
release note or version policy diverges from these documents.
