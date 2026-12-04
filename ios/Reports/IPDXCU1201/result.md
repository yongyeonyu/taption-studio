# IPDXCU1201 — physical XCUITest pass on the wired iPad (Taption Tests host)

Device: iPad Pro 12.9 (6th gen) `00008112-000964980E45401E`. Host
`com.taption.studio.tests`; the owner's FINALiER (`com.taption.studio`
00.03.77 (383)) was not launched, installed over or read.

## Build

- Attempt 1 (14:08Z): stopped by the script's disk guard; `QUEHDR1125` fell
  under 3 GB. Lane moved to `/Volumes/TaptionScratch2/IPDXCU1201/dd`.
- Attempt 2 (15:44Z): link failed, `ld: relocation … is not supported` in
  `Taption.build/…/VoiceInputLiveVADCapture.o`; `otool -r` showed every
  relocation zeroed (damaged write, not source).
- Attempt 3 (17:04Z): `ld` crashed (SIGTRAP in
  `ObjectFileParser::addAtomsForSection`, `~/Library/Logs/DiagnosticReports/ld-2026-12-02-021645.ips`).
  `ld -r` over all 1,049 `Taption Tests.build` objects found one more damaged
  object, `TimelinePlayheadOverlayComponents.o`; all `Taption.build` objects
  passed.
- Attempt 4 (17:35Z, load 13–39): **TEST BUILD SUCCEEDED** after removing only
  the two damaged objects (output of this run).
- Suspected cause (not proved): the lane is an HFS+ sparse bundle on an external
  HDD (`/Volumes/외장형HDD/Taption Down/TaptionScratch2.sparsebundle`) written
  under load 90–290; two silent object corruptions in one build.

## Tests: NOT RUN — unmet precondition

- `known.xcresult` (8 selectors) and `basic.xcresult` (12 selectors): the
  runner stopped with "Timed out while enabling automation mode"; 0 tests
  executed in each.
- Screen at 17:39Z (`ipad-passcode-sheet.png`): "'XCTest' 앱을 사용하려면
  iPad 암호 입력 — Enable UI Automation". Only the owner may enter the
  passcode; the sheet was left on screen.
- Classification: harness precondition, not a product verdict.

## Rerun after the owner enters the passcode (no rebuild needed)

    zsh ios/Reports/IPDXCU1201/run.sh test known2 <the 8 selectors in run.sh>
    zsh ios/Reports/IPDXCU1201/run.sh test basic2 <the 12 selectors in run.sh>

Or simply `run.sh all` (rebuild is incremental, about 2 minutes).

## Rerun 2026-12-01 18:42–18:45Z (`rerun-1202.out`)

Build succeeded incrementally; both groups ran **0 tests**: "Timed out while
enabling automation mode" (`known.log`, `basic.log`). The passcode sheet is
still unanswered. Not a pass; the gate stays with the owner.

## Rerun 2026-12-01 19:10–19:13Z (`rerun-1202b.out`)

Same result: build succeeded, 0 tests executed, "Timed out while enabling
automation mode". The passcode sheet is still unanswered.

## iPad run after the owner's passcode (2026-12-01 21:xx–23:xxZ, `rerun-1202c.out`)

Physical iPad Pro, `Taption Tests` host, 20 selectors, all executed.
**11 passed, 9 failed.** Mac load average 76–86 during the basic group
(tests took 200–1,300 s each instead of 40–60 s).

- `known` group: **8/8 passed**: the five `TaptionUITests` physical tests
  (keyboard toolbar float/snap/persist, playback + trackpad real time,
  system keyboard hide exits once, timeline touch-keyboard edit, trackpad
  drag keeps moved frame) and three basic tests (clip body drag release,
  far seeks while playing, playback rate buttons).
- `basic` group: **3/12 passed** (two-finger pinch zoom, video vertical pan,
  zoom-stage drags). Failures, unclassified until rerun at low load:
  - 4 subtitle tests: "missing row.subtitle_segment.2 after trackpad move".
  - Trackpad fast/slow drag and rapid reversal: "label stuck at 00:00 / 03:00".
    The medium reads 3:00, not the 71.2 s Help sample the suite names, and
    the playhead never left 00:00. Either the wrong medium was loaded
    (`assertStagedMediaIsLoaded` exists for this) or the drag landed while
    the app was not ready under load.
  - 3 cut tests: "Scissors tap did not create a visible cut boundary near
    frame 1890/2160 (clip count before=3 after=5)". The clip count rose by
    2, so a cut did happen, possibly twice (the harness retries tap +
    long-press + tap when the split popup shows). Not called a product bug
    yet; check the attachment screenshots before deciding.
- Next: rerun the basic group when load is under ~10, then read the
  `basic.xcresult` attachments for the three classes above.

## Rerun of the 9 failures at low load (2026-12-02 06:10–06:53Z, `rerun-1202d.out`, `basic3.xcresult`)

Incremental `build-for-testing` from `b4016b70e`, then the 9 selectors on the
iPad Pro (`com.taption.studio.tests` host). Load 4–5. **9 executed, 9 failed,
with the same messages as under load**, so load was not the cause. All 9 are
classified **harness: stale test assumptions**, not product faults. Checked in
the exported attachments (`basic3-att/`) and the source:

- **4 subtitle tests** (`:503`, "missing row.subtitle_segment.2 after trackpad
  move"): the leftward drag worked. The playhead label reads `01:01 / 03:00`
  and the editor list followed it, so the hierarchy holds rows 13–31. Row 2 is
  off-screen in the lazy list. The helper assumes a short medium where a 40 %
  drag lands near row 2, but the staged medium is the 180 s
  `wired-synthetic-180s` with 39 cues.
- **2 trackpad tests** (`:1190` fast/slow, `:1418` reversal; "label stuck at
  00:00 / 03:00"): the first drag in each goes rightward from frame 0. Under
  natural scrolling (DEVTRI1129) a rightward finger moves the playhead earlier,
  so it clamps at 0 and nothing changes. The passing
  `testPhysicalDeviceTrackpadDragKeepsMovedFrameAfterRelease` states this rule
  and drags leftward.
- **3 cut tests** (`:589`, "clip count before=3 after=5"): the scissors cut
  once. The screenshot shows the new seam at F 1890. The count includes the
  `button.nle_clip.transition.*` button, so one cut adds a clip and a
  transition button (+2). The harness then waits for
  `button.nle_clip.delete_cut_boundary.<frame>`. That control no longer exists
  in app source (last present before `cf0b8c8d1`, 2026-08-17, "restore subtitle
  and transition editing").
  - Not checked: whether "join a cut by a deliberate tap after the grace
    period" is still a product behavior at all.

No test or product change made; fixing the harness is a separate task. Physical
gates for these behaviors stay open until the tests are updated and rerun.

## Harness fixes for the 9 (2026-12-02, tests only, not yet run on the iPad)

`TaptionUITests/BasicInteractionCoverageUITests.swift`, per Phase 1 step 3
("a harness fault: fix the test only, rerun that selector"):

- `movePlayheadAndSelectSecondRow`: when row 2 is not in the lazy list after
  the drag, the helper selects the subtitle row nearest the playhead. It reads
  the row labels and the `panel.subtitle_track` clock (`subtitleRowAtPlayhead`).
- Trackpad fast/slow and reversal tests now make their first drag leftward
  (natural scrolling).
- `deleteCutBoundaryButton` also accepts the seam's
  `button.nle_clip.transition.*` control, placed by its screen X.
- The join test now joins by pressing the scissors with the playhead on the
  seam (`performPlayheadSlice` → `playheadExactClipMergeFrame`), the app's
  current join path.

`build-for-testing` succeeded at 06:58Z. The edited file was recompiled
(`BasicInteractionCoverageUITests.o` 15:58:32 KST). Runs `basic4` and
`basic5` executed 0 tests: "Timed out while enabling automation mode". The
iPad reports `passcodeRequired: false`, but it asks for the UI-automation
passcode at every runner start, and only the owner can enter it. The fixes
are unproven until a run with the owner at the iPad.

## basic7 on the iPad (2026-12-02 11:14–12:05Z, owner entered the automation passcode)

9 executed, 2 passed (`testPhysicalTrackpadFastAndSlowDragsMovePlayheadAndSettle`, `testPhysicalRapidDirectionReversalDragKeepsLaneSync`), 7 failed. First reading of the 7 failures (corrected below by basic8 and basic9):

- 4 subtitle tests (`…ArrowDrag…`, `…DiamondHandle…`, `…SplitThenCover…`, `…MagnetSnaps…`): `subtitleRowAtPlayhead` returned nil because the `panel.subtitle_track` value reads `01:01 / 03:00 | F …` without hundredths and `parseClockSeconds` required `MM:SS.ss`. The hierarchy (`basic7-att/4AE805FC…txt`) shows the playhead cue (`Subtitle 26, 01:00.50 to 01:04.00`) on screen and hittable. Fix: accept `MM:SS` with optional fraction.
- 3 clip tests (`…CutSurvivesImmediateTimelineMove`, `…CutBoundaryJoins…`, `…TransportRailButtons…`): the scissors did cut (clip-button count 3→5, screenshot `basic7-att/0FC11165…png` shows the seam at F 1890), but the seam lookup mapped the transition control's screen X through the wrong projection. Fix: match the seam first by the right clip id suffix `_cut_<frame>`, then by screen X.

Whether the product is at fault was not settled by this run.

## basic8 on the iPad (2026-12-02 12:07-12:56Z)

7 executed, 2 passed (`testPhysicalClipCutSurvivesImmediateTimelineMove`, `testPhysicalClipCutBoundaryJoinsOnDeliberateTapAfterGrace`), 5 failed. The clip-seam fix is confirmed for those two.

The 4 subtitle tests and `testPhysicalTransportRailButtonsEachProduceExpectedStateChange` stopped at "no subtitle row near the playhead" again, after the clock fix. So the clock format alone did not explain the subtitle failures. The hierarchy showed the row inside the list frame. The helper was changed to choose rows by the list frame instead of `isHittable`, with a diagnostic attachment on a miss. That `isHittable` was the cause was not measured.

## Run logging fault (agent error)

basic7, basic8, basic9 and the two builds before basic8 and basic9 were started with `bash run.sh`. The script is zsh, so its `print` failed and none of these runs wrote the `/tmp/device-queue.md` lines. The build lock was held during basic9 (owner pid 9794 was the running script). Use `zsh run.sh`.

## basic9 on the iPad (2026-12-02 12:58-13:46Z)

5 executed, 0 passed, 5 failed.

- Found (4 subtitle tests): the editor panel reads "Read only. Zoom to the triangle scale to edit". Row taps are ignored at that zoom by design, so the tap got hit point {-1, -1}. The playhead row was already active.
- Found (arrow and magnet tests): the recording at the failure shows both handles of cue 13 on screen. The test took the first handle in the tree, which belongs to another cue off screen. Harness fault. Fix: require value `selected`; skip the row tap when the row is not hittable. Not yet built or run.
- Open (diamond): the selected end diamond is on screen but reported not hittable. Cause unknown.
- Open (split): the scissors did not open the split popup. Cause unknown.
- Open (transport rail): the tap on `button.video.slice` got hit point {-1, -1} and the clip count stayed 3. Cause unknown; basic8 cut the clip with the same button.
- Seen in every run: "App animations complete notification not received" (45, 44 and 42 times in basic7, 8 and 9), a 60 s wait each. Cause unknown.

## Follow-up on the basic9 evidence (2026-12-02)

- Product finding, registered as BUG-011: a manual scissors cut closed 34 gaps and changed 68 caption edges (`basic9-automation/latest.jsonl`, events `subtitle_cuts_and_gaps_alignment_completed`, boundaries 1851, 1890 and 2160).
- Owner decision 2026-12-03 on BUG-011: keep the current behavior (a manual cut keeps aligning captions across the whole document). Intended, no code change; the item was removed from ACTION_ITEMS. Undo of that alignment was not tested.
- Split test, recording: the scissors were set to clip. Tap 1 cut the clip at F 1851; the 0.8 s press then joined it instead of switching the target (undo 1 to 2, clip-cut icon back); tap 2 cut again. So no caption split popup opened. The 0.8 s press on the join button needs a product/harness verdict.
- Transport test, log: just before the failed tap XCUITest waited for SpringBoard as an interrupting element, then got hit point {-1, -1}. A system overlay is possible but not shown. Cause still unknown.

- basic10 (2026-12-03 07:28 KST): 0 of 5 tests ran. The runner stopped after 60 s with "Timed out while enabling automation mode". The log does not say why; earlier runs that stopped this way were missed iPad passcode prompts. No verdict on the two unrun test edits.

- basic11 (2026-12-03 07:39-08:39 KST): 5 ran, 0 passed. XCUITest waited 60 s at 53 steps for an animation notice; cause unknown.
  - Arrow drag: failed at launch (could not terminate the earlier host; Mac load 56). Not exercised.
  - Magnet: the app log shows raw 1856, snapped and committed 1851 = playhead. The test read the arrow center (1847). Harness fault; now reads the row end time. Edit not built or run.
  - Diamond: handle at x 1049 on screen, not hittable. Cause open.
  - Split: same as basic9. The 0.8 s press joined on release, no target switch. Registered BUG-013.
  - Transport: steps up to play/pause passed. Playback ran to 5400 during the 60 s waits, then four next-frame taps gave 5404 internally. Harness fault (no headroom, fixed, not run) plus product BUG-012. The earlier {-1,-1} hit point did not recur.

- Owner 2026-12-03: holding the scissors by finger changes nothing and opens the caption split popup on release. BUG-013 confirmed as a product fault.
- BUG-012 fix: `bug012-off` 1 failed, `bug012-on` 974 passed (simulator).
- BUG-013 cause (`bug013-probe1.oslog`): at 0.5 s `press=0 token=0 touches=1`; the drag sample came only at release. Fix in `VideoTransportButton`. `bug013-off`: hold test failed; `bug013-on`: passed; 2 sibling tests skip in both (no split popup in that fixture). `bug013-unit`: 330 passed. The hold test now waits for the glyph to stop changing. No iPad run of either fix yet.

- build12 (2026-12-03 10:25-10:31 KST): stopped by the disk guard (TaptionScratch2 under 3 GB; another 10+ GB was used while it ran). No iPad build with the fixes yet. Largest own leftover: TF385/stack-dd, 45 GB, old stack-gate build output; not deleted.

- Owner approved deleting TF385/stack-dd (45 GB, 2026-12-03); deleted. Build succeeded with both fixes.
- basic12 (iPad, 2026-12-03 19:59-20:11 KST): 5 ran, 2 passed (arrow drag, magnet), 3 failed. XCUITest's 60 s animation wait is logged 4 times in the whole run, not measured per step.
  - Held scissors: after the 0.8 s press the next tap opened the caption split popup (split and transport tests). BUG-013 works on the iPad in these runs.
  - Transport: the frame-step, play/pause, cut-jump and timing-align steps passed. The end-of-timeline clamp (BUG-012) was not exercised.
  - Split: the app split the cue (`subtitle_segment_split_with_leading_silence`, 1851/1852). Playhead was on the cue start, so the new part was a one-frame silence, not a tile. Harness fault: the test now steps 45 frames into the cue.
  - Transport marker step: the marker surface is x -1167, width 2732; 0.31 of it is off screen. Harness fault: the test now aims by screen position.
  - Diamond: visible at (1075, 557) but `isHittable` false; cause not established. The test now judges it by the real drag. Not yet run.
- basic13 (iPad, 2026-12-03 21:12-21:20 KST): 3 ran, 0 passed.
  - Split: passed its split step. Cover step failed: the 0.55 s hold and 70 pt drag moved the cue (`subtitle_segment_move_release_resolved`) and opened no menu. `SUBTITLE_SEGMENT_UX_SCENARIO.md` says a 0.4 s hold is Reorder, so the test's range-select gesture does not match the current contract. Test not changed.
  - Diamond: the touch began in the silence-gap overlay (`silence_gap_overlay_touch_phase began`, x = gap_min exactly) and no boundary drag started. The overlay lets arrow strips through but no diamond area; a source comment says the gap owns its border on purpose. So the gap side of a diamond next to a silence cannot be dragged. The cue side was not tried. Owner decision needed.
  - Marker: the ruler tap at (423.5, 450.5) was on screen and taken by the waveform scrub overlay (`nle_scrub_touch_captured_diag`); no marker event. The ruler is not in the overlay's exclusion list (owner 2026-09-16 comment: whole lane is a scrub surface), while the ruler's accessibility hint still says "Tap to add a marker". Owner decision needed. The basic12 off-screen aim was a real test fault but not the only cause.

- Owner 2026-12-03: ruler tap adds a marker (BUG-014). `TimelineRulerMarkerTapPolicy` plus `onScrubSurfaceTap`; drag, 0.45 s hold, cancel and touches outside the media add nothing. `rulertap-off`: 1 of 4 failed (the tap test); `rulertap-on`: 132 passed (simulator). Not run on the iPad.

## iPad run `night1` (2026-12-04 00:31–01:03 KST, source before the 12-04 edits)

- 12 run, 10 passed, 2 failed (`night1.xcresult`). Diamond (cue side) passed.
- Transport: stopped at the marker step. The tap reached the scrub overlay
  (`nle_scrub_touch_captured_diag`, x 423.5, y 23, not excluded) but no marker
  popup opened. Cause: `WaveformPanelView.onScrubSurfaceTap` required
  `!cutBoundaryEditingEnabled`, and `TimelineRulerCutBoundaryEditingPolicy`
  defaults to on in shipped builds, so every ruler tap was dropped. The unit
  tests drive the overlay and the policy, not this closure. Fix: gate removed;
  this run is the failing-without-it proof. The eraser and later steps were
  not reached. Passing run still needed on simulator and iPad.
- Cover: failed at the same assertion as `basic13` (no selection popup after
  a 0.55 s hold drag). This run's log was not classified; test unchanged.
- Earlier simulator run `rulertap-ui` failed with the tap aimed at the
  subtitle badge; aim moved to midX + 300.

## Simulator `sim1204` / `sim1204ui` (2026-12-04 01:46 KST)

- Unit: 170 tests in 11 suites passed; two selectors named no suite
  (`ExternalAIConnectionTests`, `SubtitleEditPropertyTests`) and ran nothing.
- UI 2 of 2 failed. Ruler: with the gate removed the overlay touch still ends
  as `recognizer_phase=cancelled` (same in `night1`), so the `.ended` tap path
  never ran. Fix: `UITapGestureRecognizer` on the overlay, reading the touch
  start kept through the cancellation. Play hold: the picker appeared and the
  hare lit; the test dragged from the trackpad centre, where the tortoise sits
  (harness aim, moved to x 0.25).

- Reruns (2026-12-04, about 02:00 KST): first 293 unit tests, 292 passed (stale
  source pin in `NLEClipStripTimelineLayoutTests`, fixed); last run 293 of 293
  passed. UI last run 2 of 2 passed: ruler tap opens the marker, ruler drag adds
  none; play-hold picker works. No iPad run of these edits yet.
- `sim1204b` (2026-12-04 02:11 KST): 136 of 136 passed in 5 suites, including `HelpGestureSpecTests` with the Play hold at 1 s.
- iPad test build with the 12-04 edits: succeeded 2026-12-04 02:29 KST. Not installed or run on the iPad yet (runner start needs the owner).
- iPad test build with the BYOA screen: succeeded 2026-12-04 03:07 KST; not run on the iPad.
- iPad test build with the splash overlap fix: succeeded 2026-12-04 03:32 KST; not run.
- Full unit suite (simulator, 2026-12-04 03:35–04:00 KST, `fullunit`): 9,248
  total, 9,208 passed, 38 skipped, 1 known failure, 1 failed:
  `trackpadRouteRowIsEmittedOncePerGestureNotPerSample` (count pin 12 from the
  removed rate slide; now 11). Release stack gate after it: passed, 896 KB.
- `routing` rerun and iPad test build after that edit: see `routing.log` and
  `build-meta.txt`. The full suite was not rerun.

## 2026-12-04 07:46 KST 실행 (morning1204, 실제 iPad)

- 통과: `testPhysicalPlayHoldPicksFingerSpeedSearch` (132초, Taption Tests 앱).
- 실패: `testPhysicalTransportRailButtonsEachProduceExpectedStateChange`. 마커 추가·저장까지 통과, 지우개 단계에서 실패. 테스트가 없어진 지우개 메뉴를 기다렸다(현재: 탭 = 삭제, 길게 누르기 = 대상 전환). 앱은 그대로 두고 테스트만 수정. 재실행 전.
- **사고:** `testRulerTapAddsMarkerAndRulerDragDoesNot`은 대상 앱을 바꾸지 않는 시뮬레이터용 테스트인데 기기에서 골랐다. 07:53:22 로그에 `Launch com.taption.studio` / `Terminate com.taption.studio:12432`. 감시 스크립트가 xcodebuild를 종료. 이후 프로세스 목록에 FINALiER 없음. 설치본은 00.03.78(385) 그대로. 다시 켜졌는지와 저장 안 된 편집이 있었는지는 확인하지 못함.
- 재발 방지: `run.sh`는 `testPhysical` 이름이 아니면 거부. 이 테스트 묶음은 실제 기기에서 건너뜀.
- 07:53 사고 후 대표님 확인: 편집 내용 이상 없음.
- 정정: 대표님이 이어서 "아니다", "이상한데"라고 함. 이상 없음으로 보지 않는다. 증상 확인 전. 예약한 iPad 재실행은 시작 전에 취소.
- 07:56 읽기 전용 조사: 화면에 시험용 자막 `wired-synthetic-180s_2.srt`(Synthetic caption line N) 72개와 사진 앱 영상 `DJI_20261129164535_0005_D.MP4`가 함께 열려 있음. FINALiER 저장 공간의 파일 중 07:53 이후 바뀐 것은 없음(최근 파일 02:10 KST, 프로젝트 파일은 12-02 00:10 KST). 새 충돌 기록 없음. 메모리에만 있던 편집은 파일로 확인할 수 없음. 증거 `/Volumes/TaptionScratch2/IPDXCU1201/incident0753`.
- 결론: 07:56 화면은 테스트용 앱(com.taption.studio.tests)이다. wired-synthetic 프로젝트는 이 앱에만 있고 07:56:35에 저장됐다. FINALiER에는 해당 파일이 없다.
- 대표님 확인: FINALiER 자막 정상. 사고 조사 종료. iPad 재실행은 대표님 승인 대기.
- 08:30 KST 재실행 `morning1204b`: 편집 버튼 테스트 1/1 통과(134초, 실제 iPad). 실행 로그에서 켜고 끈 앱은 com.taption.studio.tests뿐. 남은 실기기 확인: 눈금자 끌기 때 마커가 생기지 않음, 시작 로고 화면, 영상 끝 동작(BUG-012).

## 2026-12-04 시뮬레이터 검증 `verify1204b` (소스 수정 없음)

- 대상: main `b4016b70e` + 미커밋 변경. 유닛·게이트 시도 동안 소스 해시 동일, Package.resolved 동일. 시뮬레이터 SPKLAN1128-iPad(iOS 27.0).
- 전체 유닛 1회(08:33–09:14): xcresult 기준 통과 9,209, 실패 0, 건너뜀 38, 알려진 실패 1(`releasedModelDoesNotOutliveItsCombinedRun`). `trackpadRouteRowIsEmittedOncePerGestureNotPerSample` 통과.
  xcresult: `/Volumes/TaptionScratch2/IPDXCU1201/verify1204/verify1204b-unit.xcresult`
- Release 스택 게이트(896 KB): 판정 없음. Release 빌드 중 2회 중단(08:30, 09:20), 테스트 0개. 원인은 내부 디스크 여유 부족(09:20에 215 MB)으로 이 실행의 디스크 안전장치가 빌드를 멈춘 것. 스왑 11–12 GB. 제품 실패 증거 아님.
- 앞선 기록: 04:14 KST에 같은 게이트 1/1 통과 로그가 있음(`ios/Reports/Logs/release-stack-gate-test.log`, 스플래시 수정 03:32 이후). `TimelineTrackpadView.swift`도 04:14에 바뀌어 최종 소스의 게이트 증거로는 쓰지 않음.
- 1차 유닛 시도 `verify1204`(07:55–08:13)는 같은 안전장치로 중단, 테스트 0개.
- 09:14 KST 전체 단위 테스트(시뮬레이터, 다른 세션 실행, 결과 파일과 소스 해시 4138a322 직접 대조): 9,248건 중 통과 9,209, 실패 0, 건너뜀 38, 예상된 실패 1. 내 재실행은 내부 디스크 부족으로 0건 실행. 예전 xcresult 12개는 `/Volumes/TaptionScratch2/IPDXCU1201/evidence`로 옮기고 링크를 남김(파일 수·바이트 일치). 릴리스 스택 검사는 최종 소스로 다시 하지 못함(디스크 부족).

- 게이트 재실행 `verify1204c` (2026-12-04 12:04 KST 종료): Release 스택 게이트 896 KB 통과, 1개 중 1개(`testAFirstStartGoesFromWelcomeToTheFirstRunSteps`). 앱 크래시 없음. 유닛 때와 소스 내용 해시 동일(파일 목록 순서만 다름), Package.resolved 동일. 로그 `ios/Reports/Logs/release-stack-gate-test.log`. xcresult는 게이트 스크립트가 통과 후 지워 남지 않음. 컴파일은 `-jobs 1`.
- 시뮬레이터 verify-local 종료는 권한 거부로 하지 않음. 닫은 앱·시뮬레이터 없음. 내부 여유 5,923→6,708 MB, 스왑 사용 6,481→7,421 MB.

- iPad `noon1204` (2026-12-04 12:30–12:33 KST, 소스 6f3e4f95c + 새 UI 테스트 2개): 2개 중 2개 통과. `testPhysicalRulerDragScrubsWithoutAddingMarker`(끌기는 이동만, 같은 자리 짧은 탭은 마커 추가), `testPhysicalNextFrameStopsAtTimelineEnd`(끝 5400/5400에서 멈춤, 이전 프레임 5399). 실행·종료된 앱은 `com.taption.studio.tests`뿐. 수정 전 소스로 iPad에서 실패하는지는 확인하지 않음(BUG-012는 유닛 테스트로 확인됨).
