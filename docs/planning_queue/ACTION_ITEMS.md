# ACTION_ITEMS

The only planning file (owner, 2026-12-01). It holds durable unfinished work,
a few lines per item with a pointer, and ends with the owner's checklist of
remaining work and physical-device tests. Contracts live in
`docs/product_behavior/` and `docs/project_reference/boundaries/`; run evidence
lives in `ios/Reports/<ID>/result.md`; procedures live in the repository
skills. When an outcome is complete and proved, delete its line in the same
patch that records the proof. Git keeps the history
(`git log -- docs/planning_queue/ACTION_ITEMS.md`; the 2026-12-10 and
2026-12-14 consolidations removed completed narratives).

"In source" means the code and its focused tests are in `main`. It never
closes a physical gate. **AGENT** = an agent can do and prove it alone.
**OWNER** = only 대표님 can do or decide it; prepare everything, then ask as
multiple choice. **HANDS** = needs a finger, Pencil, eye or ear on the device.

## Current state (2026-12-27)

- **On sale:** 00.03.79 (387), iPad-only, paid upfront (read 2026-12-04:
  KR 22,000원, US$14.99), no in-app purchase. App Store version rechecked
  2026-12-27 (`ASCPRV1227`).
- **Submitted:** 00.04.15 (424), manual release. Two iPad previews per
  localization and 18 release texts verified (`NEWREL1227`).
- **TestFlight only, none submitted for review:** 00.03.80 (388), 00.03.81
  (389, 2026-12-10), 00.03.82 (390, 2026-12-11), 00.03.85 (393,
  2026-12-14, PR #99 `8ef4f904d`), 00.03.92 (400, 2026-12-20), 00.03.92
  (401, 2026-12-21), 00.03.93 (402, 2026-12-23, `7af2a299b`), 00.03.94
  (403, 2026-12-24, `04381c696`), and **00.03.95 (404, 2026-12-25,
  `dead3cf09`)**, each VALID/VALID (`ios/Reports/TestFlight/<version>-<build>.json`).
  00.03.95 (404) recorded `buildStatus: VALID`, `importStatus: VALID`,
  `deliveryID: ff8632e6-702a-4281-8695-b697c3df716c` (recorded in `942813ea6`).
  None of these builds was submitted for App Review.
- **Last physical-device read:** `FINALiER (com.taption.studio)` on iPad Pro
  was over-installed and read back at `00.04.15 (424)` on 2026-12-27
  (Release archive re-signed for development, `22bf6460b`, 973 Documents
  paths and sizes unchanged at install, `ios/Reports/PAD424QA01/result.md`). On 2026-12-22,
  `Taption Tests (com.taption.studio.tests)` `00.03.93 (402)` was installed
  and read back on iPhone 18 Pro Max (`00008160-000E195A1140000A`,
  `ios/Reports/IPH18D1222/result.md`).
- **Current main version:** read `AppVersion.current` and the matching active
  note in `docs/release_notes/` for the candidate and its gates.
  Since 404 it lands `ARWNAV1225`, `EXPCRS1225`/`EXPDISK1226`/`EXPBGC1226`,
  `RIPTRM1226`, `PERF20X1226`, `CLPDEL1226`, `DEVBUG1226`, `EXTSUB1226`,
  `EDTDWN1226`, `STTSYN1226`, `MKRLST1226`, `HWDOCK1226`, `EMOHW1226`,
  `TRNSRT1226`, `CHPBLK1226`, `HWSFX1226` and `ENDGAP1226`.
- **XCUITest runs on the owner's iPad** once the passcode was entered
  (2026-12-14, `ios/Reports/DEVALL1213/result.md`). **No physical gate below
  has closed**; the owner's hand pass (checklist 2A) has not started.
- **Git:** every branch is merged into `main` and the merged branches were
  deleted (2026-12-14). Open PRs: none.

## Resume prompt for the next AI

Paste this to start a new chat (owner, 2026-12-14). It points at this file
and the resume skill instead of repeating them.

```text
FINALiER(Taption) 개발을 이어서 해줘. 이어가기 프로토콜 실행.
1. AGENTS.md를 읽고 `taption-resume-work` 스킬대로 git 상태, HEAD, AppVersion.current를 확인해.
2. docs/planning_queue/ACTION_ITEMS.md의 "Current state", "Open owner decisions",
   "Development plan by phase"를 읽고, 지금 단계에서 AGENT가 혼자 끝낼 수 있는 첫 항목을 골라.
   대표님 지시가 없으면 Phase 1–2의 에이전트 자동화 항목(또는 대표님께 열린 결정 항목 확인)부터.
3. 항목마다 ios/Reports/<ID>/result.md를 만들고, 행동 테스트 + 수정 끈 상태 실패 증명까지 해.
4. 실기기·업로드·App Store Connect·커밋/푸시/머지는 대표님 말씀이 있을 때만.
   공용 iPad/iPhone은 쓰기 전에 대표님께 먼저 알려.
5. 끝나면 ACTION_ITEMS.md에서 끝난 줄을 지우고, 결과·증거·남은 것을 한국어로 보고해.
```

## Open owner decisions

Ask each as multiple choice, recommendation first. Remove a row when the
owner answers and the answer is written into its item. (Owner resolved `D1`–`D3`,
`D5`–`D7`, `D9`–`D13` on 2026-12-21; recorded in `ios/Reports/OVRN1221A1/result.md`
and in each item below.)

| # | Decision | Recommendation | Item |
|---|---|---|---|
| D8 | Layers stage 3 (sound lanes): free or Pro? | Ask when stage 2 is done (confirmed 2026-12-21) | `LAYDRG1205` |

## How to work an item

1. `git status --short --branch`. Files you did not change belong to other
   sessions; leave them alone.
2. Read the item and its report (`ios/Reports/<ID>/result.md`).
3. Open the matching `CODEMAP.md` row; edit only its owner files and tests.
4. Pick a ten-character ID; create `ios/Reports/<ID>/result.md` with Cause,
   Solution, Acceptance criteria, Evidence, Remaining gates.
5. Write the behavior test; run it once with the fix disabled (it must fail),
   then with the fix.
6. Build and test under `ios/Scripts/build_lock.sh`, output on the external
   volume (skill `taption-validate-change`, "Build safely").
7. Check that every requested selector is in the xcresult. "0 tests ran" is
   not a pass.
8. Record numbers and paths in `result.md`; update the item here.
9. `PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py`
   and `git diff --check`. Report in Korean: result, evidence, what remains.

Stop and ask the owner before anything that leaves the Mac (commit, push,
merge, upload, App Store Connect, relay deploy, a paid provider call),
anything in the owner's name (labels, price, contacts, keys, the passcode),
and anything that touches the owner's app or data on a device.

### What past runs taught

- **A busy Mac lies about speed.** Load average 50–200 makes builds 4× slower
  and timings meaningless; run timing tests alone and write the load beside
  every number.
- **The simulator hides device crashes** (8 MB vs 1 MB main stack). Run
  `check_release_stack.sh` on the final tree before any upload, with its own
  `TAPTION_STACK_GATE_DERIVED_DATA` and an iPad `TAPTION_STACK_GATE_SIMULATOR`.
- **A TestFlight build is not automatically an App Store build** (383, 409).
  Read eligibility after upload (`TESTFLIGHT_PIPELINE.md`).
- **UI tests on a device need the passcode once per pairing.** "Timed out
  while enabling automation mode" means nothing ran: report and stop.
- **Unit tests load only inside the real app** (`com.taption.studio`); on a
  device they replace the owner's app and need a backup and a yes. UI tests use
  `com.taption.studio.tests`.
- **XCUITest typing counts as a hardware keyboard.** Tests that need the
  software keyboard (kaomoji typed search, close-clears) need a finger.
- **iPhone hides the filename label after 3 s.** For staged DEBUG runs,
  `assertStagedMediaIsLoaded` checks the loaded asset via
  `status.fixture.loaded_media`. Verify the device fixture before trusting
  iPhone UI runs (`CVRHLD1205`, `PATH1229A1`).
- **A red UI test is often the test.** Read the failure line and screenshot;
  say "harness" or "product".
- **Big files do not copy to the device.** Keep each test file to a few GB.
- **Never `git add .`.** Stage your own paths by name.
- **Never fix a compile error by changing dependencies.**
- **A first claim can be wrong.** Re-read the current source before writing a
  finding down, and say plainly when it was wrong (`CVRHLD1205` tap-loss
  cause, 2026-12-10).

## Development plan by phase

Do a phase's steps top to bottom; stop at OWNER.

### Phase 1 — Prove the shipped app and cut the next candidate

**Start when:** now. **Feature freeze (`D1`, owner 2026-12-21):** new features
stay frozen until the 2A gate order passes on the next candidate. **Items:**
checklist 2A gate order, `PV-004`, `W1`, `FNR1207A01` (owner 2026-12-21, `D3`:
include Cartesia beta in the next candidate after one live call, then apply the
label/review-note/`AppStoreProductPageCopy` changes).

1. AGENT: read `/tmp/device-queue.md`; add your line; close it when done.
2. AGENT: automated pre-pass in the `Taption Tests` host
   (`ios/Reports/IPDXCU1201/run.sh`; 40–90 min on a busy Mac). Classify every
   failure as harness or product; open a `BUG-` item for a product fault.
3. HANDS: 2A in gate order on 392 (install it first) with the owner's
   long project and real speech; keep a recording and the newest
   `FINALiERLogs-*.txt` per box.
4. AGENT, after each owner session: pull the log, write the result under the
   box's ID, remove the box only when log and observation agree.
5. Next candidate (`W1`): freeze writers → `validate_version.sh` → full unit
   suite → `check_release_stack.sh` → cut (`taption-release-version`) →
   `build_testflight.sh --authorized` (owner's word) → read eligibility. The
   privacy label must first include PostHog analytics and, if `D3` says so,
   Cartesia (`PV-004`).

**Done when:** every 2A gate-order box is removed with evidence, or the owner
accepts a named gap in its item.

### Phase 2 — Close the open bugs and device follow-ups

**Start when:** Phase 1 gate order is done. **Items:** `BUG-*`, `PV-002`,
`PV-005`, `PV-008`–`PV-011`, "In source, open gates only".

For each: write the single observation that closes it; look for an existing
`testPhysical…` test (`grep -rn "func testPhysical" ios/TaptionUITests`);
add one if the observation is a log row; otherwise put it on the owner's list.
Order: `BUG-010` and `BUG-006` (they lose the user's place), `BUG-014`,
`BUG-015`, `BUG-016`, then `PV-002`/`PV-003` (what the user exports), then
by surface use.

### Phase 3 — AI update (relay, BYOA, local correction)

**Start when:** the owner lifts the Phase 1 feature freeze. **Owner decisions
(2026-12-21):** keep paid upfront with no IAP until the relay is ready (`D2`);
open the Release AI tab in Phase 3 with Help, privacy answers and Korean copy
(`D11`); keep the Claude key card in `API Keys` only (`D12`); default Pencil
zigzag action selects filler/silence candidates only (`D7`). **Items:**
`FEAT-031`, `FEAT-028`, `FEAT-037`, `BUG-009`, `W9`, `W10`.

1. AGENT, on-device only: Scribble candidate chips from the proofreading
   runtime (`ContextCorrectionProposal`); accept = one undo step — **in source**
   (`SCRCHP1215`; physical Pencil Scribble check in 2A).
2. AGENT: Pencil zigzag capture view (`ZIGZAG1130`) behind a setting; register
   the owner in `FEATURE_BOUNDARIES.md` and `CODEMAP.md` first — **in source**
   (`ZIGZAG1215`, default-off `PencilZigzagSettingStore`, wired to
   `SpeechCleanupStrip`; owner 2026-12-21 `D7`: default action = select
   candidates only, user confirms cut; physical Pencil threshold check in 2A).
3. OWNER `W9` → AGENT: `wrangler dev`, real D1 migration, `node --test` in
   `tools/finalier-ai-relay/`, one physical App Attest round trip.
4. AGENT: relay transport as the second `ExternalAITransport` (the only file
   naming the host), consent and result stores; reuse `AIAssistCallGate`,
   `AIAssistResponseCache`, `AIAssistFailurePolicy`.
5. AGENT: provider retention terms and prices from primary pages, dated.
6. OWNER `W10`, then settle the `BUG-009` model-id check.
7. Help, privacy answers, review notes and authored Korean copy land in the
   batch that opens the AI tab.

Every AI result is a proposal on a revisioned snapshot, accepted by the user,
applied as one undo step; a stale snapshot is refused.

### Phase 4 — Foundations

**Start when:** Phase 3 has shipped, or the owner reorders. **Items:**
`FEAT-013` (first: one feature's state per wave out of `ContentViewModel`,
behavior unchanged, re-point `sourceText(` pins, stack gate each wave),
`FEAT-005`, `FEAT-006`, `FEAT-007`, `FEAT-024`, `FEAT-016`, `PERF-001`.

### Phase 5 — Personalization and later external-AI phases

**Items:** `FEAT-032` (stages 0–1 in source; later stages need the owner's
word), `FEAT-028` Phases 4–6, `FEAT-015`.

### Phase 6 — More devices

**Start when:** the owner schedules it. **Items:** `FEAT-035` (Mac Catalyst,
iPhone, iPhone Duo; one purchase), `FEAT-002`, `BUG-004`, checklist 2B.

### Phase 7 — New capabilities

**Start when:** Phases 4 and 6 are done. Caption motion (`FEAT-008` →
`FEAT-023` → `FEAT-020` → `FEAT-021`), export and handoff (`FEAT-010` →
`FEAT-003` → `FEAT-004` → `FEAT-018`), audio and voice (`EXP-002` →
`FEAT-011` → `FEAT-025` → `FEAT-026`), then `EXP-001`, `EXP-003`, `EXP-004`.
`FEAT-036` starts only on the owner's separate word. Each starts with a design
record in `docs/product_behavior/` and owners in `FEATURE_BOUNDARIES.md`; data
model and save/reopen first, preview second, export third; code, weight and
output licences proved separately.

## Bridge directives (`pickle-bridge/inbox/`)

A directive moves to `done/` with a `## 클로드 코드 회신` section when finished
(`pickle-bridge/README.md`). "After the owner's approval" steps are read, not
executed.

| ID | Goal | State | Left | Item |
|---|---|---|---|---|
| `PERS1201A01` | Personalization pipeline (base model + per-user LoRA) | Stages 0–1 in source (PRs 45–49), feature off; interim reply 2026-12-08 | Stage 2+; owner's word for relay, GPU/credits, real pairs, collection on, review; base-model swap in `Ai-Subtitle-Studio` (other repo) | `FEAT-032` |
| `FNR1207A01` | Cartesia Ink cloud recognition, opt-in, user key | Engine and Settings/run wiring in source, mock tests; interim replies | One live call (owner), UI test of section and prompt, device run, `D3` | `BUG-002`, `D3` |
| `FNR1206A01` | WhisperX gap on device | Stage table confirmed from source (interim) | Device A/B with hand-timed reference (tell the owner before using a device), then §4-3 decision and final reply | `BUG-002` |
| `PHG1208A01` | PostHog usage SDK, key out of source | In source with the Settings switch (PR #41); interim replies | Device arrival check, edit events not wired, owner's label/notes/privacy page | `PV-004` |
| `ELB1209A01` | ElevenLabs Scribe as a second cloud STT provider on the Cartesia path | In source (PRs #67, #68), a row of the Auto Caption model list (`STTUNI1213`); no reply written yet | One live call after the owner's key and approval, device run, then the reply and move to `done/` | `FEAT-038` |

## Release blocker

### RB-001 — Timeline and waveform synchronization

- Source done. Open: the physical motion proof in `PV-006`.

### RB-002 — Release discipline for the next candidate

- Paid upfront, all features, no IAP; `isPaidUpfrontApp` stays `true`.
  App target iPad-only (`TARGETED_DEVICE_FAMILY = 2`); the `Taption Tests`
  host keeps `"1,2"`. The four iPhone-era audit scripts
  (`audit_device_surface_release_scope.py`,
  `audit_paid_public_release_surface.py`,
  `write_app_store_text_submission_packet.py`,
  `write_app_store_support_page_artifact.py`) still expect "iPad and iPhone"
  and change only when iPhone ships (`FEAT-035`: one purchase, price
  unchanged).
- Every piece of evidence names one candidate revision
  (`VALIDATION.md` "Stable public candidate gate", `VERSIONING.md`).

### RB-003 — `.finalier` package durability on a device

- Source done; iPad 2026-11-25 (`PKG015F504`): 8/8 kills during publish
  reopened at the last generation, the low-storage preflight refused.
- Owner 2026-12-21 (`D5`): accept the Debug-host kill/preflight run; only a
  real ENOSPC write remains open.

### RB-004 — Korean public copy on the installed candidate

- Every Korean entry is authored and the owner's fixes are in `main`
  (`KORRD1126A`). Open: see the copy on the installed candidate, then a
  same-candidate zero-missing report (`W2`).

## Physical verification

Each needs the installed candidate, representative media and a current
log or recording. Procedure: `taption-device-handoff`.

### PV-001 — Frame-exact editing pass

- Owner's long project: touch and trackpad drag, reversal, playback, pinch,
  subtitle move/trim, clip trim/split/move/delete, dissolve add/resize/remove,
  normal ↔ edit, software and hardware keyboard, save/reopen with exact
  frames, clip order and subtitle timing; one document/undo/save commit on
  release. Automated parts pass (IPDXCU1201 basic7/8, night1); the hand pass
  is open.

### PV-002 — VAD-to-final-boundary timing

- Auto Caption on real speech; keep log and subtitle artifact; the single
  pipeline in `boundaries/speech-analysis.md`, no second pass after publish;
  cue joins on the verified model frame, else the 50:50 VAD-gap midpoint.
- A neural claim needs `boundary_dl`/`value`, `actual_neural_inference=true`,
  model version and artifact SHA; one invalid-model run records
  `midpoint_50_50`.

### PV-003 — Export and professional-editor handoff

- Reopen, then validate video, subtitle and FCPXML: first/middle/last caption
  text and timing, linked media, clip order, in/out. Recheck after
  `CANVENC1201`.
- Never seen on a device: portrait and variable-frame-rate export, a pause
  while saving to Photos, the unsaved background result offered for save or
  delete when a new export starts (`BackgroundBurnedExportJobStore`; an
  unreadable manifest must not delete the job), the "Completed 100%" chip
  leaving the top bar (`BGXPOS1126`). Native LumaFusion stays unclaimed
  (`FEAT-003`).

### PV-004 — Distribution and account closeout

- OWNER: `https://bokkiyaw.com/finalier/` and `/finalier/privacy/` served
  (404 on 2026-12-04; drafts `ios/Reports/HLPTUT1106/web/`) and
  `support@bokkiyaw.com` receiving mail, before the `github.io` pages retire
  (`W4`).
- OWNER: privacy label and page for the next candidate (`W7`): problem
  reports to PostHog ("diagnostics, not linked"), PostHog analytics
  ("Product Interaction — analytics, not linked"; drafts
  `ios/Reports/PHG1208A01/asc-changes.md`), Cartesia if `D3`
  (`ios/Reports/FNR1207A01/asc-changes.md`), PostHog "Anonymize IPs".
- OWNER: every release checkout needs `ios/Config/PostHog.local.xcconfig`
  with the key (git-ignored); without it analytics stay off and problem
  reports cannot be sent. `testflight_preflight.sh` and
  `archive_testflight.sh` stop when it is missing.
- DEVICE (`PHG1208A01`): one run with the key: `app_open` once, three
  `screen_view`, one export with `feature_used` and `perf`, one problem
  report; nothing sent with the switch off; no file or project name in
  PostHog.
- App Store media (`W5`). Check generation credits before resuming the
  separate image work (`ASOGEN1115`, `BEZELS1208`). See 2B and 2C for
  the remaining app preview checks (`ASCPRV1227`).

### PV-005 — Sealed cut analysis v1.1 on real footage

- 4K iPad media: same-revision accuracy, elapsed time, thermal, memory,
  cancellation, progressive-split order, false positives; runtime tag and
  decoded/candidate/verified/rejected counts; a higher level never loses a
  lower level's detections (`CUT_ANALYSIS_LEVEL_CONTRACT.md`).

### PV-006 — Retained pages and waveform cache on iPad

- Settled playback, rapid two-way touch and trackpad drag, pinch release,
  memory-pressure contraction on long media: no blank lane, stale raster,
  frame drift or resolution downgrade. Join `waveform_surface_state` and
  `materialization_window_resolve` by `retained_page_generation`; keep cold,
  memory-hit and disk-hit `waveform_loaded` rows with
  `cache_work_main_thread=false`.
- Also: a nil Metal drawable replays once per generation; a byte-limit-dropped
  buffer is prepared again; backgrounding during a boundary drag or selection
  move cancels the preview. Closes `RB-001`.

### PV-008 — Timeline edits during a cut analysis

- Partly proved on iPad Pro (`CUTGAP1112`). Open: cancel after an edit, trim
  and reorder during the run, redo after the undos, hidden clips at the start,
  backgrounding and resuming, the hidden-clip edits from `REL1116ALL`. Owner
  2026-12-21 (`D6`): accepted the two behaviors (cut in a clip hidden during
  the run; cancel after an edit) as written.

### PV-009 — Side-by-side cut-analysis units

- Four units ran 2.48× sooner with identical frames on iPad Pro. Open: the
  full 30-minute run (`P1_p9_wide4`) for wall time, cut identity, heat and
  peak memory; thresholds stay provisional; a ≤ 6 GB iPhone unmeasured
  (`ios/Reports/CUTGAP1112/result.md`).

### PV-010 — Hidden-clip restore with assistive technology (`FEAT-027`)

- Restore chip passes on iPad (`DEX-177`). Open: VoiceOver and Switch Control
  press; one body pass with ~1,000 captions and a hidden clip; a BOKKI Editor
  round trip on a device (hide → save → reopen → undo).

### PV-011 — Owner hand checks of shipped fixes

- Source and simulator evidence exist; several have an automated iPad pass.
  The boxes are in 2A (from `QUEPRJ1129` to `EMOCNV1209`); evidence in
  `ios/Reports/<ID>/result.md`.

## Bug

### BUG-002 — Similar-speaker A/B and cloud engines on a device

- Harness in source. Run built-in and FluidAudio on the same
  two-similar-voice media with a labeled sidecar; each log proves its engine;
  text, order, ids and timing stay exact.
- `FNR1207A01` Cartesia and `FNR1206A01` WhisperX device part ride on this
  run (bridge table). Pre-existing on `origin/main` (2026-12-08, re-verified
  2026-12-21/22 `OVRN1221A1` + `IPAD221222` on iOS 27.0 simulator):
  `AutoCaptionSettingsUITests/testSaveRestoresAfterReopenAndRelaunchAndReportsChanges`
  **passes** on a clean simulator (`IPAD221222`, 181.7 s) and fails at line 41
  only on a simulator reused after `TaptionTests` because
  `EditorInterfaceUserSettingsStore.save` logs
  `editor_settings_user_default_save_failed` (`"The file “Application Support”
  couldn’t be saved in the folder “Library”."`; `testSystemLoudnessUsesCommonControls`
  passes); 17 `BatchCaptionQueueUITests` need fixtures the simulator lacks.

### BUG-003 — Reopened-project video-info diagnostics

- On iPad: visible rows equal the one `video_info_metadata_reconciled` event
  of the same popup session; dismiss during a read, metadata settles once.

### BUG-004 — Unified Learning popup

- iPad and iPhone: geometry vs Settings, rotation, scroll to last row, footer
  clearance, close control, keyboard and safe area.

### BUG-006 — Launch and lifecycle, measure before changing

- Open: iPad launch timing after Clear cache; the `BetaDeviceTestRunner`
  model-storage assertions (Test Console, real model folders).
- Open: the deferred `localPlayheadFrame` write in `TimelineViewportCanvas`
  (`PLHPRB1126`): 20 Play → far seeks logged 0 reorders (`plhprb2`); the
  ruler/clip tap and keyboard jump after pause are a hand check. A naive guard
  risks the frozen-initial-window bug.

### BUG-007 — Keyboard after Hide with the Pencil

- Software-keyboard run passed on iPad (`IPDGAT1130` Run 3); hardware
  keyboard minimizes by owner decision. Open: the owner's Pencil check.

### BUG-008 — Playhead handle scrub during a rebuild

- The handle unmounts only with the whole overlay (rotation, keyboard, panel
  resize); recovery commits the last frame
  (`playhead_handle_drag_interrupted reason=disappeared`). Open: the device
  cancel scenarios; the ruler marker stays selectable after an interrupted
  drag. Not run: in-app Whisper Small download at the pinned revision.

### BUG-009 — Model-id check against a real response

- `ExternalAIClaudeTransport.outcome` requires the returned model id to equal
  the requested one; confirm with one real response (`W10`) before keeping or
  loosening it. Relay fixes and the accepted budget race: `RELAY1130`.

### BUG-010 — Play does nothing after recognition (`PLYSTT1129`)

- Cause not found; `play_progress_check` names it in the log on the next
  iPad occurrence.

### BUG-013 — Frame-step hold on the iPad (`IPDXCU1201`)

- Scissors, eraser and play holds pass on the iPad (`head1205`). Open: the
  frame-step hold (fast scan).

### BUG-014 — Ruler marker tap and hold (`CVRHLD1205`)

- Tap adds a marker, drag scrubs (iPad `noon1204`). Hold-to-delete merged
  (PR #53, `7f9ff66c5`): simulator with the fix 2 of 3 passed, without it 0
  of 3 (`simab3`).
- Late-delivered short tap: the 0.45 s tap window is now measured from the
  touch's event time, not processing time (PR #58, `382efdb12`, 2026-12-10).
  Simulator: unit 9 of 9 passed; with the fix off only the new test
  `quickTapDeliveredLateIsStillATap` failed; UI 2 of 2 passed twice
  (`ios/Reports/CVRHLD1205/fix.out`).
- Open risk (unmeasured): under heavy load the hold timer may fire before the
  lift-off is processed, so a tap could still read as a delete.
- Physical iPad Pro (`EVNG221222`, 2026-12-22, `com.taption.studio.tests`):
  both `testPhysicalRulerDragScrubsWithoutAddingMarker` (33.0 s) and
  `testPhysicalRulerMarkerHoldDeletesMarker` (37.5 s) **PASSED 2/2**
  (`ios/Reports/EVNG221222/ipad-basic_rest.xcresult`), closing the earlier
  `ipad4` unexplained failure.

### BUG-016 — Auto caption stays at 3 % (`STT3PC1206`)

- Both causes fixed in source (`45c4271b3`: prewarm gates, silent cold model
  load). No device run has exercised it. On the next occurrence read
  `whisper_menu_model_prepare_waiting`; a touch gate that never clears is not
  fixed.

## Performance

### PERF-001 — Trim build and test link surface

- The `#huggingFaceTokenizerLoader()` call (`LocalLLM/LocalLLMRuntime.swift`)
  pulls the swift-syntax plugin into app builds. Deferred: a hand-written
  loader cannot be proven equal without an installed model.

## Feature

Every new feature first satisfies `FEATURE_BOUNDARIES.md`.

### In source, open gates only

- **LAYDRG1205 in-place clip reorder and layers**
  (`TIMELINE_LAYERS_DESIGN.md`): stage 1 in source and in 388, never run on a
  device (2A). Stages 2–5 not started; `D8` before stage 3.
- **CANVENC1201 canvas export and HEVC settings**
  (`CANVAS_EXPORT_ENCODER_DESIGN.md`): physical export proof (2A); Final Cut
  transform mapping not verified.
- **STTUNI1213 Auto Caption model list in two groups**
  (`ios/Reports/STTUNI1213/result.md`): in `main` and 392 (PR #92). Cohere
  checkpoints are rows of the list and cloud engines have their own group;
  the STT1 pick decides the engine. 1,721 unit tests passed; simulator
  screenshots of the popup in English and Korean
  (`ios/Reports/AITAB1213/screens/`). Open: the popup on a device (2A); the
  connection check has only been measured with a made-up key (401), so one
  check with a real Cartesia and a real ElevenLabs key is the owner's; a
  Cohere or cloud model in STT2 reports the lane blocked (no post-pass
  adapter); the engine's limit (no word-level timing) and its Beta mark are
  not shown in a row; Help copy not updated.
- **AITAB1213 AI tab in five sub-tabs** (`ios/Reports/AITAB1213/result.md`,
  `AIKEYC1214`): in `main` and 392 (PRs #92, #95), hidden in Release. API
  Keys, AI Agent Connection, AI API Connection, Subtitle Learning,
  Correction Notes. Owner 2026-12-14 ("API 키 탭에만"): the cloud key cards
  are in API Keys while the AI tab is open and in System while it is closed
  (today's Release). The API Keys header says the Claude key syncs through
  iCloud Keychain and speech keys stay on the device. Simulator screenshots
  in English and Korean (DEBUG preview) of four sub-tabs and System; none of
  Subtitle Learning. Owner 2026-12-21: open the Release AI tab in Phase 3
  with Help, privacy answers and Korean copy (`D11`); keep the Claude key card
  in `API Keys` only and link to it from `AI Agent Connection` (`D12`). Open:
  remove the duplicate card in `AI Agent Connection` and do a device look when
  the tab opens.
- **CTR1208A03 Cohere Transcribe, optional on-device engine, beta, and
  FluidAudio 0.18.6** (`ios/Reports/CTR1208A03/result.md`, `measurement.md`):
  in source and shown in Release in the Auto Caption tab under the model
  list; the AI settings category stays closed. Measured on the Mac and run on
  the iPad simulator (download, cancel, verify, choose, one Korean run,
  fallback event, delete). Never run on a device (2A). Open besides the
  device: real footage with background sound and several speakers; the app's
  full Whisper pipeline on the same clips; a sentence crossing a 35 s window
  seam shows as two lines; a Cohere run that fails with no default model
  installed ends in a failed fallback that states its reason but does not
  offer the download; Help text (`docs/help_backlog.md`); App Store
  description and review note (owner).
- **FEAT-001 Theme and chrome polish** (`THMPOL1104`): owner visual review.
- **FEAT-002H Help tutorial** (`HelpTourCatalog`): iPad pass of first start,
  every chapter, light theme, VoiceOver, nine shortcut steps with a physical
  keyboard, step-2 gesture rerun; measure `tutorialAnchors` cost before
  changing it.
- **FEAT-009 Media Manager** (`MEDMGR1104`, `MEDFIX1128`): managed-blob
  removal (no package API), proxy copy as a user action, Photos relink,
  external SSD proof, byte-level progress; the two refusal messages, an
  interrupted copy, audio-record validation, iPhone.
- **FEAT-012 Support diagnostics** (`SUPDGN1104`, `BGXPOS1126`): physical Send
  read back in PostHog, share proof, airplane-mode failure alert.
- **FEAT-014 Style Presets and Brand Kit**: VoiceOver pass; Word Motion
  defaults wait for `FEAT-008`.
- **FEAT-017 Offline review package** (`REVPKG1104`): rendered proxy, comment
  resolve/reply, seek from a comment, device proof.
- **FEAT-022 Custom avatar packs** (`AVTPCK1104`): Photos album source,
  per-tile adjustment, cross-device sharing, iPad proof, licensing.
- **FEAT-029 Kaomoji picker** (`KAO1125A01`, `KAOSRC1208`, `KAOCLR1208`,
  `KAOFLD1209`): insert passed on the iPad 2026-12-09 (`NXTBLD1208`). Open:
  typed search and close-clears by finger (2A); not covered: the picker closing
  because editing ended; owner or legal read of the dataset's folk-tradition
  position; Korean tags in an English UI; no picker with a hardware keyboard.
- **FEAT-030 Text art** (`ART1125A01`, `ARTSRT1208`, `ARTWRP1209`; D2Coding
  only): insert passed on the iPad. Open: burned-in export and SRT warning on
  a device; SRT warning not on FCPXML + SRT without the bundle, nor on batch
  auto-caption SRT.
- **FEAT-034 Stickers and Emoticon Canvas** (`TXTDCR1205`, `EMOCNV1209`;
  `TEXT_STICKER_DECOR_DESIGN.md`): stickers, emoji, My Stickers, caption to
  sticker, handwriting and burned export are in source (PR #55). EMOSEG1213
  (owner 2026-12-13): one emoticon segment row directly under the subtitle
  segments on the zoomed timeline (overlapping stickers overlap in the row,
  front one on top) and a read-only emoticon lane inside the global canvas
  box replace the row under the global canvas. Open: Release stack
  gate; photo cutout, animated
  stickers, pack export/import, linked caption changes and hidden clip
  restore. CNVNLE1227 adds caption bubble copies, text controls, sequential
  drawing and decor timing on silence cuts, selected gap close, edge trim
  and single-clip reordering. See TEXT_STICKER_DECOR_DESIGN.md for speaker
  positioning across cuts, reusable styles and replay controls. Remaining
  integration work includes BOKKI Editor adoption of the shared kit and
  emoticons in the LumaFusion archive once a sample archive made in LumaFusion is
  available (owner 3-1) (`EMOTICON_INTERCHANGE_DESIGN.md`). `DECVID1214` (owner
  2026-12-14): the transparent subtitle video now draws the emoticons under
  the subtitles; in source with behavior tests
  (`ios/Reports/DECVID1214/result.md`, `ios/Reports/DECPLN1214/result.md`). Open: the device export (checklist).
  `HWDONE1213` (owner 2026-12-13): ✓ on the handwriting screen no longer
  plays or pauses the video; full-screen handwriting pad with dot grid, one
  cell per character, sideways scroll and a live preview; writing effect
  with the typing effect's four speeds (`HWFX1213`); add menu with tabs and
  171 Fluent Emoji in seven categories (`EMOCAT1213`), and a pen badge on
  handwriting bars (`EMOBAR1215`).
- **FEAT-034 emoticons in the Final Cut bundle** (`FCPEMO1214`, owner
  2026-12-13 choices 1-1 and 2-1; `EMOTICON_INTERCHANGE_DESIGN.md`): one PNG
  clip per sticker with the "Emoticons" role above the subtitle lanes,
  keyframes for entrance/exit, an alpha movie for other motion; in source with
  behavior tests (`ios/Reports/FCPEMO1214/result.md`). `FCPSTY1214` moved the
  subtitle `text-style-def` out of `<resources>` (DTD violation that makes
  Final Cut reject the file); a bundle with emoticons and captions now
  validates against Apple's FCPXML 1.10 DTD. Open (checklist 2A): the animated
  emoticon's transparent movie on the iPad; import into Final Cut Pro on a Mac
  that has it (this Mac does not).
- **FEAT-034 emoticon follow-ups** (handover 2026-12-14, after `EMOSEG1213`,
  `FCPEMO1214`, `DECVID1214`; all three merged to main 067a6e2bf). Owner's
  order when resuming: ask which first, recommendation = item 1. None of these
  needs the iPad; device checks are in the checklist below.
  1. **Batch caption queue** (`CollectionQueueOutputCoordinator`,
     `renderSync`) writes transparent subtitle videos without decoration;
     only relevant if queued projects ever carry stickers — decide when it
     comes up.
  2. **Later / owner input:** LumaFusion emoticons need the owner's sample
     archive (checklist "FEAT-034 LumaFusion sample"); Release stack gate for
     the new row (`project-debug-main-stack-budget`: check the Release build
     on the device before an upload).
- **FEAT-039 Subtitle handwriting effect** (owner 2026-12-13, "A, B 둘 다"):
  a caption written by a pen, set like the typing effect. Design and owner
  decisions B1–B3 (resolved 2026-12-21 `D13`: preview+export, outline trace
  first, same tier as typing effect) in
  `docs/product_behavior/SUBTITLE_HANDWRITING_EFFECT_DESIGN.md`; part A (the
  handwriting sticker's writing effect, `HWFX1213`) is in 392, part B (the
  caption effect) is not started (waits for feature-freeze lift).
- **FEAT-037 Local Qwen3 subtitle correction** (`QWNOPN1208`, owner
  2026-12-08): local model is the default corrector, dictionary check without
  it, download about 1 GB, no auto-download. In source: polish runtime, second
  proofreading pass, dotted-underline whole-line proposals with Accept/Ignore,
  per-cue re-check. Open: whole-line proposals beyond spacing and
  punctuation, low-confidence cue review, the personal adapter, the
  Claude/on-device choice in the closed AI tab. Device: quality, speed, heat
  and memory of the 1.7B model (seven-step checklist in the report).
- **COL003F295 21-video collection**: frame correspondence of the owner's 21
  LRF/MP4 pairs; final-video return from LumaFusion/Final Cut.

### In progress — more devices (`MACCAT1205`)

- **FEAT-035 Mac, iPhone, iPhone Duo** (`MULTIPLATFORM_SUPPORT_PLAN.md`; one
  purchase, price unchanged). Catalyst slices for all six binary
  XCFrameworks (2026-12-13). The app builds and launches for Mac Catalyst,
  in `main` since 2026-12-13 (owner); the iPad app stays `UIDeviceFamily`
  `[2]`. Open: Mac menus, windows, shortcuts, files, microphone, Release Mac
  build and the hands-on Mac checklist (stage 1); adding the macOS platform
  and uploading a Mac build in App Store Connect is the owner's step.
- **FEAT-002 iPhone editor** (`boundaries/editor-ui.md`): hands-on physical
  iPhone pass (2B); fix the relaunch flake in
  `PhoneSurfaceScreenshotUITests`/`PhonePopupInventoryUITests` ("start-ch2
  never became ready"); later: three-detent subtitle sheet, direct pinch,
  other sizes.

### In progress — cloud recognition

- **FEAT-038 Second cloud STT provider** (`ELB1209A01`, ElevenLabs Scribe):
  merged (PR #67), key fields in Settings > System for both providers
  (`ELB1212A01`, PR #68), a row of the Auto Caption model list
  (`STTUNI1213`). Open: one live call per provider (owner's key and
  approval) and the iPad key entry on 392.
- **STTENG1130 Deepgram engine choice** (merged hidden by `STTENG1212`,
  `ios/Reports/STTENG1212/result.md`): the route lives in
  `tools/finalier-ai-relay/` (`POST /v1/stt/transcribe`, same App Attest and
  credit gate as feature 1, Pro only); the Settings choice shows only in a
  build with `FINALIER_AI_RELAY_BASE_URL`, which no build sets yet. Open:
  relay deploy and `DEEPGRAM_API_KEY` (owner), app-side entitlement
  presentation, one live call, and the Whisper vs Deepgram measurement on 1-
  and 20-minute sources. Overlaps `FEAT-038`.

### In progress — AI assist and external AI

- **FEAT-031 AI assist through an app-owned relay** (`AIASST1128`): policy
  package (`TaptionSpeechPolicy/AIAssist/`), Fillers and Silences popup and
  candidate stripes (`STRIPE1201`), on-device Scribble candidate chips
  (`SCRCHP1215`), and the default-off Pencil zigzag capture view (`ZIGZAG1215`)
  are in source; the popup passed an automated iPad run. Open: relay deploy
  (`RELAY1130`, local tests only; `W9`), app relay
  transport, consent and result stores, provider terms, Pencil/Scribble proof,
  authored Korean copy. Ordered in Phase 3.
- **FEAT-028 BYOA (user key)** (`EXTERNAL_AI_CONNECTION_DESIGN.md`): second
  transport after the relay. In source: connection section and Keychain store
  (`BYOA1130P1`), batch polish (`BYOA1204P2`) and translation review
  (`BYOA1204P3`), speaker check on the shared proposal engine
  (`BYOA1213P3`, ADR in the design record), all one-Undo proposals; glossary
  proposals that add accepted terms to the correction note (`BYOA1213P4`);
  sound descriptions with on-device detection (`BYOA1213P5`, cue prefixed to
  the overlapping row); every task on the one proposal engine
  (`BYOA1213P6`); publishing text with chapters as chapter markers
  (`BYOA1213P7`); Shorts spans as start/end memo markers (`BYOA1213P8`);
  transcript Q&A that moves the playhead (`BYOA1213P9`);
  the AI tab stays closed in Release (DEBUG
  `-FinalierExternalAIConnectionPreview`). Open: see each screen, `W10`,
  Release stack gate; detection on long real media (time, heat), sound cues as
  their own rows in empty time; Phase 4 emphasis (`SUBTITLE_EMPHASIS_DESIGN.md`, accepted 2026-12-13: colour, preview and video, AI and manual; stages 1-2 value, save, Undo and SRT export in source `EMPH1213S1`, stage 4 player preview and video export `EMPH1213S4` (see it on a device), stage 3 AI proposals `EMPH1213S3`, stage 5 selection menu and row-menu remove `EMPH1213S5`, stage 6 SRT import `EMPH1213S6`; all stages built, device check of preview, video, menus and import remains); Phase 5 storyboard (`FEAT-018`);
  Phase 6 real time and learning.

### Not started

- **FEAT-032 Personalization AI** (`PERS1201A01`,
  `PERSONALIZATION_AI_DESIGN.md`): stages 0–1 in source, off, nothing collected
  or sent; the rest waits for the owner's word (bridge table).
- **FEAT-036 On-device sticker image generation** (`STKR1202A01`): registered
  only; nothing, including model research, before the owner's word. First step
  then: two or three open-weight candidates by licence, Core ML convertibility
  and iPad speed.
- **FEAT-005 Canonical Transcript**: immutable recognition evidence beside
  editable Subtitle (`PRODUCT_DEFINITION.md` "Canonical data meanings").
- **FEAT-013 Extract feature Stores** from `ContentViewModel` in waves;
  timeline core gets file splits only.
- **FEAT-015 Translation tracks** derived per language, never overwriting the
  source.
- **FEAT-019 Script, Recording and Voice Timing domains.**
- **FEAT-006 Review/QC queue**, **FEAT-007 Non-destructive transcript
  cleanup**, **FEAT-024 Subtitle Reflow**, **FEAT-016 Editor accessibility.**
- **FEAT-008 / 020 / 021 / 023 Word Motion** (caption motion of the words
  themselves; separate from `FEAT-034`).
- **FEAT-011 / 025 / 026 Audio lanes, TTS and dubbing** (lane model in
  `LAYDRG1205` stage 3). Evaluate the [subtitle TTS proposal](../product_behavior/SUBTITLE_TTS_DESIGN.md)
  (`QWNTTS1227`) under `EXP-002` before enabling a provider.
- **FEAT-003 LumaFusion package**, **FEAT-004 Pexels import**, **FEAT-010
  Export profiles**, **FEAT-018 Storyboard handoff.**
- Unapproved design records: `FCPXML_STYLE_LEARNING_1208.md` (`FCPCUT1208`),
  `PRIVACY_MOSAIC_DESIGN.md` (`PRIVMOS1208`).

## Experiment

Each in its own owner-approved worktree, default Off, device evidence before a
merge decision: **EXP-001** speech-detail timeline view; **EXP-002** Korean TTS
providers (`taption-speech-ai` references); **EXP-003** text-to-motion engine
(after `FEAT-018`); **EXP-004** voice transformation (no GPL/AGPL, Python,
PyTorch pickle or GPL FFmpeg in the app).

## Housekeeping

- `ios/Packages/TaptionVideoOutputKit/Package.resolved` and `Test Videos/`
  stay untracked; never commit them.
- Work-volume integrity (`IPDSIM1202`): damaged objects seen on the ExFAT
  drive's sparse bundles; backups `FINBAK1201` verified on the volume and in
  `~/Documents/FINALiER-Backups/FINBAK1201`. Owner 2026-12-21 (`D10`): approved
  moving build lanes to an APFS sparse image. Before trusting a failed link,
  run the `ld -r` check in `ios/Reports/IPDXCU1201/result.md`.
- `W16` design layer: review literal `.semibold` and `cornerRadius` 8/12
  values one by one (`DSGNRC1201`); timeline core excluded.
- Help rewrite notes per feature: `docs/help_backlog.md`.

## Documentation drift

- None open after the 2026-12-14 consolidation.

## Remaining work and physical-device tests

The owner's checklist. A box closes only with installed-candidate evidence
from the current session; source, build, install and version readback close
nothing. Evidence goes to `ios/Reports/<ID>/`. Rules:
[`VALIDATION.md`](../quality_validation/VALIDATION.md); procedure and queue:
[`taption-device-handoff`](../../.agents/skills/taption-device-handoff/SKILL.md).

- Use 424 for the current iPad release pass. Older build numbers below
  identify historical checks. Verify backups before changing any user data.
- XCUITest on the iPad needs the owner's passcode once per pairing.

### 1. Work that is not a device test

- [ ] MGRBYOA001 / MGRBYOA002 · BYOAAppSettings integrated. Verify manager absent, unauthenticated opening, authorized return, cancellation and status refresh on device once the product issuer and manager endpoint are live. Confirm approval stays local and normal editing remains available.
- [ ] BYOALNK001 · `preview_selected_clip` 운영 정책 배포와 제품 발급자 범위를 확인한 뒤 `FINALIER_BYOA_PREVIEW_ENABLED`를 활성화한다. 현재 소스는 기본 비활성이고 기존 `help_tour` 범위를 유지한다. 사용자 기기에서 피클·키링 연결, 승인·거절·선택 변경·회수 및 미리보기 반영을 확인한다.
- [ ] REGR051219 · Verify the 114 controls in ios/Scripts/qe_device_checks.json (98 manual and 16 external). The source inventory links 288 of 394 actionable controls to named UI cases, leaving 106 without one (`PATH1229A1`). Verify the rendered hierarchy and each interaction separately.
- [ ] KOVER1218B / BYOA1218D2 / HUBAUTH181 / HUBRC51219 · Verify the registered FINALiER issuer with an authenticated device session and user consent. Central reported issuer activation; actual device authentication remains unverified. The rc.6 package pin resolves and the current candidate app build passed; synthetic approval/result execution and authenticated integration remain open. Verify final save receipts, async analysis, termination and reconnect, Pickle and Keyring pairing, revocation, offline recovery and stale selection. Compare relay commands with hub offers. See the editor UI boundary.

| # | Work | Pointer | Needs |
|---|---|---|---|
| W1 | Latest TestFlight delivery, stack gate and full unit suite passed (`OVRN1221A1`: 13 Swift packages 1,007/1,007 + `TaptionTests` 9,716/9,718 plus 2/2 after stale-pin fixes); remaining: physical 2A gates | Phase 1 step 5; `ios/Reports/OVRN1221A1/result.md` | Physical iPad (passcode + 2A) |
| W2 | See the Korean copy on the installed candidate | `RB-004` | Owner |
| W3 | Confirm the Korean App Store description (keywords saved 2026-12-04, `STOREKO1204`) | `PV-004` | Owner |
| W4 | Serve the public site and privacy page; support mailbox receives mail | `PV-004` | Owner / hosting |
| W5 | Store images and preview checks in 2B and 2C | `PV-004`, `ASOGEN1115`, `ASCPRV1227` | Credits for images, release build for previews |
| W6 | When to measure timeline performance | — | Low Mac load |
| W7 | Privacy label and page for the next candidate (PostHog diagnostics and analytics, Cartesia if `D3`), PostHog "Anonymize IPs" | `PV-004` | Owner |
| W9 | Relay deploy inputs (Apple root certificate, Team ID, bundle ID, environment, validation categories) and approval for D1, secrets incl. `CHALLENGE_SECRET`, deploy | `FEAT-031` | Owner |
| W10 | BYOA real Claude key, iCloud Keychain on two devices | `FEAT-028`, `BUG-009` | Owner (key entry is the owner's) |

### 2. Physical-device tests

Prepare once per session: install, read back version/build, take the device
queue line, keep a screen recording and the newest `FINALiERLogs-*.txt`.

#### 2A. iPad

- [ ] **TRIM1230B1** On the next approved build, use a duplicate project on iPad and iPhone. Trim both edges, scrub, zoom and restore. At 30 fps, trimming 60 frames before C at 270 must leave the hatch empty of ruler ticks and put 7 s (frame 210) at C. Check captions, waveform, playback and export across the join, including transitions and mixed rates. Undo, redo, save and reopen. Confirm that ordinary hide and real gaps are unchanged.
- [ ] **LINK1230B1** Run `NLEClipLinksTests` in the app test target. On an approved iPad and iPhone build, use a duplicate project to check link controls, reorder preview and cancel, both trim edges, one-step undo, time pins, relink, save and reopen. Check exported captions and video for visible frames only. Include a source-caption project and a legacy project.

- [ ] **RFOPT1229A** On the next approved iPad and iPhone builds, compare a copy of a long project before and after the timing changes. Measure input to visible update during snap, subtitle reorder and clip move. Check playback sync, protected gaps, Undo/Redo and frame boundaries after save and reopen. Verify playback continuity on editor close, denied microphone access, and after Live VAD stop or cancel.

- [ ] GAPUNI1228 · On a duplicate legacy project, check empty cue and gap handles, split and close, Undo/Redo, Korean replacement typing and cancelling `+` with both keyboards. Reopen after saving and compare caption boundaries and media playback.

- [ ] **THEMEQ1227** Check dark, light, both split directions and a saved
  custom theme on the next approved build. Compare black/white subtitle colour
  values, chapter copy states, marker counts, grid/adjust/rotate, handwriting,
  overlap times and playback arrows. Check readability during tap, drag,
  playback and selection changes, with VoiceOver and larger type.

- [ ] **BGRESM1224 / CARTPR1223 background analysis, `-5` resume & background encoding** (`00.03.94 / 403` installed on iPad Pro `00008112-000964980E45401E`, `Documents` `876 → 876`; `unit-tests` 160/160 + 896 KB stack gate + `TaptionPhysicalUITests` `-O` build passed; live XCUITest blocked because iPad went `unavailable` before `test-without-building`): reconnect iPad Pro and run `testPhysicalDeviceVideoExportContinuesAfterBackgrounding`, `testPhysicalDeviceVADContinuesAfterBackgrounding`, and `testPhysicalDeviceAutoTranslationContinuesAfterBackgrounding` + live Cartesia direct-video background switch check (`ios/Reports/BGRESM1224/result.md`).

- [ ] KOVER1218B · Recheck Large 626MB AudioEncoder ANE compilation (-14), the CPU-only encoder retry and accuracy, timing and memory versus Turbo. On a future approved candidate verify AI key links and equal heights, Pickle and Keyring authentication, approval, actual edits, rejection and revocation.

- [ ] **PADINK1216 / FIX5161216** — 별도 테스트 프로젝트에서 터치패드 필기·두 손가락 이동·확인·취소, 말풍선 실기기 로그, 홈→사진→재열기·재실행, 혼합 클립 복원·모두 적용과 출력 자막 위치, 렌더링 잠금·하단 로그·저장 확인을 검증한다.

**Gate order: PV-006 → PV-001 → RB-003 → PV-003 → PV-004.**

- [ ] **PV-006** retained pages and waveform cache (closes `RB-001`).
- [ ] **PV-001** Finish frame-exact editing across media rates and cuts. 424 sample frame steps 574 → 575 → 574 verified (PAD424QA01).
- [ ] **RB-003** durability leftovers per `D5`.
- [ ] **PV-003** Finish export and handoff, including the background burned export. 424 sample SRT contents and timestamps verified (PAD424QA01).
- [ ] **PV-004** PostHog device run (392 build with the key).
- [ ] **LAYDRG1205 in-place clip reorder** (388). Three or more clips: hold a
  name bar 0.4 s → one haptic, tinted copy follows; drag past a neighbour →
  clips, waveform and subtitles shift live; release → order stays, one Undo
  restores, Redo reapplies. Lift without moving or drag out and back: no
  change, no undo step. Hold at the left/right fifth: steady scroll, drop
  lands where shown. A short drag still scrubs; trim arrows and transition
  handles still work. A broken transition asks; Cancel restores. Lock mid-drag:
  order returns. Portrait and landscape; no Clip Edit button.
- [ ] **SPDSLD1205 playback speed bar** (424 open/close verified, PAD424QA01).
  Check right = faster (to x4.0), left = slower (to x0.1)
  whatever the trackpad direction; a finger on the bar does not move the
  playhead; voices keep pitch at x0.5, x2, x4; hold Play again hides it, speed
  stays. Fast and slow search follow Settings.
- [ ] **STT3PC1206 model loading** (392). After installing, run
  자막 생성 with Large v3: the percentage keeps moving and the status reads
  음성 인식 모델 불러오기. If it stays at 3 %, leave the app and report
  (`BUG-016`).
- [ ] **STRGBD1206 storage breakdown** (392). Settings > System >
  Storage Breakdown: one line per installed model, the fixed lines, total close
  to iPadOS storage for FINALiER; Settings opens without a stall.
- [ ] **RESUB1204A diagnostics names** (388). Settings > export logs: iCloud
  Drive > FINALiER > FINALiERLogs, file `FINALiERLogs-<time>.txt.gz`, old
  `TaptionLogs` untouched. Help > Edit Subtitles, first item, ends with the
  타자 효과 sentence.
- [ ] **PLYSTT1129 play after recognition.** Run 자막 생성, press play; if the
  video does not move, leave the app and report (`BUG-010`).
- [ ] **QUEPRJ1129 group queue panel.** With a group queue that has items,
  open another project: the list is not in the trackpad widget and 자막 생성
  runs on the open project; reopen the group: the list is back.
- [ ] **SEGEDT1130 subtitles and silence.** After 자막 생성: drag a subtitle's
  end into the silence after it and its start into the silence before it;
  merge two subtitles with silence between and undo; type a later end time.
  No "타이밍이 겹칩니다".
- [ ] **SILSHR1130 / SILARW1205 silence arrows.** On a silence at least two
  arrows wide: inward shrinks only the silence and a new silence fills the
  gap; outward pushes the neighbour; Undo restores; "+" still adds a subtitle;
  a hold in the middle still moves the silence.
- [ ] **PROPTS1130 short subtitles and grouped moves.** A subtitle under 0.1 s
  never overlaps its neighbour; on 59.94 fps no overlap warning; several
  long-pressed subtitles move together without overlapping silence.
- [ ] **SEGPRO1205 segment look.** Three zoom steps, light and dark: idle
  segments without handles, selected one with the end-cap pair, an idle edge
  still trims, speaker stripe, dashed silence, typing glyph above the left
  handle still toggles.
- [ ] **AUTORN1130 popups over the video.** Project list, export sheet, media
  relink sheet, chapter memo over a playing-capable video: buttons respond,
  video does not play or pause.
- [ ] **AIASST1128 / STRIPE1201 Fillers and Silences.** Project menu → popup:
  candidates appear, a drag across the strip selects what it covers, one cut =
  one Undo. Close without cutting: red stripes stay, scroll and zoom with the
  waveform, vanish after any edit, reopening replaces them.
- [ ] **WAVJMP1129 clip drag release.** Drag across the first clip's waveform
  and release over it (10×, slow and fast): the playhead never jumps to the
  start (UI test passes; hand check).
- [ ] **SPLFST1130 launch logo.** Cold start: the logo pieces join without
  stutter (~1.2 s), Home appears ready.
- [ ] **PLHPRB1126 deferred playhead write.** Play, then seek far by tapping
  the ruler or a clip (20×); pause and jump by keyboard (20×). No
  `timeline_deferred_playhead_write_reordered` closes `BUG-006` item 2.
- [ ] **SOLGAP1127 whole-video "+".** A video with no captions: one gap with
  "+" right of the playhead; tap → one caption over the whole video; Undo
  removes it.
- [ ] **LAYJMP1127 video size after edit mode.** Resize the video in edit
  mode, return: it fills the main player at once and the split keeps its size.
- [ ] **KAO1125A01 / KAOSRC1208 / KAOCLR1208 kaomoji** (by finger, software
  keyboard). Smiley on the toolbar: picker opens, keyboard and caret stay; pick
  → inserted at the caret, one Undo removes it; a picked kaomoji raises no
  bracket warning, `(웃음)` still does. Caret mid-text, type `고양이`: tag row
  and subtitle show the word, cat kaomoji listed; pick → word gone, kaomoji at
  the caret. Close without a pick (close button, toolbar smiley, mid-composition
  `고양ㅇ`): the word is gone; a sentence over 24 characters or a line break
  stays. Same on Text Art with `토끼`. Light/dark, VoiceOver, SRT round trip.
- [ ] **ART1125A01 / ARTSRT1208 text art.** Insert keeps its lines; preview
  and a burned export keep all 26 shapes (also with speakers, long art in
  landscape); save/reopen keeps spacing; SRT save warns and reimport keeps
  spacing; no warning mark unless too short. Final Cut bundle, translation SRT
  and queue SRT notices end with the text-art sentence only when art is
  present.
- [ ] **SPKLAN1128 speaker badges.** Split and undo, or end with a new line:
  one badge per visible line, no clipped "--".
- [ ] **JAM1125A01 jamo typing effect.** Undo restores a speed change; split
  keeps both halves green; save/reopen keeps it; SRT export cumulative and
  burned video; the project's own SRT stays one cue per line. 392
  (`TYPFX1212`): toggle an effect without saving, force-quit, reopen and
  accept the recovery: the effect is back and the project shows unsaved.
- [ ] **KBF1127A01 floating keyboard toolbar** (automated parts pass). Rotate
  and hide/show: still above the keyboard; floating keyboard; picker at the
  keyboard edge fully visible; playback disables it; VoiceOver move hint and
  return action; drag feel.
- [ ] **REVFIX1128 save paths.** Type in editing mode, background, force quit,
  reopen: text there. Edit, background before a save lands, force quit: edit
  restored. Noise Filter → Media Manager → save → reopen: filtered audio kept.
  Marker flag recolours on memo save.
- [ ] **VADCAN1128 cancelled analysis.** Start a speech analysis, edit, cancel:
  the old result does not apply and the indicator stays until the run ends.
- [ ] **BGXPOS1126 problem report.** Settings → Report → consent → Send; read
  `bug_report_submitted` with the shown ID in PostHog; airplane mode shows the
  failure alert (needs the PostHog key in the build).
- [ ] **BUG-007** Pencil: Hide while editing, keyboard returns on the next edit.
- [ ] **BUG-008** playhead handle scrub while the view rebuilds (rotate, popup,
  selection change), with the cancel scenarios.
- [ ] **BUG-006** launch after Clear cache; Test Console model-storage
  assertions.
- [ ] **BUG-003**, **BUG-004**, **BUG-002**, **BUG-013** frame-step hold.
- [ ] **PV-002**, **PV-005**, **PV-008**, **PV-009**, **PV-010.**
- [ ] **DSGNRC1201 design layer by eye.** Home, Settings, Help, tutorial,
  editor: card and sheet corners, flat cards, medium-weight button text; one
  screenshot each.
- [ ] **FEAT-001**, **FEAT-002H**, **FEAT-009/012/014/017/022** proofs,
  **COL003F295.**
- [ ] **CANVENC1201 canvas export.** 1:1 or 9:16 canvas with Custom scale and a
  dragged position: an exported frame matches the preview; frame count, FPS and
  subtitle timing equal the source; HEVC with a keyframe every second
  (`ffprobe`); Speed Cut shows the not-applied notice.
- [ ] **CNVNLE1227**. On iPad, make a bubble on a compressed timeline,
  move it, then check the next caption for that speaker. Edit Korean text,
  wrap width, three outlines and alpha. Cut silence, trim, reorder clips, close a gap,
  undo, redo and reopen. Sequence two drawings with the same start. Compare
  stroke sound, the last frame and subtitle visibility in preview, burned
  video, transparent video and Final Cut export. Measure dense projection
  under load on device. The parallel Debug timing exceeded its threshold
  once, while isolated Debug and optimized runs passed.
- [ ] **FEAT-034 stickers on the Emoticon Canvas** (392). From the
  emoticon row under the subtitle segments, portrait and landscape: bars line
  up with the subtitle blocks and move with them in playback, scrub and pinch;
  the global canvas box shows the emoticon lane inside its border;
  overlapping stickers overlap in the one row, front one on top; add text, bubble,
  emoji, handwriting (쓴 그대로 재생 replays), shape; new sticker at the
  playhead, selected; tap a bar or sticker opens its menu, back returns to the
  subtitle list at the same scroll; body drag moves and end drag trims with
  one Undo each; locked items stay; caption to sticker; My Stickers survives a
  relaunch; reopen and burned export match the preview; VoiceOver reads row,
  bars and buttons.
- [ ] **FCPEMO1214 animated emoticon movie** (iPad): export the Final Cut
  bundle of a project with a looping sticker; `Media/` holds a short `.mov`
  that plays with a transparent background (the simulator has no
  HEVC-with-alpha encoder, so only a device proves it); run
  `FinalCutDecorExportPlannerTests/movieItemIsAShortTransparentHEVCMovie()`
  on the device if possible.
- [ ] **DECVID1214 emoticons in the transparent subtitle video** (iPad):
  export the transparent subtitle video of a project with captions, a still
  sticker, a sticker that appears with no caption on screen and a looping
  one; play the `.mov` over its source in Photos or an editor: each sticker
  is at the same place and size as in the app, under the captions, shows
  only during its frames, the looping one moves, and the background stays
  transparent.
- [ ] **FCPEMO1214 emoticons in Final Cut** (a Mac with Final Cut Pro).
  Export the Final Cut bundle of a project with a still sticker, a
  faded/sliding one, a looping one and overlapping stickers; open the `.fcpxml` in Final Cut Pro: each
  sticker is its own clip with the Emoticons role above the captions, at the
  same place, size, turn and opacity as in the app; fades and slides play
  from keyframes; the looping one plays as a transparent movie; front
  stickers cover back ones; Timeline Index can hide the Emoticons role.
- [ ] **HWDONE1213 handwriting screen** (392, playback running and
  paused): open handwriting from the add menu's pen tab; it fills the screen;
  ✓, X, undo, clear, tools and colors never start or stop the video behind
  it; one character per cell, two fingers or the arrows scroll the row; the
  preview replays at each of the four speeds; ✓ adds a sticker one cell =
  one sixth of the video wide; on a selected handwriting sticker the writing
  effect button and speed slider change its replay, and a slow speed
  lengthens a short sticker. `HWUX1215` (next build after 393): canvas fills
  nearly the whole screen behind floating icon pills; Redo, stroke eraser,
  grid toggle, collapsible preview PiP, smooth calligraphic strokes (finger
  and Pencil) and 0.38 s hold QuickShape snap (line/circle/rectangle + haptic).
  Add menu: the five tabs stay on top while the
  grid scrolls; each emoji category shows its own emoji.
- [ ] **FEAT-034 LumaFusion sample for emoticons** (owner 3-1, later): in
  LumaFusion, put one PNG on an overlay track, move, scale, rotate and fade
  it, export the project archive and hand it over; emoticon export to
  LumaFusion starts from it (`EMOTICON_INTERCHANGE_DESIGN.md`).
- [ ] **FEAT-037 local correction** (392, model downloaded): the
  seven-step checklist in `ios/Reports/QWNOPN1208/result.md`.
- [ ] **CTR1208A03 Cohere Transcribe (Beta)** (tell the owner before the
  first download): Auto Caption tab, under the model list. Nano download on
  device storage and a real network, cancel once, turn it on, one Auto
  Caption run on real footage; speed, peak memory and heat; the fallback line
  when the model is missing; the 2.0 row offered on an 8 GB M1-or-later iPad
  and refused on a 6 GB one (gate lowered from 12 GB, owner 2026-12-13,
  `COH8GB1213`), and one 2.0 run on an 8 GB iPad that the system does not end
  for memory; delete frees the space; Release build and main-stack gate.
- [ ] **CTR1208A03 Neural Speaker Model on FluidAudio 0.18.6**: upgrade an
  install that holds the 0.15.5 model, download again, speaker labels on the
  owner's two-voice media match the previous build.
- [ ] **FNR1207A01 cloud recognition** (392, after `D3`): Settings >
  AI > Providers section, per-send prompt, one live run, on-device fallback.
- [ ] **FEAT-028 screens** (DEBUG `-FinalierExternalAIConnectionPreview`):
  connection section off by default; batch polish, translation review and
  speaker check apply, Undo and Redo each redraw (`BYOA1204P2`, `BYOA1204P3`,
  `BYOA1213P3`); glossary terms appear in the correction note after Save
  (`BYOA1213P4`); Find Sounds on a clip with laughter or applause, then apply
  and Undo (`BYOA1213P5`).
- [ ] **SCRCHP1215 Scribble candidate chips** (iPad, Apple Pencil): edit a
  subtitle row with Apple Pencil Scribble, pause 400 ms on a misspelled or
  known-correction word → compact bar shows up to 3 candidate chips; tap a chip
  → word replaces in one Undo step; edit/move before 400 ms cancels cleanly.
- [ ] **ZIGZAG1130 / ZIGZAG1215** Pencil zigzag capture (iPad, Apple Pencil):
  with the zigzag setting on, scrub across `SpeechCleanupStrip` with Apple
  Pencil → finger touches still pass through, zigzag selects candidates covered
  by ≥ 30 %, vertical cuts and cancelled strokes do not select; verify
  thresholds on real hardware.
- [ ] **STTUNI1213 Auto Caption model list** (424 groups and current slots verified, PAD424QA01). Check that tapping rows makes
  STT1 then STT2 in tap order; a Cohere or cloud model runs only as STT1; a
  cloud row can be picked only once its key is saved and the check in
  Settings > System passed; with the owner's real Cartesia or ElevenLabs key the
  check passes (key entry is the owner's).
- [ ] **EMPH1213 subtitle emphasis** (391 is installed for this,
  `ios/Reports/EMPHDV1213/result.md` "대표님 확인 순서"): import
  `EMPHDV1213/emphasis-check.srt`; colour, bold, italic and underline show
  in the preview with no tags; emphasis from the edit menu shows at once;
  "강조 지우기" and Undo; the burned video matches the preview.
- [ ] **Unit tests on the device** (`DEVALL1213`): run the unit suite in
  chunks on the candidate revision with isolated test data.
- [ ] **REVAUD1227** — iPad에서 여러 영상의 메타데이터를 읽는 도중 다른 프로젝트를 열어 영상과 파형이 유지되는지 확인한다. 한글 조합을 같은 글자로 확정한 뒤 추가 입력만 실행 취소되는지, 보정 음원 재개와 원본 전환, 스티커가 많은 프로젝트를 오갈 때의 메모리, 긴 필기 재생과 내보내기 싱크를 확인한다. 같은 ID의 자막이 겹치는 투명 MOV는 실제 출력 프레임도 대조한다.
- [ ] **EMOTXT1227** — 424에서 영문·숫자 입력 중 미리보기 반영 확인(PAD424QA01). iPad에서 텍스트 스티커와 말풍선을 추가한 뒤 한글 조합·삭제·줄바꿈·붙여넣기 중 미리보기와 선택 범위가 즉시 바뀌는지 확인한다. 등장 효과 첫 프레임, 다른 항목 선택, 한 번의 실행 취소, 저장 후 재열기와 내보내기도 대조한다.
- [ ] **EMOXFM1227** — 424에서 글자 스티커 우하단 확대 확인(PAD424QA01). iPad에서 스티커·자막 스티커·말풍선·도형·손글씨를 선택하고 네 모서리 크기 조절, 회전 손잡이, 두 손가락 확대·회전·이동과 한 손가락 전환이 지연이나 튐 없이 이어지는지 확인한다. 격자·잠금·재생·작은 항목·화면 가장자리, 한 번의 실행 취소, VoiceOver, 저장 후 재열기 및 조절점 없는 실제 내보내기를 대조한다.
- [ ] **STKGRD1227** — 424에서 그리드 표시 행을 눌러도 메뉴가 닫히지 않고 영상이 재생됐다. 수정본에서 켜기·끄기와 재생 상태 유지 실기기 재검증 필요. 424에서 12개 분류 전환과 분류당 15개 버튼 확인(PAD424QA01). iPad에서 겹침 1~5개와 6개 이상인 구간의 경계, 확대·전체 타임라인의 색, 중첩 선택과 길이 조절을 확인한다. 가로·세로 캔버스에서 그리드 4·8·16칸, 이동 중 중심 스냅, 조정 후 복귀, 끄기와 실행 취소를 확인한다. STKST1227C의 iPad 전체 보기·43개 분류 전환과 새 입체 풍선·네온사인·레트로 픽셀의 밝고 어두운 배경 가독성을 확인한다. 392장과 기존 프로젝트 스티커가 저장·재열기 후 유지되고 그리드가 내보낸 영상에 보이지 않는지 확인한다.
- [ ] **EMOTRM1227** — iPad 423에서 짧은 이모티콘 양끝 조절, 중첩 팝업의 뒤쪽 항목 선택·편집 및 실행 취소 확인 완료. 별도 프로젝트 저장 후 다시 열어 길이 복원을 확인한다.
- [ ] **DUPCAP1226 / DUPUI1226A / EMOTRM1227** — iPad 423에서 BMW 740의 22:10.31 중복 경고에 타이밍 안내가 사라진 것을 확인했다. DUPGAP1228 적용 후 연속 80% 경계와 완전 일치, 0.5초 이하 경고, 무음 삭제 시 앞 자막만 연장, 느린 경계 드래그와 실행 취소를 확인한다. 별도 복제본으로 자동 자막을 생성해 인식 경계의 반복 제거와 다른 화자·고유 문구 보존을 원음과 대조한다.

- [ ] **ENDGAP1226 / 2026-12-25–26 iPad Pro checks** (installed build):
  - `ENDGAP1226`: open `BMW 740.finalier`, scrub playhead to the trailing
    silent subtitle (and jump with `>>`) → focus stays on the trailing silent
    segment instead of snapping 6 segments earlier or to the preceding caption.
  - `HWSFX1226` / `HWASMR1227`: on iPad, listen to all seven presets,
    especially chalk. Compare Pencil and finger contact, slow turns, dots,
    holds and pen lifts with playback and a saved export. Check overlapping
    drawings, speed changes and silence with writing sounds disabled.
  - `CHPBLK1226`: chapter list Edit/Delete and memo popup respond cleanly
    without triggering background play/pause.
  - `TRNSRT1226`: multi-language auto-translation saves tracks, search field
    text is readable across light/dark themes, and `"SRT 번역자막 내보내기"`
    exports `<title>.srt` / `<title>_<lang>.srt` files.
  - `EMOHW1226` / `HWDOCK1226` / `MKRLST1226` / `STTSYN1226` / `EDTDWN1226` /
    `EXTSUB1226` / `DEVBUG1226` / `CLPDEL1226` / `RIPTRM1226` / `ARWNAV1225` /
    `EXPCRS1225`–`EXPBGC1226` / `PERF20X1226`: emoticon trim arrows,
    handwriting empty-row prompt & settings, marker list at `22:28.40`,
    cut-aligned STT dedup, arrow navigation + empty-segment unification,
    first-clip extend & clip-subtitle linking, ripple lengthen, and large
    background burned export OOM/disk/cancel.

#### 2B. iPhone (before iPhone ships, `FEAT-035`)

- [ ] **THEMEQ1227** Repeat the contrast checks in portrait and landscape.
  Verify project export scrolls in short windows, VoiceOver Escape closes it,
  and switching video off disables the target without losing the selection.
  Run `PhonePopupInventoryUITests.testProjectExportTargetFollowsIncludeVideoAndRetainsSelection()`.

- [ ] **ASCPRV1227** Capture the shipping iPhone and Duo editor in Korean
  and English before placing previews. The 1920 × 886 library cuts show iPad UI.
- [ ] **FEAT-002** iPhone editor: first pencil tap keeps the keyboard, key
  column, top bar, tool dock, sheets, landscape, VoiceOver, popups.
- [ ] **BUG-004** iPhone and iPad side by side.
- [ ] **PV-003** burned-subtitle lane; **PV-005** iPhone media; a ≤ 6 GB
  iPhone for **PV-009**; **CANVENC1201** reopen on iPhone.
- [ ] Verify the staged media check after the iPhone filename label hides, including a mismatched fixture (`PATH1229A1`).
- [ ] Re-point the four iPhone-era audit scripts (`RB-002`).

#### 2C. Distribution (after 2A is green on one candidate)

- [ ] **PRVSWP1227** After release, check playback in order (01 then 02, 29.5 s each) in Korean
  for `ko` and in English for the other 17 localizations.
- [ ] Owner to verify the `W7` privacy disclosures for 424. Version
  submission alone does not verify the declarations.

### 3. Evidence checklist per run

Exact SHA and dirty state · device ID/model/OS · version and build readback ·
selector and xcresult counts (every requested selector) · log path ·
recording path · observed behavior, automation and owner-finger evidence kept
apart. Report each surface separately.
