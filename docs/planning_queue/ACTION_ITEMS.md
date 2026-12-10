# ACTION_ITEMS

Only durable unfinished outcomes belong here, a few lines each with a pointer.
Live shift state comes from the current request and current-session evidence;
candidate-specific gates belong in the active release note; contracts belong in
`docs/product_behavior/` and `docs/project_reference/boundaries/`; proof methods
belong in repository skills. Remove an item when its outcome is complete. Git
retains completed history and the longer earlier wording of every item
(`git log -- docs/planning_queue/ACTION_ITEMS.md`).

"Source done" below means the code and focused tests are in `main`; it never
closes a physical gate. The first section, "Development plan by phase", is the
order of work; the last section, "Remaining work and physical-device tests",
is the owner's checklist by device.

## Development plan by phase

This section is the order of work. The sections after it hold the detail of
each item, by ID. It is written so that a small model can follow it without
knowing the history: read the phase you are in, do its steps in order, and
stop where a step says OWNER.

- A phase starts only when its "Start when" line is true.
- Inside a phase, do the steps top to bottom. Do not skip ahead to a later
  phase because it looks more interesting; feature work is frozen until
  Phase 1 is done (`W15`).
- **AGENT** = an agent can do this alone and prove it. **OWNER** = only
  대표님 can do or decide this; prepare everything, then ask as multiple
  choice. **HANDS** = needs a finger, Pencil, eye or ear on the real device;
  an agent may prepare and run the automated part, but the box stays open.
- When a step is finished and proved, delete its line here and in its item,
  in the same patch that records the proof.

### The loop for any one item

Do these nine steps for every item, in this order. Do not invent another order.

1. `git status --short --branch`. Other sessions work in the same folder;
   files you did not change are theirs. Leave them alone.
2. Open the item below by its ID and read every line of it. Open the report
   it points to (`ios/Reports/<ID>/result.md`) if there is one.
3. Open `docs/project_reference/CODEMAP.md`, find the row for the area, and
   write down the owner files and the focused tests. Edit only those files.
4. Pick a ten-character ID for the work (letters and digits, for example
   `SCRBCH1202`) and create `ios/Reports/<ID>/result.md` with five headings:
   Cause, Solution, Acceptance criteria, Evidence, Remaining gates.
5. Write the test first, or with the change. Run it once **with the fix
   switched off** and see it fail; then with the fix and see it pass. A test
   that never failed proves nothing.
6. Build and test under the lock, with all output on the external volume:

   ```sh
   source ios/Scripts/build_lock.sh
   taption_build_lock_acquire || exit 1
   # ... the xcodebuild or script for this item ...
   taption_build_lock_release
   ```

   Use `ios/Scripts/build_simulator.sh` for simulator tests,
   `ios/Scripts/build_xcode27_device.sh <udid>` for a device Debug build and
   `ios/Scripts/check_release_stack.sh` for the Release stack gate. Flags and
   volume rules: skill `taption-validate-change`, "Build safely".
7. Open the xcresult and check that **every selector you asked for is in
   it**, with its pass or fail. "0 tests ran" is not a pass.
8. Write the numbers and file paths into `result.md`. Update the item in
   this file: remove what is now proved, keep what is still open.
9. Run `PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py`
   and `git diff --check`. Report in Korean: result first, then evidence,
   then what remains. Do not commit, push or upload unless the owner asked.

### What past runs taught (apply every time)

Each line is something that already went wrong here once.

- **A busy Mac lies about speed.** With several sessions the load average is
  50–200 (`uptime`). Builds take 40 minutes instead of 10, UI tests time out,
  and timing numbers mean nothing. Run long work in the background, run a
  timing test alone, and write the load next to every number.
- **The simulator hides device crashes.** Its main stack is 8 MB; the iPad's
  is 1 MB. A deep SwiftUI view chain crashed on the device and passed in the
  simulator. Run `check_release_stack.sh` on the final tree before any upload.
- **Give the stack gate its own DerivedData.** A shared one failed with a
  damaged module cache. Set `TAPTION_STACK_GATE_DERIVED_DATA` to a new empty
  folder on the work volume and `TAPTION_STACK_GATE_SIMULATOR` to an iPad
  simulator UDID.
- **A TestFlight build is not automatically an App Store build.** Build 383
  was exported internal-only and App Store Connect refused it with 409. The
  export option is now fixed and tested; after an upload still read the
  build's eligibility before promising a review
  (`docs/project_reference/TESTFLIGHT_PIPELINE.md`).
- **UI tests on the iPad need the passcode once.** After a device restart the
  first XCUITest shows "Enable UI Automation" and waits for the passcode.
  Only the owner types it. If the log says "Timed out while enabling
  automation mode", nothing ran: report it and stop, do not retry.
- **Unit tests cannot run in the test host on a device.** `TaptionTests`
  loads only inside the real app (`com.taption.studio`). Running them on the
  iPad replaces the owner's app binary, so it needs a data backup and the
  owner's yes first. UI tests use the separate `Taption Tests` app
  (`com.taption.studio.tests`) and are safe.
- **A red UI test is often the test, not the app.** Three "product failures"
  were a drag in the wrong direction, a tap under a floating toolbar and a
  `<` that should have been `<=`. Read the failure line and the screenshot
  before touching product code. Say "harness" or "product" in the report.
- **Big files do not copy to the device.** One 13 GB file fails after a long
  wait. Keep each test file to a few GB.
- **Never `git add .`.** A broad add once put another session's files into a
  commit. Add each path of your own patch by name.
- **Do not fix a compile error by changing dependencies.** Read the full
  compile command instead. A build once shipped with package versions nobody
  chose; uploads now use `-onlyUsePackageVersionsFromResolvedFile`.
- **A first claim can be wrong.** Several review findings were withdrawn
  after reading the source again. Check a finding in the current file before
  writing it down, and say so plainly when it turns out wrong.

### Stop and ask the owner (multiple choice, recommendation first)

- Anything that leaves the Mac: commit, push, merge, TestFlight upload, App
  Store Connect change, relay deploy, a real provider call that costs money.
- Anything in the owner's name: age rating, review contact, territories,
  content rights, privacy label, price, passwords, API keys, the iPad passcode.
- Anything that touches the owner's app or data on a device: installing over
  FINALiER, running unit tests on the iPad, deleting any file you did not
  create in this run.
- A product choice the item marks "owner": `W8`, `W12`, `W13`, the choices in
  `PERSONALIZATION_AI_DESIGN.md` section 9.

### Phase 0 — Submit the first public release (iPad, paid)

**Start when:** now. **Items:** `RB-002`, `PV-004`, `W2`–`W4`, `W7`, checklist 2C.

State 2026-12-02: 00.03.78 (385) is on TestFlight (VALID/VALID,
`ios/Reports/TestFlight/00.03.78-385.json`) and attached to App Store
version 00.03.78 through the API (readback
`ios/Reports/FREREL1201/build385_readback.json`), price Free. It replaces
384. Nothing in this phase needs new code.

1. OWNER: on the App Store Connect web page enter age rating, App Review
   contact, territories, content rights, App Privacy ("diagnostics,
   collected, not linked") and the review notes. The corrected notes text is
   in `ios/Reports/FREREL1201/result.md`.
2. OWNER: install 385 from the TestFlight app on the iPad and open it.
3. AGENT, after step 2: read back the installed version and build with
   `xcrun devicectl device info apps --device <udid>`; write it in the
   report. This proves install only.
4. OWNER: `W3` Korean description, keywords and subtitle (draft:
   `ios/Reports/REL1116ALL/appstore_ko_draft.md`); `W4` the public site and
   the support mailbox; `W7` PostHog "Anonymize IPs" and the privacy page.
5. OWNER: press Submit for Review on the web.
6. If review rejects: copy the rejection text into
   `ios/Reports/<new ID>/result.md`, fix only what it names, and go through
   "Next candidate" below.

**Next candidate (only if app source changes):** freeze writers →
`ios/Scripts/validate_version.sh` → full unit suite on the final tree →
`check_release_stack.sh` → cut the version (`taption-release-version`) →
`ios/Scripts/build_testflight.sh --authorized` (owner's word needed) → read
eligibility → attach. Never upload a tree whose tests you did not run.

**Done when:** the App Store status is "Waiting for Review" or later.

### Phase 1 — Prove the candidate on the iPad

**Start when:** the iPad is wired and unlocked. Runs beside Phase 0.
**Items:** `PV-006` → `PV-001` → `RB-003` → `PV-003` → `PV-004` (this order
is the release gate), then `PV-011`, `RB-004`, `BUG-007`, `BUG-010`,
checklist 2A.

1. AGENT: read `/tmp/device-queue.md`. If the last iPad line is open, wait.
   Append your own line; append a closing line when done.
2. AGENT: run the automated pre-pass in the `Taption Tests` host. The
   script is `ios/Reports/IPDXCU1201/run.sh` (`all` builds, then runs the
   known-good set and the basic editing set). It kills the run if the owner's
   app is ever launched. Expect 40–90 minutes on a busy Mac.
3. AGENT: for every failed test decide harness or product (see "What past
   runs taught"). A harness fault: fix the test only, rerun that selector. A
   product fault: open a `BUG-` item with the failure line, the screenshot
   and the log path; do not patch product code inside the verification run.
4. HANDS (owner): work down checklist 2A in gate order with the owner's long
   project and real speech. Keep a screen recording and the newest
   `TaptionLogs-*.txt` for each box.
5. AGENT, after each owner session: pull the log, find the rows the box
   names (for `PV-006`: join `waveform_surface_state` with
   `materialization_window_resolve` by `retained_page_generation`), write the
   result under the box's ID, and remove the box only if the log and the
   owner's observation agree.
6. `RB-003` leftovers need two devices or a full disk (iCloud conflict, real
   ENOSPC, external volume relink). Ask the owner which to run or accept.

**Done when:** every 2A box in the gate order is removed with evidence, or
the owner accepts a named gap in writing in the item.

### Phase 2 — Close the open bugs and device follow-ups

**Start when:** Phase 1 gate order is done. **Items:** `BUG-002`, `BUG-003`,
`BUG-004`, `BUG-006`, `BUG-008`, `PV-002`, `PV-005`, `PV-007`–`PV-010`, the
"In source, open gates only" list (`FEAT-001`, `-002H`, `-009`, `-012`,
`-014`, `-017`, `-022`, `-029`, `-030`, `COL003F295`), `W8`, `W13`.

How to work this phase: most items are already in source and wait for one
observation. Do not rewrite them. For each one:

1. Read the item. Write down the single observation that closes it (for
   example `BUG-003`: "the visible rows equal the one
   `video_info_metadata_reconciled` event of the same popup session").
2. Look for an existing `testPhysical…` UI test that makes that observation
   (`grep -n "func testPhysical" -r ios/TaptionUITests`). If one exists, run
   it in the test host (Phase 1 step 2 method).
3. If none exists and the observation is a log row, add a UI test that
   performs the steps and asserts on the row. If it needs a human sense
   (listening, look, VoiceOver), it is HANDS: put it on the owner's list.
4. Measurement items (`PV-005`, `PV-009`, `BUG-002`) need representative
   media on the device. Stage it under a request-owned folder, each file a
   few GB, and record what was substituted.

Order inside the phase: `BUG-010` and `BUG-006` first (they can lose the
user's place), then `PV-002` and `PV-003` (what the user exports), then the
rest by how often the surface is used.

**Done when:** each listed item is removed or reduced to an owner choice.

### Phase 3 — First update: AI assist and the Pro subscription

**Start when:** the first release is approved and the owner lifts the freeze.
**Items:** `FEAT-031`, `BUG-009`, `FEAT-028` Phase 1 leftovers, `W9`, `W10`,
`W12`.

Build order, smallest safe step first. Each step ships dark (not reachable in
Release) until the last one.

1. AGENT — on-device only, no network: Scribble candidate chips from the
   existing proofreading runtime. Inputs are already there
   (`ContextCorrectionProposal` in `TaptionSpeechPolicy/AIAssist/`). Show
   chips for the focused caption; accepting one is a proposal applied as one
   undo step. Test: accept → text changes once; undo → original text.
2. AGENT — Pencil zigzag wiring (`ZIGZAG1130`): a Pencil capture view over
   the timeline feeds `PencilStrokeClassificationPolicy`; a zigzag gives a
   frame range (`scrubFrameRange`) → `candidates(_:coveredBy:)` → one commit
   and one undo when the Pencil lifts. Register the owner in
   `FEATURE_BOUNDARIES.md` and `CODEMAP.md` first. The default action is an
   OWNER choice (`W12`); build it behind a setting so either answer works.
3. OWNER: relay inputs (`W9`): Apple root certificate, Team ID, bundle ID,
   environment, and approval for D1, secrets (`CHALLENGE_SECRET`) and deploy.
4. AGENT, after step 3: `wrangler dev` and a real D1 migration locally;
   `node --test` in `tools/finalier-ai-relay/` must stay green; then one
   physical-device App Attest round trip against the deployed Worker.
5. AGENT — in the app: the relay transport as a second implementation of
   `ExternalAITransport` (the only file that names the host), a consent
   store, a result store. Reuse `AIAssistCallGate`, `AIAssistResponseCache`
   and `AIAssistFailurePolicy`; do not write a second gate.
6. AGENT — check provider retention terms and prices from the providers' own
   pages before any real call, and write them in the report with the date.
7. OWNER (`W10`): real Claude key check, iCloud Keychain on two devices;
   then settle the `BUG-009` model-id comparison against the real response.
8. AGENT — Pro subscription (StoreKit): design record in
   `docs/product_behavior/` first, then entitlement checks that fail open to
   the on-device features. Help, privacy answers, review notes and authored
   Korean copy land in the same batch that opens the AI tab.

Rule for every AI step: the AI returns a proposal on a revisioned snapshot;
the user accepts it; it applies as one undo step; a stale snapshot is
refused. No code path lets an AI result edit the timeline by itself.

**Done when:** the batch passes simulator and physical Pencil/Scribble proof,
the stack gate, and App Review.

### Phase 4 — Foundations that later features stand on

**Start when:** Phase 3 has shipped, or the owner reorders.
**Items:** `FEAT-013`, `FEAT-005`, `FEAT-006`, `FEAT-007`, `FEAT-024`,
`FEAT-016`, `PERF-001`.

1. `FEAT-013` first, because every later feature adds state. One wave = one
   feature's state moved out of `ContentViewModel` into its own store, with
   no behavior change. Per wave: list the properties and methods; move them;
   keep forwarding accessors; run the full unit suite; **search the tests for
   the old file path** (`sourceText(`, `sourceSlice(`) and re-point the pins;
   run the stack gate (moving `@Published` changes stack depth). Timeline
   core is never moved, only split into files, and has one writer.
2. `FEAT-005` Transcript: add the immutable record beside Subtitle (engine,
   model hash, word timing, confidence, speaker, VAD source). Write it once
   at recognition publish; never mutate it. Start by deriving nothing from
   it; prove save/reopen round trip in `.finalier`; then move one reader
   over at a time.
3. `FEAT-006` Review queue: one list type for findings, fed first by the
   checks that already exist (lint, damage scan, overlap). Add CPS, line
   length and gap checks as pure functions with tests. The queue only
   navigates and proposes.
4. `FEAT-007` and `FEAT-024` plug into that queue as proposal producers.
5. `FEAT-016` accessibility goes surface by surface; each surface needs a
   VoiceOver pass on a device (HANDS).
6. `PERF-001` only with an installed model to prove the hand-written loader
   equal to the macro; otherwise leave it.

**Done when:** each item's contract is in `docs/project_reference/boundaries/`
and its tests are in the full suite.

### Phase 5 — Personalization and the later external-AI phases

**Start when:** the owner says "PERS1201A01 착수" (for `FEAT-032`) and
Phase 4 step 2 is in source. **Items:** `FEAT-032`, `FEAT-028` Phases 2–6,
`FEAT-015`.

1. `FEAT-032` follows the stage order in
   [`PERSONALIZATION_AI_DESIGN.md`](../product_behavior/PERSONALIZATION_AI_DESIGN.md)
   section 7. Stage 1 (collect pairs on the device, schema v2, noise filter)
   uses no network and is useful alone: do it first and ship it alone.
   Extend `WordCorrectionRecognitionBaseline` and
   `CorrectionSuggestionAccumulator`; do not build a second baseline.
2. Before any upload stage: the owner's choices in section 9 (key
   derivation, login provider, scope), a new privacy label, account deletion.
3. `FEAT-028` Phase 2 (batch polish) needs a new polish schema and app-side
   chunking; the v1 envelope is translation-only and capped at 500 cues.
   Send chunks in order, apply in order, keep the whole run as one proposal.
   Core and tests are in source (`ios/Reports/BYOA1204P2/result.md`); UI and
   one-Undo apply too. Left: see the screen, real key check, opening the AI tab.
   Phase 3 (translation review of the active track) core and a DEBUG-only
   section in the translation tab are in source
   (`ios/Reports/BYOA1204P3/result.md`); apply is saved and is one Undo
   step (Redo applies it again). The redraw token of the preview and
   timeline now follows the translated text (unit-tested). Left: see the
   screen (apply, Undo and Redo each redraw), real key check, Release gate.
4. `FEAT-015` translation tracks derive from the Transcript snapshot and
   never overwrite the source.

**Done when:** each shipped stage has its consent screen, Help entry, privacy
answer and a device proof.

### Phase 6 — iPhone release (the paid step)

**Start when:** the owner schedules it. **Items:** `FEAT-002`, `BUG-004`,
checklist 2B, `RB-002` (price and the four audit scripts).

1. HANDS: checklist 2B on a physical iPhone.
2. AGENT: set `TARGETED_DEVICE_FAMILY` back to `"1,2"` for the app target;
   re-point the four iPhone-era audit scripts named in `RB-002`; rerun them.
3. AGENT: fix the relaunch flake in `PhoneSurfaceScreenshotUITests` /
   `PhonePopupInventoryUITests` ("start-ch2 never became ready") before
   trusting iPhone screenshots.
4. OWNER: price, screenshots, review notes.

**Done when:** one candidate passes 2A and 2B and is approved.

### Phase 7 — New capabilities

**Start when:** Phases 4 and 6 are done. Order: caption motion (`FEAT-008` →
`FEAT-023` → `FEAT-020` → `FEAT-021`), then export and handoff (`FEAT-010` →
`FEAT-003` → `FEAT-004` → `FEAT-018`), then audio and voice (`EXP-002`
decides the provider → `FEAT-011` → `FEAT-025` → `FEAT-026`), then the other
experiments (`EXP-001`, `EXP-003`, `EXP-004`). `FEAT-036` (on-device
sticker image generation) is outside this order: it starts only on the
owner's separate word.

For each: write the design record in `docs/product_behavior/` and register
owners in `FEATURE_BOUNDARIES.md` before any code; build the data model and
its save/reopen round trip first, the preview second, the export third; one
immutable packet must drive preview, reopen and export so they cannot
disagree. Experiments stay in their own worktree, default Off, until device
evidence exists. A voice or model feature needs code, weight and output
licences proved separately before it enters the app.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- Source done. The only open gate is the installed-candidate physical motion
  proof owned by `PV-006`.

### RB-002 — Cut the first public candidate (iPad-only, paid upfront)

- Release plan (owner, 2026-12-06, `RESUB1206`): **paid upfront**, all
  features, no in-app purchase; replaces the 2026-12-01 launch-free plan
  (`FREREL1201`). Help and App Store copy say so; the owner sets the price in
  App Store Connect (read 2026-12-04: KR 22,000원, US$14.99). Resubmission
  candidate 00.03.79 (387, `FREREL1205`, VALID 2026-12-06); 386 was cut but
  never uploaded. 00.03.80 (388) adds the speed slider and in-place clip
  reorder for TestFlight only.
  `isPaidUpfrontApp` stays `true` (it unlocks every feature).
- The app target is iPad-only (`TARGETED_DEVICE_FAMILY = 2`); the
  `Taption Tests` host keeps `"1,2"` for iPhone measurement. iPhone source
  stays in `main`; project data stays lossless across both devices. The four
  iPhone-era audit scripts (`audit_device_surface_release_scope.py`,
  `audit_paid_public_release_surface.py`,
  `write_app_store_text_submission_packet.py`,
  `write_app_store_support_page_artifact.py`) still expect "iPad and iPhone"
  and stay as they are until the iPhone release (owner, 2026-11-16).
- Candidate state 2026-12-01: 00.03.77 (383), cut in `157c384b4`, uploaded
  to TestFlight and verified VALID/VALID
  (`ios/Reports/TestFlight/00.03.77-383.json`, `FREREL1201`). Its install
  from TestFlight on the iPad is unchecked. Full unit suite and the Release
  stack gate passed on this tree. 383 was exported TestFlight-internal-only
  and App Store Connect refused it for review (409), so 00.03.77 (384), same
  app source, was cut in `8fb903cf0` with the export fixed, stack gate passed
  at 896 KB, uploaded VALID/VALID (`00.03.77-384.json`) and attached to the
  App Store version 00.03.77 (price Free). Submission waits on the owner's
  App Store Connect entries: age rating, review contact, territories, content
  rights, App Privacy.
- Before the next upload, on the final tree: the full unit suite and the
  Release stack gate (`ios/Scripts/check_release_stack.sh`). On `327bd125f`
  (2026-12-01) both ran: 8556 Swift Testing passed; XCTest 673 with 3 codec
  failures that pass on a quiet Mac (`codec3`); the stack gate passed at
  896 KB (`ios/Reports/PROPTS1130/result.md`). Rerun on the cut tree.
- Review submission waits until the candidate is checked on the iPad. Korean
  App Store description, keywords and subtitle: the draft is
  `ios/Reports/REL1116ALL/appstore_ko_draft.md`; enter and save only after
  the owner logs in and says so. Price, build selection and review notes need the owner's word; a paid
  app needs the Paid Apps agreement active in App Store Connect.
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
  N/A). The owner read both packets in `ios/Reports/KORRD1126A/` and the
  approved fixes are in `main`.
- Remaining: seeing the copy on the installed candidate (shipping UI, Help
  and tutorial, recovery/error, model lifecycle, privacy/consent,
  accessibility), then a same-candidate zero-missing report.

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
- Never seen on a device (`ios/Reports/REL1116ALL/result.md`): a portrait and
  a variable-frame-rate export, a pause while the result is being saved to
  Photos, and the unsaved background result offered for save or delete when a
  new export starts.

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
- App Store Connect state 2026-12-01 (`FREREL1201`, read and written through
  the API): app name FINALiER; version string 00.03.77 with build 384
  attached; price Free (was US$14.99 / ₩22,000); 18 localizations with
  description, keywords and URLs; screenshots for en-US and ko. Still empty
  and owner-only on the web: age rating, App Review contact, territories,
  content rights, App Privacy, review notes. The owner submits on the web.
- Problem reports go to PostHog (`BGXPOS1126`): change the App Store privacy
  label to "diagnostics collected, not linked", align the public privacy page
  with Help slide 8, and decide PostHog "Anonymize IPs" and the
  screen-recording guidance wording (owner).
- Usage analytics through the PostHog SDK (`PHG1208A01`, bridge directive in
  `pickle-bridge/inbox/`; `ios/Reports/PHG1208A01/result.md`; owner changes for
  App Store Connect in `ios/Reports/PHG1208A01/asc-changes.md`):
  - OWNER: every checkout that builds a release needs
    `ios/Config/PostHog.local.xcconfig` with the project key (git-ignored).
    Without it the build has no key: analytics stay off **and problem reports
    cannot be sent**. `testflight_preflight.sh` and `archive_testflight.sh`
    stop when the file or its value is missing.
  - OWNER: before the first build with this change is submitted, add "Product
    Interaction — analytics, not linked" (and the Analytics purpose on
    diagnostics) to the App Store privacy label, and update the review notes
    and the public privacy page; drafts are in the result file.
  - Decided (owner 2026-12-08): Settings > System has "Send Anonymous Usage
    Statistics", on by default; off stops sending at once and is kept across
    launches. The problem-report sentence now speaks only of the report.
  - DEVICE: one run on a physical iPad with the key: `app_open` once, three
    `screen_view` events, one export with `feature_used` and `perf`, one
    problem report; confirm in PostHog that no file or project name arrived.
- Legacy name in files the user sees (`ios/Reports/DEVTRI1129/result.md`):
  the diagnostics export names (`TaptionLogs` folder, `TaptionLogs-*.txt`,
  `TaptionSupport-`, `TaptionFinalCutExport-`) and two Settings sentences.
  Renaming touches about 50 references and existing iCloud folders; owner
  choice.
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

- Superseded 2026-12-05 (`LAYDRG1205`): Clip Edit mode has no entry button any
  more, so the mode checks below cannot be run. The replacement is the
  in-place clip reorder check in checklist 2A.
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
  clips at the start; also backgrounding during a run and resuming, and the
  hidden-clip edits (split, join, trim, reorder, undo, silence cut) from
  `ios/Reports/REL1116ALL/result.md`.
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

### PV-011 — Hand checks of the 00.03.70–00.03.75 fixes

- Source and simulator evidence exist, and several have an automated iPad
  pass; each still needs the owner's hand, eye or ear on the iPad. The boxes
  and steps are in "Remaining work and physical-device tests" 2A; evidence is in
  `ios/Reports/<ID>/result.md`.
- IDs: `QUEPRJ1129`, `SEGEDT1130`, `SILSHR1130`, `PROPTS1130`, `WAVJMP1129`,
  `SPLFST1130`, `SPDSLD1205`, `SOLGAP1127`, `LAYJMP1127`, `KAO1125A01`,
  `ART1125A01`, `SPKLAN1128`, `JAM1125A01`, `KBF1127A01`, `REVFIX1128`,
  `AUTORN1130`, `BGXPOS1126`, `AIASST1128` (Fillers and Silences popup).
- `VADCAN1128` (handoff 2026-11-30): a speech analysis that started before an
  edit can still apply after it, and the progress indicator disappears; the
  cancel fix passed its simulator tests and the negative check 2026-12-01;
  no device run and no Photos-reattach overlap check yet.
- `DEVTRI1129` closed 2026-12-01: all three trackpad UI tests pass on the
  iPad; the failures were test harness (drag direction, a start point under
  the floating text toolbar), not the app (`ios/Reports/IPDGAT1130/result.md`).

## Bug

### BUG-002 — Similar-speaker A/B quality on a device

- Source done: the harness needs an explicit built-in or FluidAudio engine and
  paired ground truth, and scores after permutation matching.
- Run both engines on the same two-similar-voice media and labeled sidecar on
  one candidate. Close only when each log proves the requested engine ran,
  measurement is complete and subtitle text/order/ids/timing stay exact.
- `FNR1207A01` (bridge, in `pickle-bridge/inbox/`, Cartesia Ink cloud STT;
  owner 2026-12-08: option B, beta and opt-in in this version;
  `ios/Reports/FNR1207A01/result.md`):
  - Done in source: the engine core, the Settings > AI > Providers section
    (user key, opt-in switch with the transfer confirmation), the per-send
    prompt on the Auto Caption menu and the run wiring with the on-device
    fallback. Mock tests only; no live call was made.
  - Open: a live call, a UI test of the section and the prompt, and the
    owner's App Store Connect changes in `ios/Reports/FNR1207A01/asc-changes.md`
    (merged with the PostHog list). `AppStoreProductPageCopy.swift` still says
    "Media stays on the device" and "does not upload user media": change it
    together with the store entry.
  - Pre-existing: `AutoCaptionSettingsUITests/testSaveRestoresAfterReopenAndRelaunchAndReportsChanges`
    fails on `origin/main` too (2026-12-08, simulator), and 17
    `BatchCaptionQueueUITests` need fixtures this simulator does not have.
  - OWNER: approval for one live call (Cartesia credits), and the dashboard
    rate check. Cartesia may train on inputs unless the account opted out;
    zero retention is Enterprise only.
- `FNR1206A01` (bridge, in `pickle-bridge/inbox/`, owner 2026-12-06) rides on
  this run: the WhisperX stage table is confirmed from source
  (`ios/Reports/FNR1206A01/result.md`, interim, 2026-12-08); its device part
  adds word and caption boundary error against a hand-timed reference, peak
  RSS, RTF, thermal state, cancel, offline and first-download time to the
  two-engine run. Not started: the owner is told before a device is used.
  Media and labels needed are listed in that report.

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

- Measured, no change warranted (`ios/Reports/BUG006/result.md`,
  `ios/Reports/BUG6ME1126/result.md`): `TaptionApp.init`, the `betaDeviceTest*`
  probes, the batch worker model and the `Task` properties not cancelled in
  `deinit`.
- Fixed in source: the deferred E5RT purge after Clear cache runs off the
  main thread. Open: iPad launch timing after Clear cache.
- Open: the unordered main-queue write of `localPlayheadFrame` in
  `TimelineViewportCanvas` is a plausible stale materialization window after a
  stop+seek in one turn. The diagnostic
  `timeline_deferred_playhead_write_reordered` (`PLHPRB1126`) is in source;
  on the iPad 2026-12-01, 20 Play → far canvas seeks (stop plus seek each)
  logged 0 reorders and every seek landed on target (IPDGAT1130 `plhprb2`).
  Ruler/clip taps and the keyboard jump are still a hand check. A naive guard
  risks the frozen-initial-window bug.
- Accepted: a run in flight outlives the editor model
  (`ContentViewModelReleasedModelRunTests`, `withKnownIssue`).

### BUG-007 — Keyboard does not return after Hide on the owner's iPad

- Owner report: after Hide, the keyboard does not return on the owner's iPad
  with the pencil (`ios/Reports/RTNKEY1104/`).
- 2026-11-30: `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce`
  passed on the iPad with the software keyboard (`ios/Reports/IPDGAT1130/`
  Run 3). The simulator failure is the hardware-keyboard path: Hide only
  minimizes the keyboard and editing stays, by owner decision
  (`KEYBOARD_INPUT_SCENES.md`, `ios/Reports/HIDEXT1130/result.md`).
- Open: the owner's Pencil hand check.

### BUG-008 — Open findings from the 00.03.65/66 code review

Review of `4e810452e..71bf06696`; the fixes are in `main`
(`ios/Reports/BUGFIX1118/result.md`). Measurements and their limits:
`ios/Reports/PRF1125B08/result.md`.

- Open, device: the playhead handle's `.onDisappear` ends a scrub early if the
  view is rebuilt mid-scrub; judge it with the cancel scenarios
  (`taption-device-handoff`). Source read 2026-12-01: the playhead is
  fixed at the viewport centre (`FixedCenterPlayheadScrollPolicy`), so a
  handle drag never carries it out of view (a first claim that a drag past
  the panel edge unmounts it was wrong). The handle unmounts only when the
  whole overlay does: `EditorCanvasView+Widgets.swift` mounts it only while
  the waveform and subtitle widget frames are known, so a layout change
  mid-drag (rotation, keyboard, panel resize) is the trigger. The gesture is
  gone then anyway, and the recovery commits the last scrub frame
  (`playhead_handle_drag_interrupted reason=disappeared`). No such row in any
  device log so far.
- Open, negligible: `FinalierProjectStore.publishQueues` keeps one queue per
  package path for the process lifetime.
- `BLB1125H02` on the iPad 2026-12-01: republishing an unchanged 350 MB blob
  takes 51–63 ms with the hash memo, 262–301 ms without.
- `MRMANI1126` passed on the iPad 2026-12-01 (2/2).
- `QUESAV1126` on the iPad 2026-12-01: a no-change save of a 50-item queue
  takes 25 ms (was ~690 ms).
- `CAP1126S01` (fixed, iPad 0/300 failures): its 50–150 ms ctime retry runs
  only off the main actor (audit 2026-12-01).
- Smart-cut peak memory on the iPad 2026-12-01: +8 MB (145 → 153 MB), 0.8 s,
  for the keyint-30 fixture and +66 MB, 3 s, for keyint-300 (450 re-encoded
  frames) (`SMCMEM1201`); the simulator's +680 MB was its software codec.
- Not run: the `BetaDeviceTestRunner` model-storage assertions (iPad Test
  Console, touches real model folders); an in-app Small download at the
  pinned revision.

### BUG-009 — Open findings from the 2026-11-30 code review

Fixed with tests: an unverifiable entitlement payload no longer zeroes a paid
entitlement; the relay lock release is owner-scoped
(`ios/Reports/RELAY1130/result.md`); a seek after Play drops the pending
`play_progress_check` instead of logging a false "not advancing"; a Keychain
read error is reported in the connection section instead of shown as "no
key"; `/v1/challenge` is a stateless signed challenge that writes nothing
(owner choice 2026-12-01; the Worker needs a `CHALLENGE_SECRET` secret at
deploy). Two first claims were wrong: a concurrency refusal counting in the
per-minute quota is the tested design (`test/gate.test.mjs` "a refusal costs
nothing"), and the progress check is already dropped at the end of the media.
Accepted (owner 2026-12-01): the relay month budget check and its update can
race, so spend can pass the cap by at most the calls in flight (one per device,
each with capped output). No reservation step is added; revisit if the cap
becomes a hard billing limit.
Open:

- `ExternalAIClaudeTransport.outcome` requires the returned model id to equal
  the requested one exactly; confirm against a real API response before
  loosening or keeping it.

### BUG-010 — Play does nothing after recognition (`PLYSTT1129`)

- Cause not found; the simulator does not reproduce it. The diagnostic
  `play_progress_check` names the cause in the log when it happens again on
  the iPad (`ios/Reports/PLYSTT1129/result.md`).

### BUG-013 — Holding the scissors acted as a tap (`IPDXCU1201`)

- Seen by the owner's finger and by XCUITest. On a still finger SwiftUI's drag
  sample arrives only at touch-up, so the 0.5 s hold saw no active press. Fixed
  in source: the native touch starts the press. The simulator hold test failed
  before the fix and passes with it. iPad basic12: the hold switched the target
  and the next tap opened the split popup. iPad `head1205` (2026-12-05,
  `2ceb1065b`): eraser hold switched the target, play hold opened the speed
  picker, the timing-align tap passed (`ios/Reports/IPDXCU1201/result.md`).
  Open: the frame-step hold (fast scan) on the iPad.

### BUG-014 — A ruler tap added no marker (`IPDXCU1201`)

- Owner decision 2026-12-03: a short ruler tap adds a marker; a drag scrubs as
  before. Fixed in source: the scrub overlay, which covers the ruler, now
  reports a short, still touch. Passed on the simulator 2026-12-04
  (`sim1204ui`). iPad drag and tap passed 2026-12-04 (`noon1204`).
- Hold-to-delete measured on the iPad 2026-12-05 (`CVRHLD1205` `hold1205`,
  `testPhysicalRulerMarkerHoldDeletesMarker`): after a 1.0 s hold the same
  spot still opened the marker with memo `HOLD014`, so a hold deletes
  nothing. The ruler hint and two Help lines (`help.json`) still promise it;
  deleting works through the memo popup's Delete button.
- Owner decision 2026-12-05: implement hold-to-delete. In source
  (`CVRHLD1205`): the scrub overlay has a long-press recognizer (0.45 s,
  8 pt); a still hold on the ruler within 22 pt of a marker deletes it
  (`TimelineRulerMarkerTapPolicy.holdTarget`,
  `WaveformPanelView` `onScrubSurfaceHold`). Unit proof 2026-12-09 on
  `227727991` + the fix (iPad simulator, `unit-1209`): 8 of 8
  `TimelineRulerMarkerTapTests` pass; with the fix disabled
  `stillHoldReportsTheTouchedFrameOnceAndIsNotATap` and
  `holdDeletesOnlyTheMarkerUnderIt` fail (`unit-1209-nofix`). Open: iPad run
  of `testPhysicalRulerMarkerHoldDeletesMarker` (needs the owner at the iPad
  for the UI-automation passcode; `holdfix-ipad` executed 0 tests).

### BUG-015 — Selection sweep did not open the selection popup on the iPad (`CVRHLD1205`)

- `testPhysicalSubtitleSplitThenCoverOverwritesNeighbor` fails at its cover
  step (basic13, night1, head1205, hold1205). Its 0.55 s hold is Reorder
  under `SUBTITLE_SEGMENT_UX_SCENARIO.md` item 2, so the old gesture is
  wrong; but a quick sweep from the centre of a 256 pt cue to 40 pt past its
  end (`hold1205`) also opened no `popup.subtitle_selection_actions`; the log
  shows only `subtitle_row_selected`. Not yet known whether this is the
  harness (aim, neighbour kind) or the product. Next: run the same sweep on
  the simulator with the touch logged by `segmentSweepSelectionGesture`, then
  decide. The test is unchanged in source.

### BUG-016 — Auto caption stays at 3 % on the iPad (`STT3PC1206`)

- 3 % is "model preparation started". Two causes, both fixed in source: the
  run inherited the passive prewarm's optional-work gates (heat, open edit,
  critical interaction), and a cold model load (289 s for Large v3 in the
  2026-11-29 log) published no progress or status text.
- Open: the owner's 2026-12-06 occurrence (more than five minutes at 3 %) is
  not attributed, because the iPad log could not be pulled. On the next
  occurrence read `whisper_menu_model_prepare_waiting` in the log: it names
  the touch gate, heat, edit state and the prewarm task. A touch gate that
  never clears is not fixed. `ios/Reports/STT3PC1206/result.md`.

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

- **LAYDRG1205 unified clip drag and timeline layers** (record
  `docs/product_behavior/TIMELINE_LAYERS_DESIGN.md`,
  `ios/Reports/LAYDRG1205/result.md`): stage 1 (hold a clip body to reorder
  in place, Clip Edit entry removed) is in source with simulator unit tests
  only; the gesture itself has never run on a device (checklist 2A). Stages 2
  to 5 (kit format, sound lanes, overlay lanes, polish) are not started. Ask
  the owner free or Pro before stage 3. Magnet release factor is ported with
  stage 3.
- **CTR1208A03 FluidAudio 0.18.6** (`ios/Reports/CTR1208A03/result.md`): the
  pin is 0.18.6 with the `Diarizer` trait only (the default `TTS` trait
  bundles GPL-derived data and must stay off). Simulator proof: same speaker
  labels as 0.15.5 on the proof clip, 110 focused tests passed. Open: Release
  device build size and main-stack gate; Neural Speaker Model download,
  verify, run and delete on a physical iPad, and an upgrade from an install
  made with 0.15.5 (checklist 2A).
- **CTR1208A03 Cohere Transcribe, optional engine, beta**
  (`ios/Reports/CTR1208A03/result.md`, `measurement.md`, `plan.md`; owner
  2026-12-08: Nano and 2.0, subtitle times from speech sections with the limit
  stated): in source with mock tests, and measured with the real models on the
  Mac on 2026-12-09 (FLEURS dev, 50 sentences each: Korean CER Nano 6.68 % /
  2.0 5.86 %, English WER 4.65 % / 3.70 %, Japanese CER 3.00 % / 1.72 %; Nano
  0.59 GB, 2.0 4.28 GB). Open, each after telling the owner first: everything
  on an iPad (speed, memory, heat, the 2.0 gate on 8 GB and 12 GB devices,
  download, verify, delete, a run; checklist 2A); real footage with background
  sound and several speakers; the app's full Whisper pipeline on the same
  clips for a like-for-like comparison; a sentence crossing a 35 s window seam
  still shows as two lines; Help text from `docs/help_backlog.md`; App Store
  description review. Simulator check 2026-12-10 (result.md stages 4 and 5):
  the section moved to the Auto Caption tab under the model list (owner
  2026-12-09; shown in Release, the AI settings category stays closed); Nano
  download, cancel, verify, choose and delete, one Korean Auto Caption run
  with Nano and the fallback event passed by UI test; a Cohere run now starts
  without the default engine's model. Still open: when Cohere fails and no
  default model is installed the fallback run fails with its reason instead
  of offering the download; App Store description and review note (owner).
- **CANVENC1201 canvas export and BOKKI HEVC settings** (ADR
  `docs/product_behavior/CANVAS_EXPORT_ENCODER_DESIGN.md`,
  `ios/Reports/CANVENC1201/`): physical export proof (checklist below);
  Final Cut/third-party transform mapping not verified.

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
  iPad/iPhone role matrix before hiding any advanced surface; items B and C of
  `ios/Reports/CUTGAP1112/iphone_ui_audit.md`. Not part of the first paid
  release (`RB-002`).
- **FEAT-002H Help tutorial** (`HelpTourCatalog`; `HLPLND1103`, `HLPTUT1106`):
  hands-on iPad pass of the first start, every chapter and the Help popup in
  light theme, plus VoiceOver; nine shortcut-practice steps need a physical
  keyboard; the iPad rerun of the step-2 gesture test has not run; measure the
  cost of `tutorialAnchors` updating `ContentView` state while the tour is
  hidden before changing it.
- **FEAT-009 Media Manager** (`ios/Reports/MEDMGR1104/`): managed-blob removal
  (no package API), proxy copy as a user action, Photos relink, external SSD
  proof, byte-level copy progress. `MEDFIX1128` (in source; unit tests and the
  Locate check passed on the iPad): open are the on-screen refusal messages
  for an audio-only file and for a record whose copy exists, a copy
  interrupted before publish, duration/FPS validation of an audio record, and
  everything on iPhone.
- **FEAT-012 Support diagnostics export** (`SUPDGN1104`, `BGXPOS1126`): the
  report now sends to PostHog (owner, 2026-11-26); email route removed, iCloud
  Upload hidden, Share File kept. Open: physical Send read back in PostHog,
  share proof, the failure alert in airplane mode; the privacy label and page
  are in `PV-004`.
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
  `pickle-bridge/done/2026-11-25-1017-kaomoji-picker.md`): browse
  `KaomojiLibrary.json` v2 (452 single-line items, 10 categories) by category
  and Korean tag, insert at the subtitle cursor; plain subtitle text that
  survives SRT export/import; CC BY 4.0 attribution in the third-party notices.
  In source (`ios/Reports/KAO1125A01/result.md`). 2026-12-08: a bundled
  kaomoji no longer raises the "Contains a bracket" warning and keeps its own
  `…` under the ellipsis hygiene rule; the bridge directive is answered and in
  `pickle-bridge/done/`. Open: the iPad box, an
  owner or legal read of the dataset's folk-tradition position, Korean tags
  in an English UI, no picker with a hardware keyboard.
  - Typed search (`KAOSRC1208`, owner decision 2026-12-08), in source: with
    the picker open, a word typed on the same keyboard is the search word. It
    is typed into the subtitle, shown in the picker's tag row, matched against
    kaomoji text, tags and category names (text art: name, tags, category),
    and replaced by the pick. No second text field: one would take the
    keyboard from the subtitle and end the edit. The owner kept this form
    2026-12-08 and added: closing the picker without a pick takes the typed
    word out of the subtitle again (`KAOCLR1208`, in source,
    `ios/Reports/KAOCLR1208/result.md`). Not covered: the picker closing
    because editing itself ended. Open: the iPad box below.
- **FEAT-030 Feature-phone multi-line text art** (`ART1125A01`, bridge
  `pickle-bridge/done/2026-11-25-1028-featurephone-art.md`): an art tab in the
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
  - 2026-12-08: checked against the directive on `92d5b8cbc`. All 26 arts keep
    their shape in the burned-in raster (simulator, compared with a plain
    CoreText drawing). A text-art caption no longer raises the prose warnings
    (length, speed, line count, canvas wrap, bracket, repeat, dash, linguistic);
    a too-short duration is still reported. The directive is answered and in
    `pickle-bridge/done/`.
  - `ARTSRT1208` (2026-12-08), in source: the same SRT warning is in the
    completion notice of the Final Cut Pro bundle (zip with an SRT sidecar),
    the translation SRT export and the queue's SRT output, only when the
    exported captions hold text art (`ios/Reports/ARTSRT1208/result.md`). Not
    covered: the FCPXML + SRT export without the bundle, and the SRT a batch
    auto-caption run writes for each video, which has no completion notice.
  - Decided (owner 2026-12-08): text art uses the bundled D2Coding only;
    monospaced fonts the user imported are not offered. The 26 arts are drawn
    to D2Coding's cells.

### In progress — Mac, iPhone and iPhone Duo support (`MACCAT1205`)

- **FEAT-035 Multiplatform support.** Owner decisions 2026-12-05: the
  resubmission stays iPad-only; then Mac by Mac Catalyst, iPhone, and the
  foldable iPhone Duo by update; one purchase for every device with the price
  unchanged (this supersedes the US$19.99 iPhone step in `RB-002` and 2B).
  Design, slice states and stages:
  `docs/product_behavior/MULTIPLATFORM_SUPPORT_PLAN.md`. In `main`: Catalyst
  slices for AOM, WebM and the waveform runtime, and the slice scripts. Open:
  finish the dav1d, WebRTC APM and cut-analysis slices, then enable Catalyst
  on the app target **on a branch only** and fix the compile errors. No
  TestFlight or review build may enable Catalyst or another device family
  before the owner schedules it.

### In progress — local model beyond translation (`QWNOPN1208`)

- **FEAT-037 Local Qwen3 as the default subtitle corrector.** Owner decisions
  2026-12-08: open the downloaded local model beyond translation; it is the
  default for spelling and English spelling correction; with no model the
  dictionary-based check runs as before and the correction screen points to
  the download (about 1 GB, no automatic download, no bundling); local
  correction is public first while Claude polish and the Settings AI tab stay
  closed. Plan and unit list: `ios/Reports/QWNOPN1208/plan.md`.
  - In source: the polish runtime on the local model and the second pass of
    the proofreading scan (word proposals on the existing marked-word surface,
    applied only when picked).
    The proofreading popup says so in one line and, with no model, points to
    the download (authored Korean).
    Whole-line proposals for spacing and punctuation show as a dotted
    underline at the spot to fix; the popup compares the two lines with Accept
    and Ignore (owner 2026-12-09, no "accept all").
  - Accepting a suggestion or editing a cue clears the marks of that cue
    only; the cue is checked again alone (dictionary rules at once, the local
    model after a three-second pause). A change that rewrites more than twelve
    cues drops their marks without a new model run.
  - Open: whole-line proposals beyond spacing and punctuation for
    spacing and punctuation; low-confidence cue review; the personal adapter
    in correction; the Claude / on-device choice inside the closed AI tab.
  - Device gate: real quality, speed, heat and memory of the 1.7B model after
    recognition on an iPad. Not measurable without a downloaded model. The
    seven-step owner checklist is in `ios/Reports/QWNOPN1208/result.md`.

### Not started — domains and data

- **FEAT-032 Personalization AI pipeline** (`PERS1201A01`, bridge
  `pickle-bridge/inbox/2026-12-01-pers1201a01-personalization-pipeline.md`):
  shared base model plus a per-user LoRA adapter learned from (first automatic
  caption, final edit) pairs. Design only; nothing starts before the owner
  says "PERS1201A01 착수". Architecture, owners, stage order, risks and the
  owner's open choices:
  [`PERSONALIZATION_AI_DESIGN.md`](../product_behavior/PERSONALIZATION_AI_DESIGN.md)
  (`ios/Reports/PERSARCH12/result.md`). The 2026-12-01 source check found the
  recognition baseline (`WordCorrectionRecognitionBaseline`), repeated-edit
  promotion (`CorrectionSuggestionAccumulator`) and the transport/consent
  layer (`ExternalAITransport`, `ExternalAIConsentStoring`) already in source,
  so those are extended, not rebuilt.
  Owner 2026-12-08: stages 0-1 of the directive are in source (base-model
  table gate, pair schema v2 and noise filter in the package and the Mac
  trainer, worker field, key vault and file encryption, delegation envelope
  format; PRs 45-49); the feature stays off and nothing is collected or sent. Unit list
  and progress: `ios/Reports/PERS1201A01/plan.md`, `result.md`. Still the
  owner's word: relay deployment, GPU or credit use, sending real pairs,
  review submission, turning automatic collection on. Outside this
  repository and not done here: the Mac studio default base model
  (`Ai-Subtitle-Studio`, Llama 3.1 8B to Qwen3 1.7B).

- **FEAT-036 On-device sticker image generation** (`STKR1202A01`, bridge
  `pickle-bridge/done/2026-12-02-stkr1202a01-ondevice-sticker-roadmap.md`,
  owner 2026-12-02): generate simple sticker images inside the app on the
  iPad, offline, with no always-on server. Registered only; nothing starts,
  including model research, before the owner's separate word. Same layer as
  `FEAT-032` (after-launch work). Shape given by the directive: an
  open-weight base model with a licence that allows commercial use (licence
  rechecked when candidates are chosen), a sticker-style LoRA trained on a
  cloud GPU that runs only while training, Core ML conversion and
  quantization, the model shipped as a data file, generation on an iPad Pro
  M2. Not allowed: distilling closed-weight models, training on API output
  before the terms are checked, an always-on GPU server. First step when
  started: two or three base-model candidates compared by licence, Core ML
  convertibility and measured iPad speed, reported to the owner before a
  choice. Separate from `FEAT-034` (text stickers and decoration, which draw
  bundled art and generate nothing). Phase 7 rules apply: design record,
  `FEATURE_BOUNDARIES.md` owners, and code, weight and output licences
  proved separately (`ios/Reports/STKR1202A01/result.md`).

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

### External AI (BYOA) — Phase 1 in source, later phases not started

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
    - **In `main` (`22867e344`, source + simulator tests,
      `ios/Reports/BYOA1130P1/result.md`)**: `Core/Release/ExternalAI/`
      (shared `ExternalAITransport`, Claude user-key transport with a free
      model-lookup check, synchronizable Keychain store, per-project consent
      off by default), the Providers-tab section in
      `UI/Release/Features/ExternalAI/` and the `ContentView` hookup of the
      saved project package. Registry: Claude enabled; ChatGPT, Gemini, Muse,
      Pickle listed but disabled. Sends no subtitle text.
    - **Owner decision 2026-11-30**: the AI tab opens in the release batch,
      once review materials, privacy answers and Help are ready, not before.
      Until then it stays closed in Release (DEBUG-only
      `-FinalierExternalAIConnectionPreview` reopens it).
    - **Open**: a real-key check and iCloud Keychain sync on two devices by
      the owner; an on-screen check of the section; a Release build and stack
      check; the model-id finding in `BUG-009`; App Review,
      privacy answers, Help and review notes for the batch that ships it.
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
    subscription in the version after the first public release (none in the
    first public release); Deepgram receives only consented extracted audio
    after a per-send summary; the relay is a new FINALiER-only
    `finalier-ai-relay` Worker with the BOKKI modules copied and pinned.
  - **Done (source + simulator tests)**: Project
    menu → Fillers and Silences popup (`UI/Release/Features/AIAssist/`,
    bridge `ContentViewModel+SpeechCleanup.swift`). Candidates from VAD and
    captions, preselected cut candidates, a drag across the candidate strip
    selects what it covers by 30%, one cut = one undo step, a stale plan is
    refused. In `main`; simulator tests pass. Physical iPad check open
    (`PV-011`).
  - **Candidate stripes on the timeline (`STRIPE1201`, owner choice
    2026-12-01: keep after the popup closes)**: in source with behavior
    tests; physical look open (checklist below).
  - **Next, on-device only (no policy change)**: Scribble candidate chips
    from the existing proofreading runtime. The Help entry is in `main`
    (`help-clip-cut-editing-slide-5`).
  - **Pencil zigzag (`ZIGZAG1130`, policy in `main`, package tests only)**:
    `PencilStrokeClassificationPolicy` and `scrubFrameRange`. Open: the
    Pencil capture view, timeline wiring to `candidates(_:coveredBy:)` with
    one commit and one undo on lift, owner registration in
    `FEATURE_BOUNDARIES.md`/`CODEMAP.md`, the default zigzag action (owner),
    threshold proof with a real Pencil, the remaining stroke intents
    (`ios/Reports/ZIGZAG1130/result.md`).
  - **Relay (`RELAY1130`, `tools/finalier-ai-relay/` in `main`, local tests
    only)**: gate order, App Attest assertion check, context-check v1
    contract, pinned BOKKI modules; `node --test` 113/113 with the 2026-11-30
  review fixes and the stateless signed `/v1/challenge` (2026-12-01). Not deployed, no secret, no network. The App Attest
    registration verifier has run only against test-generated chains and
    Apple's documented sample. Open before deploy: the Apple root
    certificate, Team ID, bundle ID, environment and validation categories
    from the owner; a physical-device round trip; `wrangler dev` and a real D1
    migration; the remaining primary-source checks and design deviations in
    `ios/Reports/RELAY1130/result.md`; the relay findings in `BUG-009`; the
    owner's approval for D1, secrets and deploy.
  - **Then, in the app**: the relay transport (the only file naming the
    host), consent store, result store, and the policy/audit/privacy/Help
    updates.
  - **Deepgram STT engine choice (`STTENG1130`, branch
    `feat/stt-engine-selection-1130`, not in `main`; owner 2026-12-05: keep
    the branch, do not merge yet)**: three commits from 2026-11-30 (`d52d05a0b`,
    `c30c7a7cd`, `8d5d11b65`). Settings → Speech card 자동/Whisper/Deepgram,
    `STTEngineRoutingPolicy` (auto = Whisper, then Deepgram after a failure),
    `DeepgramSTTClient`/`DeepgramSTTContracts`,
    `ContentViewModel+DeepgramRecognition`/`+STTEngineRouting` with the
    per-send consent summary, three test files, and a second relay at
    `server/finalier-ai-relay/`. Never built or tested (no app build, no
    simulator/device run, no real Deepgram call). Before merging:
    1. Port the Deepgram route, budget stop and per-device caps into
       `tools/finalier-ai-relay/` instead of adding `server/finalier-ai-relay/`
       (one relay; its App Attest gate duplicates `RELAY1130`).
    2. Rebase on `main` (47+ commits behind on 2026-12-05): conflicts in
       `ContentView.swift`, `Language/screens/settings.json`, the generated
       catalog/strings (regenerate) and the removed `test.md` (move its line to
       §2A below).
    3. Keep the Deepgram choice hidden until the Pro release (cloud AI is
       not in the first public release); build, run the three test files and
       the routing/caption-track tests, and pass the Release stack gate
       (`ContentView.swift` gains ~90 lines).
    4. Measure Whisper vs Deepgram on a 1-min and a 20-min source
       (`ios/Reports/STTENG1130/result.md` on the branch).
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

### In progress — text stickers and decoration (`FEAT-034`, `TXTDCR1205`)

- **FEAT-034 Text stickers and decoration.** Owner decided 2026-12-05: shared
  package for FINALiER and BOKKI Editor, stages 1 to 3 together (handwriting
  included), Fluent Emoji, a tab inside the subtitle style panel. Contract and
  stage list: `docs/product_behavior/TEXT_STICKER_DECOR_DESIGN.md`; evidence:
  `ios/Reports/TXTDCR1205/result.md`; Help notes: `docs/help_backlog.md`.
  Separate from `FEAT-008`/`020`/`021`/`023` (motion of the subtitle words
  themselves). Timeline bars wait for the multi-layer timeline (`LAYDRG1205`).
  In source 2026-12-08 (save/undo, on-video editing, tab, 60 Fluent emoji,
  My Stickers, caption to sticker, handwriting, burned export); open: photo
  cutout and animated stickers, sticker pack export/import, stickers that
  follow a caption's later edits, keeping stickers aligned after a cut, and
  the device check in the list below.

### Not started — audio and voice

- **FEAT-011 Limited audio lanes and voice synthesis**: Original, Narration,
  AI Voice and Music/SFX lanes (lane model and drawing now belong to
  `LAYDRG1205` stage 3, `TIMELINE_LAYERS_DESIGN.md`); non-destructive effects; providers behind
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

## Housekeeping

- Owner request 2026-12-02: nine merged, clean worktrees and twelve merged
  branches were removed. Owner choice 2026-12-05 (W14): local branches
  `design/finalier-raycast` (was `fc2f8baae`, in main) and
  `claude/affectionate-albattani-cd7a34` (was `13dfc9911`; same content in main
  as `f22b9e010`, `345f02ede`) were deleted; both worktree folders were already
  gone. Later the same day (owner "워크트리 정리", "브랜치도 정리"): the
  `design-raycast` worktree was removed after its uncommitted work was saved
  to `ios/Reports/DSGNRC1201/design-raycast-uncommitted/` (patch verified to
  reproduce the five files); local `design/finalier-raycast-on-linear` and
  five merged remote branches (`chore/retire-allows-multi-pass-diagnostic`,
  `feature/cn8l4e2q7v-nle-project-cache`, `feature/cut-runtime-1.3.4`,
  `fix/export-progress-heartbeat`, `fix/nle-seek-preview-cache-cap`) were
  deleted. Kept: `feat/stt-engine-selection-1130` (see `FEAT-031`).
- `ios/Packages/TaptionVideoOutputKit/Package.resolved` is untracked and must
  not be committed.
- `LAYDRG1205`: Clip Edit mode is unreachable but its presentation code is
  still in the tree: `ClipReorderTouchpadView` and
  `ClipReorderThumbnailProvider.swift`, the `clipReorderModePresentation`
  branches in `VideoTimelinePanels.swift`,
  `TimelineLandscapeEditingFrameControls.swift`, `TrackpadSpecialTouchAreaView.swift`
  and `EditorCanvasView*`, the mode callbacks in `TimelineContexts.swift` and
  `ContentView.swift`, the strings `clipReorderModeButtonTitle`,
  `clipReorderModeHint` and the thumbnail-panel titles, and the tests that pin
  them. Remove them in one change with one timeline writer; keep
  `ClipReorderModeCoordinator`, the session engine and
  `ContentViewModel+NLEClipReorderMode.swift`, which in-place reorder uses.
- Work-volume integrity (`IPDSIM1202`, 2026-12-02): three compiled objects on
  `TaptionScratch2` were found damaged in four hours, one of them after it had
  already linked. All work images are HFS+ sparse bundles on the ExFAT
  external drive. The owner's backup `FINBAK1201` on that volume verified
  12,556/12,556 by SHA-256. A second copy is on the internal disk since
  2026-12-04: `~/Documents/FINALiER-Backups/FINBAK1201`, 12,556 files, SHA-256
  lists identical (`RESUB1204A`). Owner choice: whether new build lanes move to
  an APFS image. Before trusting a
  failed link, run the `ld -r` object check in `ios/Reports/IPDXCU1201/result.md`.

## Documentation drift

- None open.

## Remaining work and physical-device tests

The owner's working list (moved here from `test.md` on 2026-12-01; this is the
only file in `planning_queue/`). A box closes only with installed-candidate
evidence from the current session (device log, recording, xcresult); source,
build, install and version readback close nothing. Every line names the same
candidate revision as its evidence, which goes to `ios/Reports/<ID>/`; remove a
line when its proof is recorded there. Proof rules:
[`VALIDATION.md`](../quality_validation/VALIDATION.md); procedure and the
shared-device queue:
[`taption-device-handoff`](../../.agents/skills/taption-device-handoff/SKILL.md).

- Candidate state 2026-12-01: `AppVersion.current` is 00.03.77 (384), cut in
  `8fb903cf0`, on TestFlight (VALID/VALID) and attached to the App Store
  version 00.03.77 (`FREREL1201`). 383 has the same app source but was
  exported TestFlight-internal-only, so it cannot go to review. The iPad
  carries Debug `-O` 00.03.77 (383) installed by cable, not the TestFlight
  binary; lines below that name Debug 00.03.75 (381) were written for that
  build and can be checked on 383/384. The owner's data is backed up at
  `/Volumes/TaptionScratch2/FINBAK1201`.
- The iPad is wired. XCUITest on it needs the owner to enter the passcode on
  the "Enable UI Automation" sheet once per pairing (`IPDGAT1130`). Unit
  tests on the device load only inside FINALiER itself, so they need a backup
  of the owner's data and the owner's approval first.

### 1. Work that is not a device test

| # | Work | Owner / pointer | Needs |
|---|---|---|---|
| W1 | Upload the next candidate: full unit suite to the end and the Release stack gate on the final tree, then TestFlight | `RB-002`, `taption-release-version` | Owner request |
| W2 | See the Korean copy on the installed candidate | `RB-004` | Owner |
| W3 | Enter Korean App Store description/keywords/subtitle (save only, no submission) | `RB-002`, `ios/Reports/REL1116ALL/appstore_ko_draft.md` | Owner logs in to Chrome, says 완료 |
| W4 | Serve `https://bokkiyaw.com/finalier/` and `/privacy/` (both 404 on 2026-12-04); `support@bokkiyaw.com` receives mail; App Store Connect name reads FINALiER | `PV-004` | Owner / hosting |
| W5 | App Store image/video refresh | `PV-004`, `ASOGEN1115` | December 2026; check generation credits first |
| W6 | Decide when to measure timeline performance | — | Mac load average must be low; 50–100 makes timings meaningless |
| W7 | Privacy label "diagnostics collected, not linked", privacy page, PostHog "Anonymize IPs", screen-recording wording | `PV-004`, `BGXPOS1126` | Owner |
| W8 | Owner chose 2026-12-05: rename now. In source (`RESUB1204A`): the iCloud folder is `FINALiERLogs`, packages are `FINALiERLogs-…`, both settings strings say so, and `TaptionLogs-…` packages from older builds are still counted and pruned. `inventory_app_brand.py --check` exits 0 since 2026-12-05 (`CVRHLD1205`): the 18 non-public hits (DEBUG Test Console copy, `Taption-proprietary` licence ids, the catalog signature issuer, two legacy-read prefixes, the tmp folder `TaptionFinalCutExport-`, one type-name false positive) are reviewed exceptions keyed by path and exact text, so a new visible literal in the same file still fails (`ios/Scripts/test_inventory_app_brand.py`, 6 tests; 3 fail on the old script). Left: ships with the next candidate | `PV-004`, `ios/Reports/RESUB1204A/result.md` | Next candidate |
| W9 | Relay deploy inputs: Apple root certificate, Team ID, bundle ID, environment, validation categories; approval for D1, secrets (including `CHALLENGE_SECRET`) and deploy | `FEAT-031`, `BUG-009`, `RELAY1130` | Owner |
| W10 | BYOA: real Claude key check, iCloud Keychain sync on two devices, review notes, privacy answers and Help for the batch that opens the AI tab | `FEAT-028` | Owner (key entry is the owner's) |
| W12 | Decide the default Pencil zigzag action | `FEAT-031`, `ZIGZAG1130` | Owner choice |
| W13 | Jamo typing effect: the owner approved the Help wording 2026-12-05; it is in `help.json` (`help-subtitle-editing-slide-1`, English and Korean). Left: close-restore payload and autosave recovery of an unsaved toggle | `JAM1125A01`, `ios/Reports/RESUB1204A/result.md` | Next candidate |
| W16 | Design layer (`DSGNRC1201`, in main since `cdbc9f951`): the full unit suite ran on `b4016b70e` (9,233: 9,193 passed, 38 skipped, 1 expected failure, 1 timing failure that passed alone). Left: review literal `.semibold` and `cornerRadius` 8/12 values one by one; not every literal is wrong, and timeline core is excluded | `ios/Reports/DSGNRC1201/result.md` | — |
| W15 | Feature freeze: no new feature starts before the release blockers close | `ACTION_ITEMS.md` "Feature" | — |

### 2. Physical-device tests

Prepare once per session: install the candidate, read back version/build, take
the device lock/queue (`taption-device-handoff`), keep a screen recording and the
newest `TaptionLogs-*.txt`. Use the owner's long project and real speech media.

#### 2A. iPad (first public release is iPad-only)

**Release gate order: PV-006 → PV-001 → RB-003 → PV-003 → PV-004.**

- [ ] **STRGBD1206 storage breakdown.** Settings > System > Storage Breakdown:
  every installed Whisper/Qwen/speaker model has its own line, the fixed lines
  (app, Core ML compile cache, caches, temporary files, projects, other) are
  present, and the total is close to iPadOS Settings > General > iPad Storage >
  FINALiER. Settings opens without a stall. Simulator tests passed
  (`ios/Reports/STRGBD1206/result.md`).
- [ ] **LAYDRG1205 in-place clip reorder.** Project with three or more clips
  and subtitles. Hold a clip's name bar 0.4 s: one haptic, a tinted copy
  follows the finger. Drag past a neighbour: clips, waveform and subtitles
  shift live; release: the order stays, one Undo restores it, Redo reapplies.
  Lift and release without moving, and drag out and back: nothing changes and
  no undo step appears. Hold in the left and right fifth of the screen: steady
  scrolling, and a drop after scrolling lands where shown. A short drag without
  the hold still scrubs; trim arrows and transition handles still work. Order
  that breaks a transition: the question appears, Cancel restores. Lock the
  screen mid-drag: entry order returns. Portrait and landscape. The special
  column shows no Clip Edit button and its transition button still opens.
- [ ] **PV-006 retained page and waveform cache.** Settled playback, rapid
  two-way touch and trackpad drag, pinch release, memory-pressure contraction on
  long media: no blank lane, stale raster, frame drift or resolution downgrade.
  Join `waveform_surface_state` with `materialization_window_resolve` by
  `retained_page_generation`; keep cold, memory-hit and disk-hit
  `waveform_loaded` rows with `cache_work_main_thread=false`. Also: nil Metal
  drawable replays once, a byte-limit-dropped buffer is re-prepared,
  backgrounding mid boundary drag or selection move cancels the preview.
  *(closes `RB-001`)*
- [ ] **DSGNRC1201 design layer by eye** (not in the gate order). Home,
  Settings, Help, tutorial and editor on the installed candidate: card and sheet
  corners, flat cards, medium-weight button text. Keep one screenshot of each;
  the saved before/after images predate the Linear colors.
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
- [ ] **STT3PC1206 model loading at 3 %** (first build after 388). Right after
  installing a new build, run 자막 생성 with Large v3. The percentage should
  keep moving during the first minutes and the status line should read
  음성 인식 모델 불러오기. If it stays at 3 % again, leave the app as it is
  and report (`BUG-016`).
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
- [ ] **SILARW1205 silence arrows respond.** On a silence segment at least
  as wide as two arrows, press and drag each arrow: inward shrinks only the
  silence, outward pushes the neighbour like a subtitle arrow, Undo restores.
  The "+" in the middle still adds a subtitle and a hold in the middle still
  moves the silence (`ios/Reports/SILARW1205/result.md`).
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
- [ ] **SPLFST1130 launch logo.** Cold-start FINALiER: the logo pieces join
  without stutter (about 1.2 s) while Home loads behind them, then Home
  appears ready (`ios/Reports/SPLFST1130/result.md`). The
  simulator Release stack gate passed 2026-12-04.
- [ ] **SPDSLD1205 playback speed bar (replaces the PLAYRT1129 hare and
  tortoise).** Not committed; simulator and iPad runs are open. Hold Play for
  1 s: a speed bar appears next to the transport, no hare or tortoise. Slide
  right on it: playback gets faster (up to x4.0); slide left: slower (down to
  x0.1), whatever the trackpad direction setting says. A finger on the bar must
  not move the playhead. Listen at x0.5, x2 and x4: voices keep their pitch.
  Hold Play again: the bar hides and the speed stays. Then check that fast
  search (double-tap, hold, drag) and slow search (hold still, drag) follow
  Settings: direction, "Fast Search Maximum Rate" and "Detail Search Rate"
  (`ios/Reports/SPDSLD1205/result.md`).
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
  the kaomoji is unchanged (`ios/Reports/KAO1125A01/result.md`). From the
  build after 388: a caption holding only a picked kaomoji such as `(＾▽＾)`
  shows no bracket warning, and one with `(웃음)` beside it still does.
- [ ] **KAOSRC1208 typed kaomoji search** (build after 388). While typing a
  subtitle with the Korean software keyboard, put the caret in the middle of
  the text, open the smiley picker and type `고양이`: the picker's tag row shows
  the word while it is still being composed and lists cat kaomoji; the word
  also shows in the subtitle and the preview. Tap one: the word is gone, the
  kaomoji sits where the caret was, the keyboard stays and typing goes on.
  One Undo, then another: note what each removes. Same on the Text Art tab
  with `토끼`. Also: an English word, a word with no result, dictation or a
  suggestion bar pick as the word, light and dark, VoiceOver reading the
  search word (`ios/Reports/KAOSRC1208/result.md`).
- [ ] **KAOCLR1208 search word removed on close** (build after 388). Caret in
  the middle of a subtitle, open the picker, type `고양이` and close it with
  its close button: the word is gone and the caret is where it was. Again
  with the toolbar smiley as the close, and again while the last syllable is
  still being composed (`고양ㅇ`). Type on: the text continues at that place.
  Undo after a close: note what it removes. Type a full sentence (over 24
  characters) or a line break with the picker open, then close: that text
  stays. End editing (tap outside) with a word typed: note whether the word
  stays (`ios/Reports/KAOCLR1208/result.md`).
- [ ] **ART1125A01 text art** (next build with FEAT-030). While typing a
  subtitle, open the smiley picker, choose Text Art, filter by category and
  tag, tap an art: it goes in on its own lines with indentation. Check the
  player preview and a burned-in export keep the shape of all 26, also with
  speakers on and a long art in a landscape video. Save and
  reopen the project: spacing is unchanged. Save as SRT: the warning shows and
  reimport keeps the spacing (`ios/Reports/ART1125A01/result.md`). From the
  build after 388: a text-art caption shows no warning mark unless it is on
  screen for too short a time.
- [ ] **ARTSRT1208 SRT warning on other exports** (build after 388). In a
  project with one text-art caption: send to Final Cut Pro as a bundle and
  save the zip, export translation SRT files and save them, and from the queue
  output SRT files. Each completion notice ends with "텍스트 아트는 SRT에서
  모양이 달라질 수 있습니다. 영상에 입힌 자막은 모양을 유지합니다." Remove the art
  and repeat one: the notice is the ordinary one (translation: none)
  (`ios/Reports/ARTSRT1208/result.md`).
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
- [ ] **RESUB1204A diagnostics names and Help line** (first candidate after
  00.03.78). Settings > export logs: the message names iCloud Drive >
  FINALiER > FINALiERLogs, the file there is `FINALiERLogs-<time>.txt.gz`, and
  the old `TaptionLogs` folder is untouched. Help > Edit Subtitles, first item,
  ends with the 타자 효과 sentence (`ios/Reports/RESUB1204A/result.md`).
  unsaved result offered for save or delete when a new export starts
  (`BackgroundBurnedExportJobStore`, unreadable manifest must not delete the job).
  The "Completed 100%" chip leaves the top bar once the video is in Photos or its
  detail sheet is closed (`BGXPOS1126`).
- [ ] **SEGPRO1205 segment look** (first candidate that carries it). On the
  subtitle lane at three zoom steps (close, normal, fully zoomed out), light
  and dark theme: idle segments show no handles, the selected one shows the
  end-cap pair; an idle edge still trims and shows its handle while pressed;
  speaker colour stripe on idle segments and coloured bars when zoomed out;
  silence is dashed and no longer black; the typing-effect glyph sits above
  the left handle and still toggles (`ios/Reports/SEGPRO1205/result.md`).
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
- [ ] **PV-007 Clip Reorder (superseded by the LAYDRG1205 item in 2A; cannot be entered any more).** Slow/fast swipes from selected and unselected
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
- [ ] **CANVENC1201 canvas in the exported video.** On a 1:1 or 9:16 canvas
  with Custom scale and a dragged position, export the burned video and
  compare one exported frame with the canvas preview (left/right and up/down
  match); frame count, FPS and subtitle timing equal the source; the file is
  HEVC with a keyframe every second (`ffprobe`). Speed Cut with the same
  canvas shows the not-applied notice and exports the original picture.
  Reopen the project on the iPhone: same placement.
- [ ] **FEAT-034 decoration (`TXTDCR1205`).** Subtitle style panel, 꾸미기
  tab: add a text sticker, an emoji and a shape; drag, pinch and rotate them
  on the video (snap to centre); undo/redo each; write with Apple Pencil and
  check that 쓴 그대로 재생 replays the strokes; turn a caption into a sticker;
  keep one in 내 스티커 and relaunch. Reopen the project, then export a burned
  video and compare a frame with the preview. Note whether the panel hides
  the video while the tab is open.
- [ ] **CTR1208A03 Neural Speaker Model on FluidAudio 0.18.6.** On the iPad:
  download, verify, run and delete the model; on an install that already
  holds the model from a 0.15.5 build, update and run without downloading
  again; speaker labels on the owner's two-voice media match the previous
  build (`ios/Reports/CTR1208A03/result.md`).
- [ ] **CTR1208A03 Cohere Transcribe (Beta).** Auto Caption menu > Auto
  Caption tab, under the model list: download Nano on device storage and a
  real network, cancel once, turn it on, run Auto Caption on real footage and
  read the subtitles and their times; note speed, peak memory and heat; the
  fallback line when the model is missing; the 2.0 row on an 8 GB and on a
  12 GB or larger iPad; delete frees the space; upgrade an install that holds
  the 0.15.5 speaker model; Release build main-stack gate before upload. Tell
  the owner before the first download. The simulator checks of 2026-12-10
  close none of this.

#### 2B. iPhone (not in the first public release; do before iPhone ships)

- [ ] **FEAT-002 iPhone editor.** First pencil tap keeps the keyboard, key
  column, top bar, tool dock, bottom sheets, landscape, VoiceOver, popups.
- [ ] **BUG-004** on one iPhone and one iPad side by side.
- [ ] **FEAT-028 translation review section.** Same Debug flag, a project
  with a finished translation track and the per-project switch on: 번역 탭
  shows "AI로 번역 검토", the summary, progress, the rewrite checklist; apply
  changes only the translation, the original subtitles stay; one Undo
  brings the previous translation back and Redo applies it again, and the
  preview and timeline show each state (`ios/Reports/BYOA1204P3/result.md`).
- [ ] **PV-003** burned-subtitle lane on iPhone hardware.
- [ ] **PV-005** on iPhone media; 6 GB or smaller iPhone memory for `PV-009`.
- [ ] Re-point the four iPhone-era audit scripts and price to US$19.99 when
  iPhone ships (`RB-002`).

#### 2C. Distribution (after 2A is green on one candidate)

- [ ] **PV-004** App Store Connect, owner on the web (`FREREL1201`). Done
  through the API: price Free, version 00.03.77, build 384 attached. Still to
  enter: age rating, App Review contact, territories, content rights, App
  Privacy ("diagnostics, collected, not linked"), review notes (corrected
  text in `ios/Reports/FREREL1201/result.md`).
- [ ] Install 384 from the TestFlight app on the iPad and launch it; internal
  group visibility is still unchecked.
- [ ] Review submission: the owner submits on the web (owner, 2026-12-01).

### 3. Evidence checklist per run

Exact SHA and dirty state · device ID/model/OS · version and build readback ·
selector and xcresult counts (match every requested selector) · log path ·
recording path · observed behavior, with automation and owner-finger evidence
kept apart. Report each surface separately.
