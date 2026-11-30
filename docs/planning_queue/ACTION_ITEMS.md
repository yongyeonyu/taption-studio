# ACTION_ITEMS

Only durable unfinished outcomes belong here, a few lines each with a pointer.
Live shift state comes from the current request and current-session evidence;
candidate-specific gates belong in the active release note; contracts belong in
`docs/product_behavior/` and `docs/project_reference/boundaries/`; proof methods
belong in repository skills. Remove an item when its outcome is complete. Git
retains completed history and the longer earlier wording of every item
(`git log -- docs/planning_queue/ACTION_ITEMS.md`).

"Source done" below means the code and focused tests are in `main`; it never
closes a physical gate. [`test.md`](test.md) lists the remaining work and each
physical-device test by device; this file keeps the outcomes and decisions.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- Source done. The only open gate is the installed-candidate physical motion
  proof owned by `PV-006`.

### RB-002 — Cut the first paid public candidate (iPad-only)

- Release plan (owner, 2026-11-16): the first paid release is **iPad-only at
  US$14.99, one-time (paid upfront)**. iPhone ships in a later release, and the
  price becomes **US$19.99** when it does.
- Done at 00.03.63 (369): the app target is iPad-only (`TARGETED_DEVICE_FAMILY
  = 2`); the `Taption Tests` host keeps `"1,2"` for iPhone measurement. 369 is
  on TestFlight (`ios/Reports/TestFlight/00.03.63-369.json`). The four
  iPhone-era audit scripts (`audit_device_surface_release_scope.py`,
  `audit_paid_public_release_surface.py`,
  `write_app_store_text_submission_packet.py`,
  `write_app_store_support_page_artifact.py`) still expect "iPad and iPhone"
  and stay as they are until the iPhone release (owner, 2026-11-16).
- Owner decisions 2026-11-16: fix the REL1116ALL follow-ups before review in
  the next build (00.03.64), including the two deferred file splits
  (`TimelineWaveformGPUScene.swift`, `SharedEditorBottomMenuViews.swift`) with
  their source-pin tests; an unsaved background export result is offered for
  saving or deletion when a new export starts; a clip move refused because of a
  hidden clip shows a short status message. Review submission waits until the
  iPad is repaired and the candidate is checked on it. Those follow-ups are in
  00.03.64 (370) (`ios/Reports/REL0364FUP/result.md`); the default Whisper
  model checksum pin is held (no authoritative manifest hash, download not
  pinned to an upstream revision). 00.03.65 (371) carries the REVPERF117
  review fixes (`ios/Reports/REVPERF117/result.md`) and pins the Small download
  to a verified revision; 00.03.66 (372) pins the Small checksum and byte count
  and moves the storage fixture to Turbo (`ios/Reports/WSPSUM1117/result.md`).
  Korean App Store
  description and keywords: draft for the owner first, then enter and save.
  iPhone source stays in `main`; project data stays lossless across both
  devices.
- Freeze the source scope only after the release blockers close, reconcile
  active worktrees, then cut once immediately before the requested physical
  install, archive or TestFlight cycle. Every piece of evidence must name the
  same candidate revision: `docs/quality_validation/VALIDATION.md` "Stable
  public candidate gate", `docs/project_reference/VERSIONING.md`.

### RB-003 — Prove `.finalier` package durability on a device

- Source done (`FinalierProjectStore`, `FinalierPackageIOTests`,
  `FinalierProjectStoreTests`; schema in
  `docs/project_reference/boundaries/project-storage.md`). No legacy `.aissproj`
  compatibility, by owner decision.
- Device-proved on the iPad on 2026-11-25 (`ios/Reports/PKG015F504/result.md`,
  Debug test host from `65238cbb0`):
  - 8 of 8 SIGKILLs during publish reopened at the last committed generation,
    with blob hashes verified, 0 quarantined and a further publish succeeding;
  - forced-margin low-storage preflight refused and kept the head;
  - no user path was lost.
- Remaining:
  - a real ENOSPC write (only the preflight was exercised);
  - an iCloud conflict (two devices on one account);
  - a protected external bookmark that relinks after the volume returns;
  - the REVPERF117 force-quit after rapid edits;
  - a candidate-build rerun of the kill cycles, or an owner decision to accept
    the Debug-host run.

### RB-004 — Owner sign-off of the Korean public copy

- Every Korean shipping entry is authored (`build_localization.py report`, 0
  N/A) and two mechanical/linguistic passes are done on `Language/screens/`.
- Remaining: one owner read of the Korean on shipping UI, Help, recovery/error,
  model lifecycle, privacy/consent and accessibility surfaces, including the
  tutorial, welcome and chapter copy in `Language/screens/help_tutorial_core.json`
  (never owner-read), then a same-candidate zero-missing report.
- Owner-read packet (2026-11-26): `ios/Reports/KORRD1126A/` (part 1 tutorial,
  227 rows; part 2 all other screens, 3,074 rows).
- Owner approved fixes for both parts: part 1 is committed (`130ba3e73`); part 2
  is applied and committed on 2026-11-28. Part 2 covers 150 reviewed
  rows, plus every export use of 출력 changed to 내보내기 and 일시 정지 spacing
  made consistent. Korean is 0 missing. Remaining: seeing the copy on the
  installed candidate.

## Physical verification

Each item needs the installed candidate, representative media and a
current-session log or recording. Install and version readback close none of
them. Procedure: `.agents/skills/taption-device-handoff/SKILL.md`.

### PV-001 — Representative frame-exact editing pass

- On the owner's long project: touch and trackpad drag, reversal, playback,
  pinch, subtitle move/trim, clip trim/split/move/delete, dissolve add/resize/
  remove, normal ↔ edit transitions, software and hardware keyboard, then
  save/reopen with exact frames, clip identity/order and subtitle timing.
- Judge video, ruler, waveform, playhead, clips, subtitle blocks/text and
  selection at one project frame; one document/undo/save commit on release.

### PV-002 — VAD-to-final-boundary timing quality

- Run Auto Caption on real speech and keep the device log and subtitle
  artifact. The processing record must be the single pipeline in
  `docs/project_reference/boundaries/speech-analysis.md` with no second model,
  timing or snap pass after publish.
- For chosen utterances compare VAD speech edges with final subtitle frames:
  the cue join is the verified model frame, otherwise the deterministic 50:50
  VAD-gap midpoint; long silence is unchanged.
- A claimed neural result needs `boundary_dl`/`value`,
  `actual_neural_inference=true`, the model version and bundled artifact SHA in
  metrics and provenance; one invalid-model run must record `midpoint_50_50`.

### PV-003 — Export and professional-editor handoff

- Reopen a project and validate current video, subtitle and FCPXML outputs:
  first/middle/last caption text and timing, linked media, clip order, in/out.
- Native LumaFusion compatibility stays unclaimed (`FEAT-003`). Repeat the
  burned-subtitle lane on iPhone hardware before iPhone ships.

### PV-004 — Distribution and account closeout

- For the selected candidate only: archive, TestFlight/App Store processing,
  metadata, screenshots, review notes, price (`RB-002`), privacy declarations.
- `support@bokkiyaw.com` (privacy, support, bug-report Bcc) must receive mail;
  the public site still needs the same address. The App Store Connect app name
  must read FINALiER.
- `https://bokkiyaw.com/finalier/` and `/finalier/privacy/` must be served
  (drafts: `ios/Reports/HLPTUT1106/web/`) and entered in App Store Connect
  before the old `github.io` pages retire. The page still has no app screens;
  take them from a candidate with the bundled sample only.
- App Store image/video refresh `ASOGEN1115` is paused until December 2026;
  check the generation credits before resuming (`ios/Reports/ASOGEN1115/`).

### PV-005 — Sealed cut analysis v1.1 on real footage

- On representative 4K iPad media (iPhone before iPhone ships): same-revision
  accuracy, elapsed time, thermal, memory, cancellation, progressive-split
  order and false positives; record the loaded runtime tag and the decoded/
  candidate/verified/rejected counts. A higher level may not lose or move a
  lower level's detections
  (`docs/product_behavior/CUT_ANALYSIS_LEVEL_CONTRACT.md`).

### PV-006 — Retained-page and waveform-cache behavior on iPad

- Settled playback, rapid two-way touch and trackpad drag, pinch release and a
  memory-pressure contraction on long media: no blank lane, stale raster, frame
  drift or resolution downgrade.
- Join `waveform_surface_state` and `materialization_window_resolve` by
  `retained_page_generation` and the retained frame bounds; ruler/waveform host,
  subtitle GPU page and materialization interval must agree.
- Keep cold, memory-hit and disk-hit `waveform_loaded` rows with
  `cache_work_main_thread=false` and bounded in-flight extraction.
- Also unobserved on a device: a nil Metal drawable replays the latest
  presentation once per generation; a resident buffer dropped by a moved byte
  limit is prepared again; backgrounding during a boundary drag or selection
  move cancels the preview and leaves the next sweep selectable.

### PV-007 — Clip Reorder scrolling and delayed lift

- Source done (`UI/Release/Features/ClipReorderMode/`). On a device: slow and
  fast swipes from selected/unselected thumbnails and subtitle columns, the
  0.5-second lift and red border, seek tracking, reversal, first/last bounds,
  edge auto-scroll, no persistent blank thumbnails, 213-clip responsiveness.
- Playback widget hidden for the whole mode with the Top/Bottom setting
  unchanged; filmstrip top on the special-buttons line; Reset disabled before a
  change and during a lift, and it restores order without document/undo/save.

### PV-008 — Timeline edits made during a cut analysis

- Source done and partly proved on iPad Pro (`ios/Reports/CUTGAP1112/result.md`).
- Open, unit-tested only: cancelling a run after an edit, a trim and a reorder
  during the run, redo after the undos, a timeline that already had hidden
  clips at the start.
- Decide: a cut inside a clip hidden during the run is not applied (restoring
  the clip leaves it uncut); cancelling a split-resetting run after an edit
  does not bring earlier splits back without further undo.

### PV-009 — Side-by-side cut-analysis units

- Source done (`VideoCutAnalysisWindowedRunner`,
  `VideoCutAnalysisExecutionPolicy`); four units ran 2.48x sooner with identical
  frames on iPad Pro.
- Open: the full 30-minute run through the product runner (`P1_p9_wide4`) for
  wall time, cut identity, heat and real peak memory. The memory thresholds are
  provisional until a device figure exists; a 6 GB or smaller iPhone, the
  recovery stage and the editor path are unmeasured. Resume commands and the
  media-transfer limit: `ios/Reports/CUTGAP1112/result.md`.

### PV-010 — Hidden-clip restore with assistive technology (`FEAT-027`)

- The hide/restore model, drawn timeline, `.finalier` v2 `is_deleted` flag and
  the sibling-app round trip are in source; the three restore-chip cases pass on
  a physical iPad (`HiddenClipMarkerRestoreUITests`,
  `ios/Reports/DEX-177/result.md`). Contract:
  `docs/project_reference/boundaries/editor-timeline.md` and
  `boundaries/project-storage.md`.
- Open: press the chip with VoiceOver and with Switch Control on a device;
  measure one body pass with about 1,000 captions and one hidden clip on iPad;
  one project with a hidden clip opened in BOKKI Editor and back on a physical
  device (same display duration and visible frames, hide → save → reopen → undo).

## Bug

### BUG-002 — Similar-speaker A/B quality on a device

- Source done: the harness needs an explicit built-in or FluidAudio engine and
  paired ground truth, and scores after permutation matching.
- Run both engines on the same two-similar-voice media and labeled sidecar on
  one candidate. Close only when each log proves the requested engine ran,
  measurement is complete and subtitle text/order/ids/timing stay exact.

### BUG-003 — Reopened-project video-info diagnostics on a device

- Source done (`video_info_opened` pending, then one
  `video_info_metadata_reconciled`). On the installed iPad candidate compare the
  visible rows with the reconciled event from the same popup session; dismiss
  during one read and confirm the metadata settles exactly once.

### BUG-004 — Unified Learning popup on devices

- Source done (`PrimaryEditorPopupLayout`). On one iPad and one iPhone compare
  Settings and Learning panel geometry and chrome, rotation, scroll to the last
  row, footer clearance, close control and keyboard/safe-area behavior.

### BUG-006 — Launch and lifecycle suspicions, measure before changing

- Measured, no change warranted: `TaptionApp.init` 15–51 ms; the
  `betaDeviceTest*` probes have no shipping writer (`ios/Reports/BUG006/result.md`).
- Measured 2026-11-26 (`ios/Reports/BUG6ME1126/result.md`, simulator and
  source):
  - Deferred E5RT purge: ~0.4 s on the main thread in `TaptionApp.init`
    (248 files / 750 MB, Mac disk), once after Clear cache. Fixed in source
    (owner chose to move it): launch renames the cache aside and deletes it
    off the main thread, falling back to the in-place purge; simulator 40/40.
    iPad launch timing not measured.
  - Batch worker model: no leak (one per app by design, shared decoder;
    release test passes).
  - The 16 `Task` properties not cancelled in `deinit` are all weak, bounded
    or aliased; no change.
- Open: the unordered main-queue write of `localPlayheadFrame` in
  `TimelineViewportCanvas` is a plausible stale materialization window after a
  stop+seek in one turn. Diagnostic added (owner approved, `PLHPRB1126`):
  `timeline_deferred_playhead_write_reordered` logs a deferred refresh that
  lands after a newer committed write, writes unchanged; simulator 444/444
  timeline tests. Device stop+seek run pending; a naive guard risks the
  frozen-initial-window bug.
- Accepted: a run in flight outlives the editor model
  (`ContentViewModelReleasedModelRunTests`, `withKnownIssue`).

### BUG-007 — Keyboard does not return after Hide on the owner's iPad

- `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit` fails after its Hide
  keyboard tap (`ios/Reports/RTNKEY1104/`). The simulator brings the keyboard
  back within 1–5 s; the owner's iPad through the pencil does not.
- Next: run `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` on a
  device and confirm whether editing really ends
  (`SubtitleEditingTerminalExitTrigger`).
- 2026-11-30 (`HIDEXT1130`): the simulator run fails because it has a
  hardware keyboard attached; Hide minimizes to the 69 pt bar and the text view
  never resigns, so the app gets no Hide intent. Not the owner's iPad path.
  Owner decision 2026-11-30: no; when a hardware keyboard is attached and Hide
  only minimizes the keyboard, editing stays (`KEYBOARD_INPUT_SCENES.md`).
  Still open: the iPad run of the test (Enable UI Automation passcode).

### BUG-008 — Open findings from the 00.03.65/66 code review

Review of `4e810452e..71bf06696` (2026-11-18); the fixes are in `e23ee35d9`
(`ios/Reports/BUGFIX1118/result.md`), not in 00.03.66 (372); they ship with the
next cut and need the Release stack gate.

- Fixed, focused tests pass: unreadable manifest is `unavailable`, not
  `invalidManifest` (`loadActiveJob` only removes decode/schema/containment
  failures; an unreadable manifest was never an active-job candidate, so the
  risk was a read failing between the two reads); a drifted pinned model is not
  reused by the download path or `verifiedWhisperMenuModelInstallInfo`; the
  ruler marker recovers on `.onDisappear`; smart-cut audio formats compare by
  rate and channel count only.
- Open, device: the playhead handle's `.onDisappear` ends a scrub early if the
  view is rebuilt mid-scrub; judge it with the cancel scenarios
  (`taption-device-handoff`).
- Open, negligible: `FinalierProjectStore.publishQueues` keeps one queue per
  package path for the process lifetime.
- Deferred performance work, measured on Mac/simulator 2026-11-25
  (`ios/Reports/PRF1125B08/result.md`; estimates, not device evidence):
  autosave backup identity read 0.3–1 ms (negligible); unchanged-blob re-hash
  +250 ms per save at 350 MB, off the main actor, now fixed in source
  (`BLB1125H02`: the app's publish reuses a `.file` blob hash while the
  source's device/inode/size/mtime/ctime stamp is unchanged; package tests
  pass, the core test fails without the fix; no device timing);
  queue checkpoint ~290–450 ms
  per save at 50 items (base cost, not n²; `QCP1125S03` breakdown: ~7 ms per
  item of path containment and proof-stamp checks in the group publication,
  many small calls rather than one hot spot, measured at load 77–220; a
  containment-resolution change gave no measurable gain and was reverted;
  on iPad Pro 12.9 (6th gen, Debug `-O`, 2026-11-26) a no-change save of a
  50-item queue takes ~690 ms, ~14 ms per item, almost all in the group
  publication's per-item containment/proof checks; off the main actor; fixed
  in source (`QUESAV1126`, owner chose B): a checkpoint verified in this
  session is reused while every verified file's change stamp is unchanged;
  simulator 50-item save 15–18 ms (fresh verification 176–212 ms), 73/73
  queue tests pass; iPad timing pending; on that iPad, checkpoint capture right after a
  project publish threw `sourceChanged` on `generation.json` (run 1 failed on
  it; run 2 needed 2 retries in 50 captures), which could fail a queue item;
  cause found (`CAP1126S01`): renaming a folder makes iOS add
  `com.apple.dataprotection.policy.exception-applied-by` to its files and bump
  their ctime once 3–66 ms later, and publish commits by such a rename;
  fixed (owner chose A, 2026-11-26): `TaptionFileIntegrity.proof`
  and `TaptionFileProofMemo` re-read a ctime-only move up to twice (50/100 ms);
  iPad capture right after publish 0/300 failures (3/300 before the
  final-check race fix); the device-only failure of
  `BatchCaptionQueueStoreTests/missingRequiredManifestReportsExactPath()`
  predates the fix (baseline run without it fails the same way); cause found and fixed in
  source (`MRMANI1126`: a missing file's `/private/var` spelling failed the
  containment key check before its path diagnostic; simulator 32/32, iPad
  rerun pending)); smart-cut peak +500–680 MB on the
  simulator, not tied to re-encoded frames; the iPhone 11 Pro attempt
  (2026-11-25) produced no number: fixture writing stalled at 0 KB for ~7 h,
  likely because the test host was not foreground for the hardware encoder,
  and was stopped; still needs a device measurement;
  full-clip preparation takes ~3.3 s on a 10-minute clip, but reordering
  `detectLanguage` gains nothing on the menu/queue path: the prepared audio
  feeds VAD, the detection range needs VAD speech ranges, and recognition
  needs the prepared audio anyway (2026-11-25 source read). Fixes wait for the
  owner's choice.
- UI test `testModelStorageDeleteUnusedForcedFixture` passed on the
  simulator with the 8 s repository fixture (`MDLSTR1126`, 2026-11-26).
- Not run: the `BetaDeviceTestRunner` model-storage assertions (iPad Test
  Console), an in-app Small download at the pinned revision.

## Performance

Physical performance gates are under Physical verification (`PV-006`).

### PERF-001 — Trim build and test link surface

- The one `#huggingFaceTokenizerLoader()` call (`TaptionSpeechRuntimeKit`,
  `LocalLLM/LocalLLMRuntime.swift`) pulls the swift-syntax macro plugin into app
  and archive builds. Deferred: a hand-written loader copies the macro's
  tokenizer bridge and cannot be proven equal without an installed model. Any
  change needs a Release archive, the dependency graph report and
  `Scripts/validate_version.sh`.

## Feature

Feature work is frozen until the Release blockers close unless the owner
changes priority. Every new feature first satisfies
`docs/project_reference/FEATURE_BOUNDARIES.md`. Items marked "in source" were
released from the freeze by the owner (`HLPLND1103`) and keep only their open
gates here.

### In source, open gates only

- **FEAT-001 Theme and chrome polish** (`ios/Reports/THMPOL1104/`): owner
  visual review on a device. Default-theme cool surfaces, transport per-leaf
  hues and bottom-menu weight were measured and left as authored.
- **FEAT-002 iPhone editor** (`IPHN019A1`, `PHNCHR1105`, `IPHNUX1107`,
  `PHNCLS1108`; state in `docs/project_reference/boundaries/editor-ui.md`):
  hands-on touch on a physical iPhone (first pencil tap keeps the keyboard, key
  column, top bar, tool dock, bottom sheets, landscape, VoiceOver); the
  gesture-anchored, prompt and system popups; popups on a physical iPad.
  `PhoneSurfaceScreenshotUITests`/`PhonePopupInventoryUITests` can fail a
  relaunch with "start-ch2 never became ready". Later: subtitle list as a
  three-detent sheet, direct timeline pinch, other iPhone sizes, and a reviewed
  iPad/iPhone role matrix before hiding any advanced surface. Not part of the
  first paid release (`RB-002`).
- **FEAT-002H Help tutorial** (`HelpTourCatalog`; `HLPLND1103`, `HLPTUT1106`):
  hands-on iPad pass of the first start, every chapter and the Help popup in
  light theme, plus VoiceOver; nine shortcut-practice steps need a physical
  keyboard; the iPad rerun of the step-2 gesture test has not run; measure the
  cost of `tutorialAnchors` updating `ContentView` state while the tour is
  hidden before changing it.
- **FEAT-009 Media Manager** (`ios/Reports/MEDMGR1104/`): managed-blob removal
  (no package API), proxy copy as a user action, Photos relink, external SSD
  proof, byte-level copy progress. `MEDFIX1128` (in source, app tests not
  run): an audio-only file is refused for a video record, and a managed record
  is copied back into the project on relink (refused while its copy exists).
- **FEAT-012 Support diagnostics export** (`SUPDGN1104`, `BGXPOS1126`): the
  report now sends to PostHog (owner, 2026-11-26); email route removed, iCloud
  Upload hidden, Share File kept. Open: physical Send read back in PostHog,
  share proof, App Store privacy label and privacy page (`test.md` W13).
  Deletion is by the report ID shown after sending.
- **FEAT-014 Style Presets and Brand Kit** (`ios/Reports/STYPRS1104/result.md`):
  listen to the preset messages in the VoiceOver pass; Word Motion defaults
  wait for `FEAT-008`; no in-app kit name editor.
- **FEAT-017 Offline review package** (`REVPKG1104`): rendered proxy instead of
  originals, comment resolve/reply, seek from a comment, device proof; legacy
  FCPXML projects without a sidecar show their comments as conflicts.
- **FEAT-022 Custom avatar packs** (`AVTPCK1104`; contract in
  `.agents/skills/taption-avatar-pack/references/avatar.md`): Photos album as a
  source for the Avatar Packs popup, per-tile adjustment, cross-device sharing
  beyond the file, iPad proof of import/reopen/export/memory/accessibility and
  source/reference licensing. Later: provider-neutral generation guidance, and
  subtitle-intent/audio-energy role selection.
- **COL003F295 21-video collection** (owners in
  `docs/project_reference/boundaries/batch-queue.md`): prove frame
  correspondence between each LRF proxy and its original MP4 on the owner's 21
  pairs (duration/FPS are checked, frames are not); support and test the
  final-video return from LumaFusion/Final Cut.

### Caption text art (bridge directives, owner released from the freeze 2026-11-28)

- **FEAT-029 Kaomoji picker** (`KAO1125A01`, bridge
  `pickle-bridge/inbox/2026-11-25-1017-kaomoji-picker.md`): browse
  `KaomojiLibrary.json` v2 (452 single-line items, 10 categories) by category
  and Korean tag, insert at the subtitle cursor; plain subtitle text that
  survives SRT export/import; CC BY 4.0 attribution in the third-party notices.
  Started 2026-11-28 (`ios/Reports/KAO1125A01/result.md`).
- **FEAT-030 Feature-phone multi-line text art** (`ART1125A01`, bridge
  `pickle-bridge/inbox/2026-11-25-1028-featurephone-art.md`): an art tab in the
  FEAT-029 picker over `FeaturePhoneArt.json` (26 items); the line switches to a
  monospaced font with a license fit for a paid closed-source app; burned-in
  export only, with an SRT warning or marker; no whitespace sanitizing on art
  lines.
  - Font: owner chose D2Coding 1.3.2 (SIL OFL 1.1) on 2026-11-28, after a
    trial of Nanum Gothic Coding, D2Coding and Noto Sans Mono CJK KR.
  - The 26 arts are re-authored so every character has a D2Coding glyph and
    sits on its 1- or 2-cell grid (`FeaturePhoneArtD2CodingTests`;
    `ios/Reports/ART1125A01/result.md`).
  - Implemented: picker art tab, per-caption monospaced burn-in, whitespace
    preservation, hygiene skip, SRT import and export spacing, SRT save warning.
    The picker insert and preview passed an iPad UI test on 2026-11-29; the unit
    tests, burned-in export and SRT warning are not proved on a device.
  - Owner approved the download on 2026-11-29: the unmodified Regular TTF is
    bundled with its OFL notice and a Help notice entry.
  - Open: picker search is by tag chips only (no name search field).

### Not started — domains and data

- **FEAT-005 Canonical Transcript domain**: immutable recognition evidence
  (engine, model hash/version, word timing, confidence, speaker, VAD source)
  kept apart from editable Subtitle; Subtitle, Script, Translation and Word
  Motion derive from snapshots. Meanings: `PRODUCT_DEFINITION.md` "Canonical
  data meanings".
- **FEAT-013 Extract legacy feature Stores**: staged, behavior-preserving waves
  out of `ContentViewModel` (owner decision); no wave has started. Timeline
  core stays under one writer and gets file splits only. Rules:
  `FEATURE_BOUNDARIES.md`.
- **FEAT-015 Independent Translation tracks**: derived per language, never
  overwrite the source; per-segment review, glossary, stale-source detection;
  local by default, remote needs separate consent and license approval.
- **FEAT-019 Script, Recording and Voice Timing domains**: Script separate from
  Subtitle/Transcript; Recording owns capture sessions and takes; VoiceFit
  adjusts silence and pauses before a bounded rate change, never whole-clip
  stretch by default.

### Not started — review and cleanup

- **FEAT-006 Unified Review/QC queue**: one sequential queue over lint,
  damage, overlap, confidence, timing and speaker findings plus CPS, line,
  gap, safe-area, cut-crossing and terminology checks; candidate-only filler,
  repeat and long-silence detection. AI never edits the timeline by itself;
  one project glossary for STT, search, translation and TTS.
- **FEAT-007 Non-destructive transcript cleanup**: approved deletions and
  silence shortening become reversible edit decisions with affected frames and
  before/after duration shown; confidence alone is never approval.
- **FEAT-024 Language-aware Subtitle Reflow**: proposals from an immutable
  snapshot with explicit Korean and English policies and a recorded policy
  version; preview, user locks, one undo; unresolved findings go to `FEAT-006`.
- **FEAT-016 Complete editor accessibility**: VoiceOver subtitle navigation and
  frame adjustment, keyboard-only editing, Switch Control targets, high
  contrast, a stated Dynamic Type range, Reduce Motion, and accessibility
  elements for Canvas/Metal surfaces.

### Not started — external AI (BYOA)

- **FEAT-028 External AI connection (Bring Your Own AI)**: owner decision
  2026-11-29 made the app-owned relay (`FEAT-031`) the default path; this
  user-key path is now its later second transport. Cut analysis and
  Whisper stay local; an external AI only polishes text. The app provides the
  connection, the user owns the credential and the cost; no key or SDK is
  embedded, original media never leaves the device, and each project/session
  opts in. Source directive:
  `pickle-bridge/done/20261125-0207-external-ai-design.md` (`AIX1125A01`).
  Policy gate: `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`
  (replaced 2026-11-25: a user-owned key is approved, nothing ships until a
  batch meets its release requirements and App Review approves it). Owner decisions 2026-11-25: starts after the Release blockers close;
  the direct API-key path comes before the relay/MCP path; Claude first, Pickle
  for batch work, ChatGPT/Gemini/Muse listed but disabled. Every phase returns
  proposals the user accepts; AI never edits the timeline by itself
  (`FEAT-006`).
  - **Phase 0 — design and gate**: done except App Review approval, which
    belongs to the batch that ships a provider path. Design, code comparison
    and the architecture record (owners, identity, consent, key storage) are
    in `docs/product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md`; planned owners
    are registered in `boundaries/speech-analysis.md`. Owner decisions
    2026-11-25: key in iCloud Keychain, per-project consent plus a per-send
    summary, amount shown instead of price.
  - **Phase 1 — connection**: a connection section in the existing AI
    settings tab, provider IDs in the registry, user-entered Claude API key
    stored on the device, per-project opt-in and a connection check. Relay/MCP path (Claude Code, Pickle) follows
    inside this phase only after the direct path is proven.
    - **Done (source + simulator tests, branch `claude/byoa-phase1-257db0`,
      `ios/Reports/BYOA1130P1/result.md`)**: `Core/Release/ExternalAI/`
      (shared `ExternalAITransport`, Claude user-key transport with a free
      `GET /v1/models/claude-opus-5-5` check, synchronizable Keychain store,
      per-project consent off by default) and the Providers-tab section in
      `UI/Release/Features/ExternalAI/`. Registry: Claude enabled; ChatGPT,
      Gemini, Muse, Pickle listed but disabled. The policy audit allows only
      the Claude transport file to name its host. Sends no subtitle text.
    - **Owner decision 2026-11-30**: the AI tab opens in the release batch,
      once review materials, privacy answers and Help are ready, not before.
    - **Open**: the AI tab stays closed in Release (DEBUG-only
      `-FinalierExternalAIConnectionPreview` reopens it); `ContentView` must
      pass the saved project package (`externalAIProjectURL`); a real-key check
      and iCloud Keychain sync on two devices by the owner; on-screen check of
      the section and a Release build/stack check; App Review, privacy answers,
      Help and review notes belong to the batch that ships it.
  - **Phase 2 — batch subtitle polish**: after local Whisper finishes, send the
    whole subtitle text and apply chunked results in order; error, line-break
    and misrecognition fixes plus the punctuation rule (drop periods, restore
    `!`, `?`, `~` from context). Needs a new polish schema and app-side
    chunking; the v1 envelope is translation-only and capped at 500 cues.
  - **Phase 3 — review**: external review of Apple on-device translation
    (`FEAT-015`), AI-built project glossary (CSV path exists), speaker-label
    context correction (`BUG-002`), bracketed sound descriptions.
  - **Phase 4 — publishing and styling**: YouTube chapters, title and
    description, thumbnail copy; SRT-only auto emphasis (bold, italic,
    underline, `<font color>`). The jamo typing effect is built in the app
    (`JAM1125A01`); an AI task would only propose the lines. Emphasis first resolves the collision with
    speaker colour, which already uses `<font color>`.
  - **Phase 5 — storyboard**: scene/subtitle reorder proposals as
    non-destructive project variants cut only at scene boundaries, suggest and
    whole-storyboard modes (`FEAT-018`), Shorts extraction, transcript Q&A over
    the existing subtitle search.
  - **Phase 6 — real time and learning**: Mac daemon with direct LLM calls for
    the real-time pipeline; a learning loop that stores timing, speaker rate
    and line-break findings for the next recognition.

### In progress — AI assist through an app-owned relay (`AIASST1128`)

- **FEAT-031 AI assist (on-device first, Bedrock/Deepgram through a relay)**:
  design, credit guard and the first policy slice are in
  `ios/Reports/AIASST1128/result.md`. Four features: STT context correction
  with Pencil/Scribble candidates, speaker split and tone cleanup, Pencil
  margin memos turned into reviewed batch edits, and filler/silence/highlight
  detection with scrub or one-tap cut. Every result is a proposal on a
  revisioned snapshot, applied as one undo step.
  - **Done (source + package tests)**: `TaptionSpeechPolicy/AIAssist/` —
    `SpeechCleanupCandidateDetector` (on-device filler/silence/sparse
    candidates, 30% scrub selection, cut plan), `AIAssistCallGate`,
    `AIAssistResponseCache`, `AIAssistFailurePolicy`,
    `ContextCorrectionProposal` (prefilter, v1 contract, validator, candidate
    merge). No app wiring, no network code.
  - **Owner decision 2026-11-29**: the app-owned relay is the default
    external AI path; BYOA (`FEAT-028`) is the later second transport. Policy,
    ADR and `audit_external_ai_subtitle_review_policy.py` updated.
  - **Owner decisions 2026-11-29, also**: cloud AI ships as a monthly Pro
    subscription in the version after the first paid release (none in the
    first paid release); Deepgram receives only consented extracted audio
    after a per-send summary; the relay is a new FINALiER-only
    `finalier-ai-relay` Worker with the BOKKI modules copied and pinned.
  - **Done (source + simulator tests, branch `wired/spcleanup`)**: Project
    menu → Fillers and Silences popup (`UI/Release/Features/AIAssist/`,
    bridge `ContentViewModel+SpeechCleanup.swift`). Candidates from VAD and
    captions, preselected cut candidates, a drag across the candidate strip
    selects what it covers by 30%, one cut = one undo step, a stale plan is
    refused. Simulator: 41/41 selected tests pass. Physical iPad check open.
  - **Next, on-device only (no policy change)**: candidate stripes on the
    timeline itself, the PENCIL1128 zigzag recognizer, and Scribble candidate
    chips from the existing proofreading runtime. The Help entry is done
    (`AUTORN1130`, `help-clip-cut-editing-slide-5`, source + simulator test,
    uncommitted).
  - **Next, relay**: the new `finalier-ai-relay` Worker from the BOKKI
    `trip-relay` gate/Bedrock/pricing modules plus new App Attest
    verification, tested locally; deploy, secrets and real calls need the
    owner's direct approval. Then the relay transport (the only file naming
    the host), consent store, result store, policy/audit/privacy/Help updates.
  - **Done 2026-11-30 (uncommitted, local tests only)**: `RELAY1130` —
    `tools/finalier-ai-relay/` (gate order, App Attest assertion check,
    context-check v1 contract, pinned BOKKI modules), `node --test` 109/109,
    not deployed, no secret, no network. The App Attest registration
    verifier follows Apple's "Verify the attestation" steps and has run only
    against test-generated chains and Apple's documented sample. Open before
    deploy: the Apple root certificate, Team ID, bundle ID, environment and
    validation categories from the owner, a physical-device round trip,
    the remaining primary-source checks, the design deviations listed in
    `ios/Reports/RELAY1130/result.md`, and the owner's approval for D1,
    secrets and deploy. `ZIGZAG1130` — `PencilStrokeClassificationPolicy`
    (vertical cut, zigzag, unrecognized) and `scrubFrameRange` in
    `TaptionSpeechPolicy`, 28 package tests (77 pass). Open: Pencil capture
    view, timeline wiring to `candidates(_:coveredBy:)`, owner registration
    in `FEATURE_BOUNDARIES.md`, iPad Pencil threshold proof
    (`ios/Reports/ZIGZAG1130/result.md`).
  - **Gates**: provider data-retention terms and prices checked from primary
    sources before deploy; simulator and physical Pencil/Scribble proof;
    authored Korean copy.

### Not started — caption motion

- **FEAT-008 Word Motion v1**: word timestamps, active-word highlight,
  number/brand emphasis, a bounded preset set, word-level overrides.
- **FEAT-020 Advanced Word Motion paths**: bounded per-word position, rotation,
  scale and entry/exit paths on one frame-to-X map; gated on timeline
  performance, memory and Reduce Motion. 3D is separate.
- **FEAT-021 Pencil handwriting and keyword assets**: guided vector capture
  with stroke order, opt-in reversible substitution, deterministic packaging.
- **FEAT-023 Word Motion composition layer**: `WordSlot` objects derived from
  Transcript words, frame-addressed motion tracks, a versioned Motion Library,
  reusable word/group/sentence assets, rule-based suggestions first; one
  immutable packet drives preview, reopen and export. No third-party style
  names or copied visual identity.

### Not started — audio and voice

- **FEAT-011 Limited audio lanes and voice synthesis**: Original, Narration,
  AI Voice and Music/SFX lanes only (general multitrack stays in BOKKI Editor,
  `FEATURE_BOUNDARIES.md`); non-destructive effects; providers behind
  `VoiceSynthesisEngine`. Provider choice is blocked on `EXP-002`.
- **FEAT-025 TTS and Voice Profile workflow**: capability-driven controls,
  consented guided enrollment with quality checks, encrypted profile data and
  one irreversible delete, pronunciation dictionaries, segment-only
  regeneration, model lifecycle with separate code/weight/output licenses.
- **FEAT-026 Dubbing tracks and Voice Library**: per-language tracks derived
  without overwriting the source, voice names from verified manifests,
  per-speaker voice mapping only with consent, local-first with explicit
  remote opt-in. Lip-sync and a voice marketplace are separate scopes.

### Not started — media, export and handoff

- **FEAT-003 Native LumaFusion package**: only from a vendor-documented schema
  or an accepted user-owned sample; prove relinked media and editable
  first/middle/last text and timing before any claim.
- **FEAT-004 Pexels stock search and clip import**: optional manual search and
  caption-derived suggestions, explicit selection, ordinary local-clip import,
  no credentials in the app, source/creator/license metadata kept.
- **FEAT-010 Export profiles and media contracts**: add a profile only where
  the receiving format is proven; define VFR/PTS, HDR/color, audio/loudness,
  free-space preflight, background interruption and partial-file recovery
  first. Current contract: `SUBTITLE_VIDEO_EXPORT_CONTRACT.md`.
- **FEAT-018 Storyboard and publishing handoff**: after durability, Transcript,
  Review and Word Motion are stable; an exportable package and metadata first.
  Account connection, upload and generative video need separate approval.

## Experiment

Each runs in its own owner-approved worktree and Draft PR, default Off, and
needs representative device evidence before any merge decision.

- **EXP-001 Speech-detail timeline view**: Mel spectrogram, onset, RMS and an
  optional Speech Rhythm View as an editing aid; one bounded PCM/cache
  pipeline off the main actor; Standard mode unchanged.
- **EXP-002 Korean TTS providers**: candidates, exclusions and gates are in
  `.agents/skills/taption-speech-ai/references/tts-engine-candidates.md` and
  `references/chatterbox.md`. No candidate advances without code/weight/output
  license proof, consent and deletion behavior, Korean quality, real-time
  factor, peak RSS, offline, thermal and App Store archive evidence.
- **EXP-003 Text-to-motion documentary engine** (working names need trademark
  review): starts only after the release blockers and `FEAT-018`
  prerequisites; a versioned renderer-neutral Scene Graph, licensed asset
  adapters, one proven render/export path first; must not redefine the
  shipping product.
- **EXP-004 Voice Transformation**: turn a managed Voice Clip into an
  alternative clip with exact frame duration, immutable request snapshot,
  atomic publication and one undo on explicit install; a fake engine proves
  the lifecycle first. No AGPL/GPL source, Python runtime, PyTorch pickle or
  GPL FFmpeg enters the app; each engine needs its own license and device
  proof.

## Documentation drift

- None open.
