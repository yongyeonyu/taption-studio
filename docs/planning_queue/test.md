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
- Candidate state 2026-11-30: `AppVersion.current` is 00.03.75 (381), cut in
  `b2103b90a` and not uploaded; the last TestFlight build is 00.03.73 (379).
  The iPad carries Debug 00.03.75 (381) and the `Taption Tests` host built
  from `22867e344`. 2026-12-01: FINALiER on the iPad is now the Debug unit
  test host built from `327bd125f` plus the working tree (`MRMANI1126`); the
  owner's data is backed up at `/Volumes/TaptionScratch2/FINBAK1201`.
  Later the same day: Debug `-O` 00.03.77 (383) from the cut source
  (`FREREL1201`), so STRIPE1201 and the free-launch Help copy can be checked
  by hand. 383 is also on TestFlight (VALID). 384 (same app source,
  App Store eligible) is on TestFlight and attached to the 00.03.77 version.
- The iPad is wired. XCUITest on it needs the owner to enter the passcode on
  the "Enable UI Automation" sheet once per pairing (`IPDGAT1130`). Unit
  tests on the device load only inside FINALiER itself, so they need a backup
  of the owner's data and the owner's approval first.

## 1. Work that is not a device test

| # | Work | Owner / pointer | Needs |
|---|---|---|---|
| W1 | Upload the next candidate: full unit suite to the end and the Release stack gate on the final tree, then TestFlight | `RB-002`, `taption-release-version` | Owner request |
| W2 | See the Korean copy on the installed candidate | `RB-004` | Owner |
| W3 | Enter Korean App Store description/keywords/subtitle (save only, no submission) | `RB-002`, `ios/Reports/REL1116ALL/appstore_ko_draft.md` | Owner logs in to Chrome, says 완료 |
| W4 | Serve `https://bokkiyaw.com/finalier/` and `/privacy/`; `support@bokkiyaw.com` receives mail; App Store Connect name reads FINALiER | `PV-004` | Owner / hosting |
| W5 | App Store image/video refresh | `PV-004`, `ASOGEN1115` | December 2026; check generation credits first |
| W6 | Decide when to measure timeline performance | — | Mac load average must be low; 50–100 makes timings meaningless |
| W7 | Privacy label "diagnostics collected, not linked", privacy page, PostHog "Anonymize IPs", screen-recording wording | `PV-004`, `BGXPOS1126` | Owner |
| W8 | Rename the legacy `Taption…` names of exported diagnostics files, or keep them | `PV-004`, `DEVTRI1129` | Owner choice |
| W9 | Relay deploy inputs: Apple root certificate, Team ID, bundle ID, environment, validation categories; approval for D1, secrets (including `CHALLENGE_SECRET`) and deploy | `FEAT-031`, `BUG-009`, `RELAY1130` | Owner |
| W10 | BYOA: real Claude key check, iCloud Keychain sync on two devices, review notes, privacy answers and Help for the batch that opens the AI tab | `FEAT-028` | Owner (key entry is the owner's) |
| W12 | Decide the default Pencil zigzag action | `FEAT-031`, `ZIGZAG1130` | Owner choice |
| W13 | Jamo typing effect: Help topic copy, close-restore payload | `JAM1125A01` | Owner: Help wording |
| W14 | Remove the merged worktrees and branches | `ACTION_ITEMS.md` "Housekeeping" | Owner request |
| W15 | Feature freeze: no new feature starts before the release blockers close | `ACTION_ITEMS.md` "Feature" | — |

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
Boxes from QUEPRJ1129 to BGXPOS1126 below are the hand checks of `PV-011`.

- [ ] **QUEPRJ1129 group queue panel** (Debug 00.03.75 (381)). With a group
  queue that has items, open another project: the queue list is not in the
  trackpad widget and 자막 생성 runs on the open project. Reopen the group:
  the list is back. Evidence `ios/Reports/QUEPRJ1129/`.
- [ ] **PLYSTT1129 play after recognition** (Debug 00.03.75 (381)). Run 자막
  생성 on a clip, then press play. If the video does not move, leave the app
  as it is and report: the log's `play_progress_check` names the cause.
  Cause not found yet (`BUG-010`, `ios/Reports/PLYSTT1129/result.md`).
- [ ] **SEGEDT1130 subtitles and silence** (Debug 00.03.75 (381)). After 자막
  생성: drag a subtitle's end into the silence after it and its start into the
  silence before it; merge two subtitles that have silence between them and
  undo; type a later end time in the time popup. The silence gives way each
  time and no "타이밍이 겹칩니다" appears. Evidence
  `ios/Reports/SEGEDT1130/result.md`.
- [ ] **SILSHR1130 silence arrows** (Debug 00.03.75 (381)). Drag a silence
  segment's arrow inward at both ends: only the silence shrinks, the
  neighbouring subtitle stays, and a new silence fills the gap; Undo restores
  it (`ios/Reports/SILSHR1130/result.md`).
- [ ] **PROPTS1130 short subtitles and grouped moves.** Shrink or move the
  end of a subtitle shorter than 0.1 s: no overlap with its neighbour. On a
  59.94 fps video, change a subtitle's length: no overlap warning. After 자막
  생성, long-press several subtitles and move them together: no overlap with
  silence and no "타이밍이 겹칩니다" (`ios/Reports/PROPTS1130/result.md`).
- [ ] **AUTORN1130 popups over the video.** With a video on the editing
  screen, open the project list, the export sheet, the media relink sheet and
  the chapter memo over the video: buttons respond and the video does not
  play or pause (`ios/Reports/AUTORN1130/result.md`).
- [ ] **AIASST1128 Fillers and Silences popup.** Project menu → popup: the
  candidates appear, a drag across the strip selects what it covers, one cut
  is one Undo step (`ios/Reports/AIASST1128/result.md`).
- [ ] **STRIPE1201 candidate stripes.** In the same popup, close it without
  cutting: red stripes stay on the waveform over the selected cuts, scroll
  and zoom with it, vanish after any timeline edit, and reopening the popup
  replaces them (`ios/Reports/STRIPE1201/result.md`).
- [ ] **WAVJMP1129 clip drag release.** Drag across the first clip's waveform
  and release over the clip (10×, slow and fast): the playhead stays where the
  drag left it and never jumps to the start. iPad UI test evidence in
  `ios/Reports/WAVJMP1129/`; this box is the owner's hand check. The UI test
  passed again on the iPad on 2026-11-30 after its harness fix (IPDGAT1130
  Run 4, `wavjmpc`).
- [ ] **SPLFST1130 launch logo.** Cold-start FINALiER: the logo passes in a
  blink (about 0.035 s) and Home appears without the old 3.5 s wait
  (`ios/Reports/SPLFST1130/result.md`).
- [ ] **PLAYRT1129 playback speed buttons.** While playing, the hare and
  tortoise buttons appear next to Play and disappear on pause; 0.5x, 1.5x and
  2x keep the voice pitch (listen); sliding sideways on the trackpad at 1.5x
  steps through 1.25–2x without moving the playhead; Play's long press still
  cycles the search mode. Evidence `ios/Reports/PLAYRT1129/`; automated part
  passed again on iPad 2026-11-30 at `22867e344` (IPDGAT1130 Run 3).
- [ ] **PLHPRB1126 deferred playhead write.** Play, then seek far by tapping
  the ruler or a clip (20×), and pause then jump by keyboard (20×); keep the
  recording and the log. No `timeline_deferred_playhead_write_reordered`
  closes BUG-006 item 4; events with a blank lane need a fix
  (`ios/Reports/PLHPRB1126/result.md`). 2026-12-01 UI test `plhprb2`: 20
  Play → far canvas seeks (stop plus seek each), 0 events, all on target.
  Left: the ruler/clip tap and the keyboard jump after pause.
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
  fix). Automated on iPad 2026-11-29 and again 2026-11-30 at `22867e344`
  (IPDGAT1130 Run 3): hold-drag without typing, stop above the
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
- [ ] **BUG-006 device timings.** First launch after Clear cache
  (`BUG6ME1126`), and the `BetaDeviceTestRunner` model-storage assertions in
  the Test Console (touches real model folders).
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
- [ ] **BUG-007 keyboard after Hide.** The automated iPad run passed on
  2026-11-30 (`ios/Reports/IPDGAT1130/result.md` Run 3). Left: with the
  Pencil, tap Hide while editing a subtitle and confirm the keyboard comes
  back on the next edit.
- [ ] **VADCAN1128 cancelled analysis.** Start a speech analysis, edit the
  timeline, cancel: the old result must not apply after the edit and the
  progress indicator stays until the run ends.
- [ ] **FEAT-028 connection section.** On a Debug build with
  `-FinalierExternalAIConnectionPreview`: the Providers section shows, the
  per-project switch is off by default; the key is entered by the owner
  (`ios/Reports/BYOA1130P1/result.md`).
- [ ] **ZIGZAG1130 Pencil strokes.** After the capture view exists: vertical
  cut and zigzag thresholds with a real Pencil, no false zigzag.
- [ ] **Unit tests on the device** (`IPDGAT1130`). Needs a backup of the
  owner's FINALiER data and approval: the unit tests load only inside
  FINALiER, so a Debug build is installed over it.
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
  relink, and the two relink refusal messages (`MEDFIX1128`); share of
  diagnostics; preset messages under VoiceOver; offline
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
