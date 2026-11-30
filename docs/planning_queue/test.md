# test.md — remaining work and physical-device test list

Owner-requested working list (2026-11-18). It collects what is left to do and
every item that only a physical device can close. It points to
[`ACTION_ITEMS.md`](ACTION_ITEMS.md) (outcomes and design decisions),
[`VALIDATION.md`](../quality_validation/VALIDATION.md) (what counts as proof) and
[`taption-device-handoff`](../../.agents/skills/taption-device-handoff/SKILL.md)
(procedure, shared-device queue, data preservation). It never restates those
contracts.

Rules for this file:

- A box closes only with installed-candidate evidence from the current session
  (device log, recording, xcresult). Source, build, install and version readback
  close nothing here.
- Every line names the same candidate revision as its evidence. Evidence goes to
  `ios/Reports/<ID>/`; remove a line when its proof is recorded in
  `ios/Reports/<ID>/result.md` and the matching `ACTION_ITEMS.md` item.
- Candidate state at the time of writing: TestFlight 00.03.66 (372) is VALID.
  `e23ee35d9` (BUG-008 fixes) is on `main` but **not** in 372; it ships with the
  next cut and needs the Release stack gate (`check_release_stack.sh`).
- The iPad is under repair. Nothing under "iPad" below can start until it is
  back; first-paid-release review submission waits for it (`RB-002`).

## 1. Work that is not a device test

| # | Work | Owner / pointer | Needs |
|---|---|---|---|
| W1 | Cut the next candidate including `e23ee35d9` | `taption-release-version`, `RB-002` | Owner request; source freeze |
| W2 | Owner read of Korean public copy, incl. `help_tutorial_core.json` | `RB-004` | Owner |
| W3 | Enter Korean App Store description/keywords/subtitle (save only, no submission) | `ios/Reports/REL1116ALL/appstore_ko_draft.md` (subtitle 자막 만들고 편집하기) | Owner logs in to Chrome, says 완료 |
| W4 | Serve `https://bokkiyaw.com/finalier/` and `/privacy/`; `support@bokkiyaw.com` receives mail; App Store Connect name reads FINALiER | `PV-004`, drafts `ios/Reports/HLPTUT1106/web/` | Owner / hosting |
| W5 | App Store image/video refresh | `ASOGEN1115` | Paused until December 2026; check generation credits first |
| W6 | Decide when to measure timeline performance | — | Mac load average must be low; 50–100 makes timings meaningless |
| W7 | Deferred performance items, measured on Mac/simulator (`PRF1125B08`): autosave identity negligible; blob re-hash +250 ms/save at 350 MB (fixed, `BLB1125H02`; device timing not measured); queue checkpoint ~0.3–0.45 s/save (`QCP1125S03`: ~7 ms/item of path and proof checks in group publish; iPad measured ~690 ms/save at 50 items, ~14 ms/item; fixed in source `QUESAV1126` (owner chose B; simulator 15–18 ms/save), iPad rerun pending; device capture-after-publish `sourceChanged`: cause found in `CAP1126S01` (iOS data-protection xattr after folder rename bumps ctime), ctime-only retry fixed it: iPad 0/300; device-only `missingRequiredManifestReportsExactPath()` failure is pre-existing; fixed in source `MRMANI1126`, iPad rerun pending); smart-cut peak +0.5–0.7 GB on simulator (iPhone 11 Pro run stalled in fixture writing, no number; device measurement still needed); `detectLanguage` reorder gains nothing (prepared audio feeds VAD and recognition first) | `BUG-008` | Owner picks which to fix |
| W8 | Launch/lifecycle suspicions measured (`BUG6ME1126`): worker model and `deinit` tasks need no change; deferred E5RT purge (~0.4 s on the main thread once) now runs off the main thread, fixed in source, iPad timing pending; `localPlayheadFrame` deferred write: diagnostic added (`PLHPRB1126`), device stop+seek run pending | `BUG-006` | Owner picks |
| W9 | Run tests that could not run: `testModelStorageDeleteUnusedForcedFixture` passed on the simulator with the 8 s repository fixture (`MDLSTR1126`); still open: `BetaDeviceTestRunner` model-storage assertions (Test Console, touches real model folders) | `BUG-008` | iPad, `taption-device-handoff` |
| W11 | Optional: prune `FinalierProjectStore.publishQueues` | `BUG-008` | Negligible; only if touched anyway |
| W12 | Feature freeze: no new feature starts before the release blockers close | `ACTION_ITEMS.md` "Feature" | — |
| W15 | Speech engine menu (자동/Whisper/Deepgram, `STTENG1130`): source, policy, relay Worker and localization done. Open: app build + simulator run + the three new test files; relay deploy, `DEEPGRAM_API_KEY`, `FINALIER_AI_RELAY_BASE_URL`; App Attest verifier (`src/verify.js`) still fails closed; real 1-min/20-min Whisper-vs-Deepgram comparison; Help topic | `ios/Reports/STTENG1130/result.md` | Owner approval for deploy/secret/real calls; Mac/Xcode for build and measurement |
| W14 | Jamo typing effect (`JAM1125A01`, owner-approved exception to W12): engine, per-line apply/remove with Undo, preview, cumulative SRT and video export done in source; simulator 85/85 plus 920/922 pinned (2 failures unrelated: hardware-encoder source text; settings key contract fixed by moving storage to its own blob). Speed menu (4 presets, one per project) added. 375: speaker-popup and timeline-icon entry, green editor text, preview stays normal, split/merge keep it (106/106, 833/833). 378 (`TYPEFX1128`, owner-checked on the iPad): preview types again, instant green, timeline icon at every zoom, speed slider. Open: Help topic copy, close-restore payload | `ios/Reports/JAM1125A01/result.md` | Owner: Help wording; then iPad box below |
| W13 | Problem report now sends to PostHog (`BGXPOS1126`): change the App Store privacy label to "diagnostics collected, not linked" (crash, performance, other diagnostic data), align the public privacy page with Help slide 8, decide PostHog "Anonymize IPs" and the screen-recording guidance wording | `ios/Reports/BGXPOS1126/result.md`, `PV-004` | Owner |

## 2. Physical-device tests

Prepare once per session: install the candidate, read back version/build, take
the device lock/queue (`taption-device-handoff`), keep a screen recording and the
newest `TaptionLogs-*.txt`. Use the owner's long project and real speech media.

### 2A. iPad (first paid release is iPad-only)

**Release gate order: PV-006 → PV-001 → RB-003 → PV-003 → PV-004.**

- [ ] **PV-006 retained page and waveform cache.** Settled playback, rapid
  two-way touch and trackpad drag, pinch release, memory-pressure contraction on
  long media: no blank lane, stale raster, frame drift or resolution downgrade.
  Join `waveform_surface_state` with `materialization_window_resolve` by
  `retained_page_generation`; keep cold, memory-hit and disk-hit
  `waveform_loaded` rows with `cache_work_main_thread=false`. Also: nil Metal
  drawable replays once, a byte-limit-dropped buffer is re-prepared,
  backgrounding mid boundary drag or selection move cancels the preview.
  *(closes `RB-001`)*
- [ ] **PV-001 frame-exact editing pass.** Touch and trackpad drag, reversal,
  playback, pinch, subtitle move/trim, clip trim/split/move/delete, dissolve
  add/resize/remove, normal ↔ edit transitions, software and hardware keyboard,
  save/reopen with exact frames, clip order and subtitle timing; one commit on
  release.
- [ ] **WAVJMP1129 clip drag release.** Drag across the first clip's waveform
  and release over the clip (10×, slow and fast): the playhead stays where the
  drag left it and never jumps to the start. iPad UI test evidence in
  `ios/Reports/WAVJMP1129/`; this box is the owner's hand check.
- [ ] **PLAYRT1129 playback speed buttons.** While playing, the hare and
  tortoise buttons appear next to Play and disappear on pause; 0.5x, 1.5x and
  2x keep the voice pitch (listen); sliding sideways on the trackpad at 1.5x
  steps through 1.25–2x without moving the playhead; Play's long press still
  cycles the search mode. Evidence `ios/Reports/PLAYRT1129/`.
- [ ] **PLHPRB1126 deferred playhead write.** Play, then seek far by tapping
  the ruler or a clip (20×), and pause then jump by keyboard (20×); keep the
  recording and the log. No `timeline_deferred_playhead_write_reordered`
  closes BUG-006 item 4; events with a blank lane need a fix
  (`ios/Reports/PLHPRB1126/result.md`).
- [ ] **SOLGAP1127 whole-video "+"** (Debug 00.03.70 (376)). Load a video with
  no captions: the subtitle lane shows one gap with "+" just right of the
  playhead and the editor row "+" is bright; tap either → one caption from 0 to
  the end; Undo removes it (`ios/Reports/SOLGAP1127/result.md`).
- [ ] **LAYJMP1127 video size after edit mode** (next build after 376). In edit
  mode, resize the video, then return to main: the video fills the main player
  at once, with no edit-size picture or black margins, and the main split keeps
  its size (`ios/Reports/LAYJMP1127/result.md`).
- [ ] **KAO1125A01 kaomoji picker** (next build after 376). While typing a
  subtitle with the software keyboard, tap the smiley on the keyboard toolbar:
  the picker opens beside the toolbar and the keyboard and caret stay. Pick a
  category and a tag, tap a kaomoji: it goes in at the caret, the picker
  closes, typing continues in the same subtitle; Undo removes it. Also with
  the toolbar moved over the keyboard and near the top, in light and dark
  theme, and with VoiceOver (tags read, not glyphs). Export SRT and reimport:
  the kaomoji is unchanged (`ios/Reports/KAO1125A01/result.md`).
- [ ] **ART1125A01 text art** (next build with FEAT-030). While typing a
  subtitle, open the smiley picker, choose Text Art, filter by category and
  tag, tap an art: it goes in on its own lines with indentation. Check the
  player preview and a burned-in export keep the shape of all 26, also with
  speakers on and a long art in a landscape video. Save and
  reopen the project: spacing is unchanged. Save as SRT: the warning shows and
  reimport keeps the spacing (`ios/Reports/ART1125A01/result.md`).
- [ ] **SPKLAN1128 one speaker badge per visible line** (Debug 00.03.72 (378)).
  Split a subtitle and undo, or end a subtitle with a new line: its subtitle
  editor row shows one speaker badge per visible line, with no clipped second
  "--" badge; changing the speaker still changes that line
  (`ios/Reports/SPKLAN1128/result.md`).
- [ ] **JAM1125A01 jamo typing effect** (Debug 00.03.72 (378) on the iPad).
  Owner checked on 2026-11-28 (`TYPEFX1128`): 넣기/빼기 turns the row green at
  once, the timeline block shows the typewriter icon (also zoomed out), the
  preview types the line, and the speed is a slider with 빼기 bottom-left and
  취소 bottom-right. Still open: Undo restores a speed change. Split the line: both halves stay green.
  Save/reopen keeps it; export SRT (ㅍ→표→푷… cumulative) and burned video; the
  project's own SRT stays one cue per line (`ios/Reports/JAM1125A01/result.md`).
- [ ] **KBF1127A01 floating keyboard toolbar** (build with the keyboard-edge
  fix). Automated on iPad 2026-11-29: hold-drag without typing, stop above the
  keyboard, bottom-right clamp, relaunch restore and snap back passed. Left, by
  hand: rotate and hide/show the keyboard → still above it; floating keyboard;
  open the smiley picker with the toolbar at the keyboard edge → panel fully
  visible; playback disables it; VoiceOver reads the move hint and offers the
  return-to-original action; drag feel
  (`ios/Reports/KBF1127A01/result.md`).
- [ ] **REVFIX1128 save-path fixes** (next build after 378). Type in subtitle
  editing mode, background the app, force quit, reopen: the text is there.
  Edit, background before any save lands, force quit, reopen: the edit is
  restored. Run the Noise Filter, open Media Manager, save, reopen: the
  filtered audio is still there. A subtitle row's marker flag changes colour
  when a memo is saved. A typing-effect SRT shows one line at a time in a
  player (`ios/Reports/REVFIX1128/result.md`).
- [ ] **BUG-008 playhead handle scrub.** Scrub the playhead handle while the view
  rebuilds (rotate, popup open/close, selection change): scrub must not end early;
  repeat with the cancel scenarios. Also the ruler marker after an interrupted
  drag stays selectable (`TimelineHandleGestureInterruptionPolicy`).
- [ ] **RB-003 `.finalier` durability.** Kill during publish passed 8/8 and the
  forced low-storage preflight passed on the Debug test host
  (`ios/Reports/PKG015F504/result.md`). Still open:
  - a real ENOSPC write;
  - an iCloud conflict (two devices);
  - a protected external bookmark that relinks after the volume returns;
  - the capture-order publish queue (`REVPERF117`): rapid edits, then
    force-quit; reopening shows the last edit;
  - a rerun of the kill cycles on the candidate build.
- [ ] **PV-003 export and handoff.** Reopen, then validate video, subtitle and
  FCPXML: first/middle/last caption text and timing, linked media, clip order,
  in/out. Include a background burned export: start, background the app, return;
  unsaved result offered for save or delete when a new export starts
  (`BackgroundBurnedExportJobStore`, unreadable manifest must not delete the job).
  The "Completed 100%" chip leaves the top bar once the video is in Photos or its
  detail sheet is closed (`BGXPOS1126`).
- [ ] **BGXPOS1126 problem report Send.** Settings → Report → consent → Send on
  the iPad; the `bug_report_submitted` event with the shown report ID is read
  back in PostHog; Upload is absent; airplane mode shows the failure alert.
  On a Debug build (not a candidate), 2026-11-26: Send, the PostHog readback
  and Upload absent are observed. Still open: the failure alert and the
  candidate rerun.
- [ ] **Small model, pinned (00.03.65–66).** In-app Whisper Small download at the
  pinned revision `0f63a780…`: size 486,487,465 bytes, checksum
  `63f6b65d…96eb`, free-space check with 256 MB headroom; then delete and
  re-download; a drifted local copy is not reused. Log the install readback.
- [ ] **PV-002 VAD-to-final-boundary timing.** Auto Caption on real speech; keep
  log and subtitle artifact; single pipeline, no second pass after publish;
  `boundary_dl`/`actual_neural_inference=true` with model version and SHA; one
  invalid-model run records `midpoint_50_50`.
- [ ] **PV-005 sealed cut analysis v1.1.** 4K iPad media: accuracy, elapsed
  time, thermal, memory, cancellation, progressive-split order, false positives;
  loaded runtime tag and decoded/candidate/verified/rejected counts; a higher
  level never loses a lower level's detections.
- [ ] **PV-009 side-by-side cut-analysis units.** Full 30-minute run
  (`P1_p9_wide4`) for wall time, cut identity, heat, peak memory. Memory
  thresholds stay provisional until this figure exists. Commands:
  `ios/Reports/CUTGAP1112/result.md`.
- [ ] **PV-008 edits during a cut analysis.** Cancel after an edit; trim and
  reorder during the run; redo after the undos; a timeline that already had
  hidden clips. Then decide the two open behaviors listed in `ACTION_ITEMS.md`.
- [ ] **PV-007 Clip Reorder.** Slow/fast swipes from selected and unselected
  thumbnails and subtitle columns, 0.5 s lift and red border, seek tracking,
  reversal, first/last bounds, edge auto-scroll, no blank thumbnails, 213-clip
  responsiveness; playback widget hidden for the whole mode; Reset states.
- [ ] **PV-010 hidden-clip restore (`FEAT-027`).** Restore chip with VoiceOver
  and Switch Control; one body pass with ~1,000 captions and one hidden clip;
  round trip with BOKKI Editor (hide → save → reopen → undo).
- [ ] **BUG-007 keyboard after Hide.** Run
  `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` on the owner's
  iPad with the pencil; confirm whether editing really ends.
- [ ] **BUG-003 video-info diagnostics.** Compare visible rows with the single
  `video_info_metadata_reconciled` event; dismiss during a read.
- [ ] **BUG-004 unified Learning popup.** Geometry, rotation, scroll to last
  row, footer clearance, keyboard/safe area vs Settings.
- [ ] **BUG-002 similar-speaker A/B.** Built-in vs FluidAudio on the same
  two-similar-voice media with labeled sidecar; each log proves the engine.
- [ ] **FEAT-002H Help tutorial (iPad).** First start and every chapter in light
  theme, VoiceOver, nine shortcut steps with a physical keyboard, step-2 gesture
  rerun.
- [ ] **FEAT-001 theme/chrome.** Owner visual review on the device.
- [ ] **Smart cut audio (00.03.65).** Export a smart-cut video with a source
  that has more than 2 audio channels; audio present, same duration.
- [ ] **FEAT-009 / 012 / 014 / 017 / 022 proofs.** External SSD and Photos
  relink; Mail/share of diagnostics; preset messages under VoiceOver; offline
  review package; avatar-pack import/reopen/export/memory/accessibility.
- [ ] **COL003F295.** Frame correspondence of the owner's 21 LRF/MP4 pairs;
  final-video return from LumaFusion/Final Cut.

### 2B. iPhone (not in the first paid release; do before iPhone ships)

- [ ] **FEAT-002 iPhone editor.** First pencil tap keeps the keyboard, key
  column, top bar, tool dock, bottom sheets, landscape, VoiceOver, popups.
- [ ] **BUG-004** on one iPhone and one iPad side by side.
- [ ] **PV-003** burned-subtitle lane on iPhone hardware.
- [ ] **PV-005** on iPhone media; 6 GB or smaller iPhone memory for `PV-009`.
- [ ] Re-point the four iPhone-era audit scripts and price to US$19.99 when
  iPhone ships (`RB-002`).

### 2C. Distribution (after 2A is green on one candidate)

- [ ] **PV-004** archive/TestFlight processing, metadata, screenshots (candidate
  with the bundled sample only), review notes, price US$14.99, privacy
  declarations. TestFlight internal group visibility is still unchecked.
- [ ] Review submission: only on the owner's explicit word.

## 3. Evidence checklist per run

Exact SHA and dirty state · device ID/model/OS · version and build readback ·
selector and xcresult counts (match every requested selector) · log path ·
recording path · observed behavior, with automation and owner-finger evidence
kept apart. Report each surface separately.
