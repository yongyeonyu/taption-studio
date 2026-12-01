# IPDGAT1130 — iPad 자동 점검 묶음 (owner away, 2026-11-30)

Task (from the manager session): run every pending iPad-only check in
`ACTION_ITEMS.md` / `test.md` that needs no hands, on the wired iPad Pro 12.9
(6th gen) `00008112-000964980E45401E`, from the working tree as it is.

Verdict: **no device test ran.** The host build succeeded, but every
XCUITest attempt stopped at the iPad's "Enable UI Automation" passcode
prompt, which only the owner may answer. Items 1–4 were not run by rule.
Simulator fallback (owner's word, 2026-11-30): the item 1/3/4 unit selectors
passed 27/27 on a simulator; the BUG-007 UI test failed at its own
precondition in both hosts (stale selector) until the tree picked up the
selector fix in `b2103b90a`; the rerun (`sim3`, owner's request 19:4x KST)
passed the precondition and the keyboard did dismiss, but the subtitle
editing surface stayed open after one Hide tap (`TaptionUITests.swift:8012`):
**simulator FAIL on the product step**, first real BUG-007 observation.
Nothing here closes a `test.md` box:
`test.md` closes boxes with installed-candidate evidence, and this run uses the
Debug `Taption Tests` host (com.taption.studio.tests).

## Source state

- HEAD `fd890129b` plus the uncommitted 00.03.75 (381) tree (43 dirty paths,
  `build-source-state.txt`). Nothing under `ios/Taption`, `ios/TaptionTests`,
  `ios/TaptionUITests`, `docs`, `Language` was edited by this run.
- Device: unlocked (`passcodeRequired: false`), `available (paired)`. Installed
  before the run: FINALiER 00.03.75 (381) in com.taption.studio (Debug build
  installed over by SILSHR1130), Taption Tests 00.03.72 (378) in
  com.taption.studio.tests. The owner's app was not installed over, launched
  or read.

## Method

`run.sh` (this folder): waits for `/tmp/device-queue.md` and the build lock
(`build_lock.sh`), then `build-for-testing` of scheme `TaptionPhysicalUITests`
(`Taption Tests` host, `-O`, `COMPILATION_CACHE_ENABLE_CACHING=NO`,
`SWIFT_ENABLE_COMPILE_CACHE=NO`, `-onlyUsePackageVersionsFromResolvedFile`) in
the existing lane `/Volumes/QUEHDR1125/dd-dev-wired` (same flags as
WAVJMP1129), then one `test-without-building` per item with
`TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID=com.taption.studio.tests` and the fixture
already in the host container (`Documents/test/wired-synthetic-180s.mp4/.srt`).
A watcher kills xcodebuild if the log shows com.taption.studio being launched
or if the work volume drops under 3 GB. `TMPDIR` and DerivedData on
`/Volumes/QUEHDR1125`; `LLVM_CAS_MAX_MAPPING_SIZE=4294967296`.

## Items 1–4: unit tests — NOT RUN on the iPad (rule: test host only)

Items: (1) `TaptionTests/BatchCaptionQueueStoreTests/missingRequiredManifestReportsExactPath()`
(MRMANI1126, BUG-008); (2) QUESAV1126 50-item queue save timing; (3)
`SubtitleEditSequencePropertyTests`, `SubtitleDamageScanPropertyTests`,
`FiniteDomainPolicyProofTests`, `SubtitleEditScalingMeasurementTests`
(`ios/TaptionTests/Property/SubtitleEditPropertyTests.swift`); (4)
`SubtitleBasicEditInvariantSweepTests`, `SilenceRowShrinkLocalTrimTests`,
`EditorModalInputBlockPolicyTests`.

Status: **not run (규칙상 미실행)**. Manager decision 2026-11-30: option A
below is not allowed without the owner's backup and approval; the installed 381
build is the one the owner will check SEGEDT1130 on and stays as it is.

### Why the unit tests cannot run in the `Taption Tests` host

- The unit-test bundle `TaptionTests` is hosted by the shipping app target:
  `ios/taption.xcodeproj/project.pbxproj` lines 864 and 886 (Debug and
  Release) set
  `TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Taption.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Taption"`
  with `BUNDLE_LOADER = "$(TEST_HOST)"` (lines 849/871). On a device the
  bundle therefore loads only inside com.taption.studio; the generated
  xctestrun of scheme `Taption` records `TestHostBundleIdentifier =
  com.taption.studio` (`/Volumes/QUEHDR1125/dd-dev/Build/Products/Taption_Taption_iphoneos27.2-arm64.xctestrun`).
- The `Taption Tests` app (com.taption.studio.tests) is a separate target
  whose Swift module is `Taption_Tests` (product `Taption_Tests.swiftmodule`
  in `dd-dev-wired/Build/Products/Debug-iphoneos`). The unit tests
  `@testable import Taption`, so even a hand-edited xctestrun pointing at
  `Taption Tests.app` would fail to load (symbols of module `Taption` are
  absent). The `Taption Tests` and `TaptionPhysicalUITests` schemes list no
  unit-test testable (only `TaptionUITests.xctest`).
- Fixing this needs a project change (a second unit-test bundle or a
  `TEST_HOST`/module change), which this run was not allowed to make.
- Precedent: every earlier iPad unit-test run (MRMANI1126 `run_device.sh`,
  PKG015F504, QUESAV baseline QCP1125S03) installed the Debug `Taption.app`
  over the owner's FINALiER and ran inside com.taption.studio.

### Option A (if the owner allows it later): what it takes

1. Back up the com.taption.studio container first, as SILSHR1130 did
   (`devicectl device copy from` of Documents/project, Library/Preferences,
   Application Support …; SILSHR1130: 4,213 files with sha256, under
   `/Volumes/QUEHDR1125/backup/<ID>-finalier-<UTC>`). SILSHR1130's whole
   cycle (backup + Debug build + install over + launch) took 73 min
   (2026-11-29T23:33Z → 2026-11-30T00:46Z) on a loaded Mac; the backup
   itself is the smaller part, the build the larger.
2. `build-for-testing` of scheme `Taption` (Debug, `-O`,
   `SWIFT_VERSION=5`, Lifetimes flags, `COMPILER_INDEX_STORE_ENABLE=NO`) in
   `/Volumes/QUEHDR1125/dd-dev` (MRMANI1126 `run_device.sh`); then
   `test-without-building` with the selectors, which installs the Debug
   `Taption.app` (293 MB) over FINALiER 381 and runs the tests inside
   com.taption.studio. The tests write only their own temporary folders in
   that container, but the app binary in the owner's slot is replaced; the
   owner's SEGEDT1130 hand check then needs 381 (+ fixes) reinstalled.
3. Time: incremental build 10–40 min depending on load, tests 2–5 min,
   plus the backup. The work volume has ~6.8 GB free; the dd-dev lane
   already exists (4.3 GB) and would be reused.
4. Item 2 cannot run even then: the QUESAV1126 50-item timing was a
   temporary test deleted after that run (`timing.txt` is its only trace);
   the current tree holds no such test and this run may not add one.

## Build (source/build surface only)

- `device-build.log`: `** TEST BUILD SUCCEEDED **` (line 28052), 04:43–04:49Z,
  incremental in `dd-dev-wired`; product `Taption Tests.app` 00.03.75 (381),
  `Package.resolved` untouched (`-onlyUsePackageVersionsFromResolvedFile`).
  Work volume stayed at 6 GB free. This is compilation/signing proof only.

## Item 5: BUG-007 `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` — DID NOT RUN (unmet precondition)

- `bug007.log` line 50 / `bug007.xcresult`: `TaptionUITests-Runner (8416)
  encountered an error (The test runner failed to initialize for UI testing.
  (Underlying Error: Timed out while enabling automation mode.))`.
  xcresult: total 1, passed 0, failed 1 — the one "test" is the runner
  initialization failure; the selector itself never started, so it does not
  appear in the xcresult.
- Screen at 04:55Z (`ipad-after-run.png`, `devicectl capture screenshot`):
  the system sheet "'XCTest' 앱을 사용하려면 iPad 암호 입력 — Enable UI
  Automation" over the owner's FINALiER (which was already in the
  foreground from SILSHR1130's launch; this run did not launch it).
  `lockState`: `passcodeRequired: false`, so the device is unlocked, but
  UI automation needs the passcode once per boot/trust cycle. Same blocker
  as KBF1127A01 `device-run4` and WAVJMP1129 `device2-*`.
- Rule: no passcode entry, so the device part stopped here. The sheet was
  left on screen (not dismissed). Nothing was installed: the host remains
  Taption Tests 00.03.72 (378) and FINALiER 00.03.75 (381) in their slots
  (readback after the run). The owner's app container was not read.
- Classification: harness / unmet precondition, not a product verdict.

## Item 6: BUG-006 PLHPRB1126 stop+seek — NOT RUNNABLE WITHOUT HANDS

`ios/Reports/PLHPRB1126/result.md` "Device scenario": the owner's long
project, 20 ruler/clip taps during playback at different distances, 20
pause-then-keyboard jumps, a screen recording and the newest
`TaptionLogs-*.txt`. It names no XCUITest or automation plan, needs the
owner's own project in com.taption.studio (forbidden here) and a recording.
Not run; stays open as written in `test.md` (PLHPRB1126 box, W8).

## Item 7: other device-pending items

Attempted in the `Taption Tests` host, all stopped by the same automation
prompt (0 tests ran; `*.log` line 50, `*.xcresult` 1 failed runner init each):

| run | selector | box |
|---|---|---|
| `playrt` | `BasicInteractionCoverageUITests/testPhysicalPlaybackRateButtonsShowWhilePlayingAndChangeSpeed` | PLAYRT1129 (automated part; passed on 2026-11-29 at `74a4cb35d`, not on this tree) |
| `kbf` | `TaptionUITests/testPhysicalDeviceKeyboardToolbarFloatsSnapsAndPersists` | KBF1127A01 (passed 2026-11-29 in worktree `kbf-a5`, not on this tree) |
| `wavjmp` | `BasicInteractionCoverageUITests/testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart` | WAVJMP1129 (passed 2026-11-29 at `74a4cb35d` + patch; box is the owner's hand check) |

Rerun once the owner has cleared the prompt (enter the passcode on the
sheet; it does not recur until the next reboot/trust reset):

    zsh ios/Reports/IPDGAT1130/run.sh test bug007 "TaptionUITests/TaptionUITests/testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce"

(`run.sh test <name> <selector>` reuses the built products; `run.sh all`
also rebuilds.) The result bundles above would need to be removed or the
run renamed first.

Skipped, with reason:

- W9 `BetaDeviceTestRunner` model-storage assertions
  (`.modelStorageDeleteUnusedAssertions`, Test Console): backs up, removes
  and restores real model folders in the host container and needs installed
  Whisper models there; no XCUITest selector, and the in-app console run is
  also blocked by the automation prompt. Not attempted.
- "Small model, pinned" download, PV-002, PV-005, PV-009, PV-008, PV-007,
  PV-010, PV-003, PV-006, PV-001, BUG-008 handle scrub, BUG-003, BUG-004,
  BUG-002, FEAT-002H, FEAT-001, FEAT-009/012/014/017/022, COL003F295, smart
  cut audio: need the owner's media/project, listening, hands, VoiceOver or
  a second device; no automated selector in the test host.
- QUEPRJ1129, PLYSTT1129, SEGEDT1130, SOLGAP1127, LAYJMP1127, KAO1125A01,
  ART1125A01, SPKLAN1128, JAM1125A01, REVFIX1128, BGXPOS1126, RB-003 open
  rows, SILSHR1130, AUTORN1130, DMGREP1130: `test.md` defines them as the
  owner's hand checks on the installed 381 build (com.taption.studio), or
  they have no selector; ART1125A01/KAO1125A01's picker XCUITest already has
  iPad evidence from 2026-11-29. Not attempted.
- BYOA1130P1: branch not merged; out of scope.

## Simulator fallback (owner 2026-11-30, "지금은 밖이야. 시뮬레이터로 해")

Simulator evidence only. It does not close any iPad item, box or device
gate; the device status above stands.

- Run-owned simulator `IPDGAT1130-iPad` (iPad Pro 13-inch (M4), iOS 27.0,
  `sim-udid.txt`), lane `/Volumes/QUEHDR1125/dd-sim`, same flags as
  PROPTS1130, build lock held, tree as in `build-source-state.txt`.
- `sim-unit.xcresult` / `sim-unit.log` (`sim.sh`), 05:16–05:19Z, load 44–121:
  **27 of 27 passed in 8 suites**, 0 skipped. Every requested selector is in
  the xcresult:
  - Item 1: `BatchCaptionQueueStoreTests/missingRequiredManifestReportsExactPath()` passed (0.148 s),
    `missingRequiredManifestUnderAliasedRootReportsExactPath()` passed (0.064 s).
    Simulator passes were already known (MRMANI1126); the device-only
    `/private/var` case is still unproved on the iPad.
  - Item 3: `SubtitleEditSequencePropertyTests` 2/2, `SubtitleDamageScanPropertyTests` 3/3,
    `FiniteDomainPolicyProofTests` 5/5, `SubtitleEditScalingMeasurementTests` 1/1.
    Lines (simulator, Debug, load ~100, so the PERF numbers are not device numbers):

        PROPERTY edit_sequences_integer_fps documents=1500 edits=12000 changed=9561 past_video_end=1073 violations=[]
        PROPERTY edit_sequences_broadcast_fps documents=1000 edits=8000 changed=6214 past_video_end=744 violations=[]
        PROPERTY damage_repair repaired=2842 bad=0
        PROPERTY frame_round_trip failures=[]
        PERF boundary_commit_and_derive  n=500: 4.33 ms  n=2000: 16.80 ms  n=8000: 61.90 ms  growth_16x_rows=14.3x
        PERF open_and_derive  n=500: 3.27 ms  n=2000: 10.69 ms  n=8000: 37.08 ms  growth_16x_rows=11.3x
        PERF scan  n=500: 1.35 ms  n=2000: 4.35 ms  n=8000: 17.70 ms  growth_16x_rows=13.1x
        PERF undo_and_derive  n=500: 1.89 ms  n=2000: 6.98 ms  n=8000: 27.90 ms  growth_16x_rows=14.8x

  - Item 4: `SubtitleBasicEditInvariantSweepTests` 7/7, `SilenceRowShrinkLocalTrimTests` 4/4,
    `EditorModalInputBlockPolicyTests` 3/3.
  - Item 2 (QUESAV timing): no test exists; not run.
- `sim-bug007.xcresult` (`sim.sh`, scheme `Taption`, host com.taption.studio
  on the simulator): `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce`
  **failed at its precondition** (`TaptionUITests.swift:7953`): "no software
  keyboard after explicit edit entry [pencil_tap] and 20.09s";
  `keyboard_visible=false pencil_exists=true subtitle_editor_panel=true
  any_subtitle_text_input=none`; the editor showed "No Captions". The
  staged-fixture seam (`BetaDeviceTestRunner`, `#if TAPTION_TESTS_APP`) is
  not compiled into `Taption.app`, so the fixture was never loaded and there
  was no row to edit. Harness precondition, not a product verdict.
  Attachments: `sim-bug007-attachments/`.
- `sim2-bug007.xcresult` (`sim2.sh`, scheme `TaptionPhysicalUITests`, host
  `Taption Tests` com.taption.studio.tests built for the simulator in
  `dd-sim`, fixture `no_audio_fallback_8s.mp4/.srt` staged into the host
  container, `TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID` set), 05:31–05:32Z:
  **failed at `TaptionUITests.swift:7996`**, after the fixture loaded and the
  software keyboard came up: "Missing focused subtitle text input before
  explicit system hide; keyboard_visible=true focused_subtitle_field=false
  any_subtitle_field=missing keyboard_focused_element=field.edit_mode_overlay_text.1"
  (`sim2-bug007-attachments/`, entry `already_established`,
  `subtitle_editor_panel=false`). The test waits for a
  `field.subtitle_timeline_text.*` / `field.subtitle_segment_text.*` text
  view, but the current editor focuses `field.edit_mode_overlay_text.1`.
  This is the stale-selector finding of DEVTRI1129, now reproduced on a
  simulator: the hide step was never reached, so BUG-007 (does editing end
  after one system Hide tap?) has **no verdict** from this test as written,
  on any surface. A test update (accept the edit-mode overlay field) is
  needed before the iPad run can answer BUG-007; not changed here.
- Cleanup (first pass): simulator `IPDGAT1130-iPad` deleted after the runs.
  `dd-sim` now also holds the simulator `Taption Tests` build (shared lane,
  not deleted); the work volume went from 6.8 to 5.2 GB free during these runs.

### sim3: BUG-007 rerun after the selector fix (owner, 2026-11-30 evening: "stale 선택자 고쳐서 다시 돌려")

- No test edit was needed: the predicate at `TaptionUITests.swift:7957-7965`
  and `:8021-8030` already accepts `field.edit_mode_overlay_text.` in the
  working tree. `git log` shows the change landed in HEAD `b2103b90a`
  (2026-11-30 18:43 KST, "Cut 00.03.75 (381)"), after the 14:32 `sim2` run
  (file mtime 15:50). `TaptionUITests.swift` is clean against HEAD.
- New run-owned simulator `IPDGAT1130-iPad` `1A6378FE-E55B-4D79-8FB9-283B7DACD34C`
  (iPad Pro 13-inch (M4), iOS 27.0); `sim3.sh` = `sim2.sh` with `sim3`
  file names; lane `dd-sim`, build lock held; build-for-testing
  `TaptionPhysicalUITests` 09:47–10:37Z (load 114–214; `sim3-build.log`,
  TEST BUILD SUCCEEDED), `Taption Tests.app` installed, fixture
  `no_audio_fallback_8s.mp4/.srt` staged into the com.taption.studio.tests
  container, test 10:37–10:39Z.
- `sim3-bug007.xcresult` / `sim3-bug007.log`: 1 test executed, **failed at
  `TaptionUITests.swift:8012`** "One system hide-button tap must exit the
  subtitle editing surface" (77.3 s). Steps before it passed:
  - precondition (`:7997`): `keyboard_visible=true focused_subtitle_field=true
    any_subtitle_field=field.edit_mode_overlay_text.1
    keyboard_focused_element=field.edit_mode_overlay_text.1`
    (`sim3-bug007-attachments/4F242872….txt`);
  - hide button found and tapped (t≈67 s);
  - `app.keyboards` gone within 3 s (`:8008` passed).
  - Then `field.edit_mode_overlay_text.1` still existed 3 s later (`:8012`).
    The post-failure hierarchy (`708EADB2….txt`, 10:39Z) lists the hidden
    overlay text view (`{{inf, inf}, {0, 0}}`, "Keyboard Focused") and
    `field.subtitle_timeline_text.1` "Fallback subtitle, Keyboard Focused,
    Focused". Recording frames `sim3-before-hide-62s.png` (keyboard up,
    caret in the segment) and `sim3-after-hide-72s.png` (keyboard gone,
    caret still blinking in the timeline segment and in the subtitle list
    row, Hide chrome gone) match: the keyboard went away, editing did not end.
  - Not reached: `:8017` (keyboard must not reopen after 1.2 s) and `:8021`.
    In the 72 s frame (≈5 s after the tap) no keyboard is visible, which
    differs from the ACTION_ITEMS note that the simulator brings the keyboard
    back within 1–5 s (that note was about `testBasicFlowEditModeTypeAndExit`).
- Reading: simulator, Debug `Taption Tests` host, synthetic 8 s fixture,
  software keyboard's own Hide key (not a Pencil, not the owner's project).
  Within those limits this is a **product observation, not a harness one**:
  one system Hide tap dismissed the keyboard but left the subtitle editing
  session open. Whether `SubtitleEditingTerminalExitTrigger` fires on the
  iPad with the Pencil is still the open device question (passcode sheet).
  No product code was changed or investigated further (out of this task's
  scope); the next step is a code owner reading the Hide → terminal-exit
  path with this xcresult.
- Cleanup (second pass): simulator `1A6378FE…` deleted after the run; lock
  released; nothing else created on the volume beyond the `dd-sim`
  increment.

## Proposed line changes (for the manager to apply; not edited here)

- `test.md` 2A **BUG-007** box: append "2026-11-30 IPDGAT1130: iPad attempt
  on 381 tree stopped at the Enable UI Automation passcode prompt (0 tests
  ran, `ios/Reports/IPDGAT1130/bug007.xcresult`); owner must clear the prompt
  once, then rerun `run.sh test bug007 …`."
- `test.md` W7 (`QUESAV1126 … iPad rerun pending`, `MRMANI1126 … iPad rerun
  pending`) and `ACTION_ITEMS.md` BUG-008 (same two phrases): append "iPad
  unit-test reruns need the Debug `Taption.app` in com.taption.studio
  (`TaptionTests` TEST_HOST, `project.pbxproj` 864/886); not run 2026-11-30
  by rule (`IPDGAT1130`); the QUESAV timing test no longer exists in the
  tree." Owner decision pending: option A (backup + install over + rerun,
  ~1–1.5 h, replaces the 381 build the owner checks SEGEDT1130 on) or a
  project change that hosts the unit tests in `Taption Tests`.
- `test.md` **PLHPRB1126** box and W8, `ACTION_ITEMS.md` BUG-006 "Device
  stop+seek run pending": append "(hands only; IPDGAT1130 confirmed no
  automated route)".
- `test.md` top note "The iPad is under repair" is stale: the iPad is wired
  and paired (this run and SILSHR1130 used it).
- `ACTION_ITEMS.md` BUG-007 "Next:" line: add the 2026-11-30 attempt and the
  passcode precondition; the selector fix is committed (`b2103b90a`); add
  "Simulator (Taption Tests host, software keyboard Hide key,
  `IPDGAT1130/sim3-bug007.xcresult`, 2026-11-30): keyboard dismissed, but
  `field.edit_mode_overlay_text.1` and the timeline field stayed focused 3 s
  later (`TaptionUITests.swift:8012`); editing did not end. Device run still
  needed to say whether the Pencil path matches."
- `test.md` 2A **BUG-007** box: the phrases "stale selector is fixed
  (2026-11-30, uncommitted)" and "the simulator cannot answer it (no
  software keyboard …)" are stale: the fix is in `b2103b90a`, and the
  `Taption Tests` host on the simulator does show a software keyboard
  (`sim3`); the simulator answer is FAIL at `:8012` (editing persists after
  Hide). Keep the box open for the device.
- `test.md` W7 / `ACTION_ITEMS.md` BUG-008 property-suite lines (PROPTS1130):
  may cite `IPDGAT1130/sim-unit.xcresult` as a second simulator pass
  (27/27, 2026-11-30); device numbers still absent.
- Property suites (`PROPTS1130`): device numbers still absent; the
  `PROPERTY`/`PERF` lines exist only from the simulator
  (`ios/Reports/PROPTS1130/`).

## Remaining gates

- Owner: enter the iPad passcode on the "Enable UI Automation" sheet (left
  on screen), then the four XCUITest runs above can go (about 15 min).
- Owner: decide option A or a project change for the unit tests on the iPad.
- Code owner: read the system-Hide → subtitle-editing-exit path against
  `sim3-bug007.xcresult` (keyboard dismissed, editing session kept); not
  investigated here.
- Everything in `test.md` 2A stays open; this run closes nothing.
- Left behind: `dd-dev-wired` now holds the 381 `Taption Tests` build (reused
  lane, not created or deleted by this run); nothing else was created on the
  volume. Nothing committed.

## Run 2 (2026-11-30 12:27-12:50Z, merged tree of `22867e344`)

- Build: `run.sh build` → `** TEST BUILD SUCCEEDED **` (source state in
  `build-source-state.txt`: `b2103b90a` plus the staged BYOA merge, the tree
  later committed as `22867e344`).
- `bug007`, `playrt`, `kbf`, `wavjmp`: each `test-without-building` stopped with
  "The test runner failed to initialize for UI testing (Timed out while enabling
  automation mode)"; 0 tests executed in every xcresult.
- Readback after the runs: FINALiER 00.03.75 (381) and Taption Tests 00.03.72
  (378) unchanged; nothing installed, the owner's app was not launched.
- Classification: unmet precondition (the owner must enter the iPad passcode
  on the Enable UI Automation sheet), not a product verdict.

## Run 3 (2026-11-30 13:32-13:40Z, owner entered the passcode)

Same built products as Run 2 (tree of `22867e344`); the runner installed the
host over the old one. Readback after the runs: Taption Tests 00.03.75 (381),
FINALiER 00.03.75 (381) unchanged and never launched.

| run | selector | xcresult | verdict |
|---|---|---|---|
| `bug007b` | `TaptionUITests/testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` | 1 executed, passed (20.2 s) | product PASS on the iPad (software keyboard, no hardware keyboard): one Hide ends editing and the keyboard stays down |
| `playrtb` | `BasicInteractionCoverageUITests/testPhysicalPlaybackRateButtonsShowWhilePlayingAndChangeSpeed` | 1 executed, passed (39.1 s) | automated PASS; listening check stays with the owner |
| `kbfb` | `TaptionUITests/testPhysicalDeviceKeyboardToolbarFloatsSnapsAndPersists` | 1 executed, passed (56.4 s) | automated PASS |
| `wavjmpb` | `BasicInteractionCoverageUITests/testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart` | 1 executed, failed at :1221 "Harness precondition unmet — no clip under the playhead" | harness: the app never reported idle (two 60 s waits), and none of the 3 clip buttons spanned the screen centre after the seek; no product verdict |

BUG-007: the iPad pass confirms the simulator failure was the
hardware-keyboard minimize path (`ios/Reports/HIDEXT1130/result.md`).

## Run 4 (2026-11-30 14:02-14:21Z, wavjmp harness fix)

Cause of the Run 3 `wavjmpb` failure: the test filtered clips with
`frame.minX < screenMidX`; on the 1366 pt window the clip under the playhead
starts exactly at 683, so no clip matched. It also waited twice for app idle
(60 s each). Fix, test only (`BasicInteractionCoverageUITests.swift`, not
committed): `minX <= screenMidX && maxX > screenMidX`, and
`idleAnimationWaitEnabled` off for this test.

Rebuilt `TaptionPhysicalUITests` for the iPad from the working tree
(`eda7c5a9c` plus that test change, `-O`, Taption Tests host; build
succeeded, 14:02-14:20Z, load 69-146).

| run | selector | xcresult | verdict |
|---|---|---|---|
| `wavjmpc` | `BasicInteractionCoverageUITests/testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart` | 1 executed, passed (37.0 s) | automated PASS on the iPad; the owner's hand check stays open |

FINALiER (`com.taption.studio`) was not launched. Device queue lines closed.

## 2026-12-01 00:10–00:22Z — trackpad direction rerun and PLHPRB1126 probe (Taption Tests host, -O)

- trkA `testPhysicalDeviceTrackpadDragKeepsMovedFrameAfterRelease`: passed (28.3 s).
- trkB `testPhysicalDevicePlaybackAndTrackpadMovePlayheadInRealTime`: passed (19.9 s).
- trkC `testPhysicalDeviceTimelineTouchKeyboardEditProof`: failed at `TaptionUITests.swift:8815`, frame stayed `F 0 / 5400`. Same cause: a rightward trackpad drag from frame 0 clamps under natural scrolling. Drag reversed (0.75→0.45, same lane); rebuild and rerun `trkC2` queued after MRMANI1126.
- plhprb `testPhysicalFarSeeksWhilePlayingKeepThePlayheadOnTheSeekTarget`: passed (147 s); `timeline_deferred_playhead_write_reordered` = 0 in `plhprb-automation/latest.jsonl` (3906 lines). **Not a verdict on PLHPRB1126:** the log shows `video_playback_paused_for_timeline_interaction` once and 21 `paused_seek_stale_time_update_suppressed`, so the global-canvas seeks paused playback and the later seeks ran paused. The reorder path needs seeks that do not pause playback (e.g. trackpad or keyboard seek during play); left open.

## 2026-12-01 00:33–00:45Z — trkC (`testPhysicalDeviceTimelineTouchKeyboardEditProof`) is not the drag-direction cause

| Run | Drag (trackpad, after `one_frame_scale`, keyboard up) | Route | Scrub target | Result |
|---|---|---|---|---|
| trkC | 0.45→0.75 rightward, 0.35 s hold | none logged | none | fail, `F 0 / 5400` |
| trkC2 | 0.75→0.45 leftward, 0.35 s hold | `precise_scrub` (forced playhead mode) | 0 | fail |
| trkC3 | 0.75→0.45 leftward, 0.05 s press | `precise_scrub` (forced) | 0 | fail |

- In keyboard editing the trackpad always resolves to `precise_scrub` (`force_playhead_movement_mode=true`), so the press length is irrelevant.
- trkA's precise scrub from frame 0, leftward 62 % of the pad, scrubbed to 42 (matches ~14 pt finger per frame). The same leftward precise scrub here, at 30 % after `one_frame_scale`, scrubbed to 0, where the mapping predicts ~20 frames. Rightward produced no scrub event.
- Verdict: unexplained; a product suspect in precise scrub during keyboard editing at the one-frame scale (or the forced-mode route), not proved. Both test edits reverted; the test is unchanged. Next cheapest measurement: the same drag without the `one_frame_scale` tap, or a simulator unit test of the forced-mode precise-scrub mapping at zoom 22.5.

## 2026-12-01 01:02–01:05Z — PLHPRB1126 stop-plus-far-seek (`plhprb2`)

- Test changed: each of 20 rounds taps Play, waits 0.6 s, then seeks the global canvas far (0.75 / 0.2); a canvas seek pauses first, so every round is a stop plus a far seek in the same turn. New assertion: every seek lands on its target's half.
- Result: passed (176 s). This run's log: 20 `video_playback_toggled`, 20 `video_playback_paused_for_timeline_interaction`, 21 `timeline_drag_seek_performed`, **0 `timeline_deferred_playhead_write_reordered`**; no seek landed on the wrong half.
- Covers the canvas-seek path only. The keyboard jump after pause is not exercised by this test.

## 2026-12-01 00:55–01:10Z — trkC cause found (`trkC4` diagnostic, `trkC5` pass)

- `trkC4` attached the geometry: pad `(0, 258.5, 1366, 242.5)`, `isHittable=false`, start at x 0.45 (614 pt). In keyboard editing the floating text-navigation toolbar (⌫ ← ↵ → ␣ ☺) and the transport row cover about 0.35–0.66 of the pad, so the drag started on the toolbar; the precise scrub committed the anchor frame 0. (A first reading of the squeezed screen recording as an orientation mismatch was wrong: the recording stores the landscape UI in a portrait-sized frame.)
- Fix (test only): start right of those controls, 0.70 → 0.88. `trkC5` passed (115 s), scrub to frame 12, keyboard kept. The temporary diagnostic was removed.
- All three DEVTRI1129 trackpad tests now pass on the iPad: trkA, trkB (drag direction under natural scrolling) and trkC (start point under the floating toolbar). Harness causes, no product defect.
