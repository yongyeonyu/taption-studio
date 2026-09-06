# Physical-device verification

This file owns only source-complete or verification-only physical-device gates
moved from `temp.md`. An unchecked item is not a product failure and does not
become PASS from source tests, a generic build, upload, processing or a static
screenshot alone.

## Current source-complete device gates

- [ ] `PIRE827B02` — On iPad with a representative saved multiclip project,
  submit one mixed edit-command batch, confirm preview/apply pixel parity at
  every reported boundary frame, one-step Undo/Redo, autosave reopen and SRT/
  FCPXML export parity; separately record stale-envelope rejection and current-
  session logs. Local package/build proof does not close this physical gate.

- [ ] `UI9S5T2Q8K` — On iPad, traverse every Settings category with all built-in
  theme families and one custom palette. Confirm shared text, button, slider,
  popup and dropdown geometry is unchanged while foreground, fill, border,
  selected, disabled and destructive colors update immediately; separately
  verify touch targets, clipping, Dynamic Type and VoiceOver.
- [ ] `UI9N5T2Q8K` — On iPad, inspect Auto Caption > Noise Filter with every
  built-in and custom theme: segmented selections, slider, action buttons,
  disabled states, text contrast, padding and touch targets must match the
  shared settings UI.
- [ ] `UI9A5T2Q8K` — On iPad, inspect Settings > AI > Provider, Subtitle
  Learning and Correction Notes with every built-in and custom theme: button
  fills, selected states, text size/color, padding, contrast and VoiceOver
  labels must match the other settings categories.
- [ ] `AC9L4F2Q8K` — Re-run Auto Caption on iPad with the same representative
  video and correlate one request/generation across current-session app and
  console logs. Generated subtitle count, stage terminal state and the final
  top notification must all report success; cancellation and replacement-run
  behavior remain separate observations.

## Admission and evidence rules

- `QE9A4M2Q7V` Simulator 대체 실행은 clean baseline source
  `ee74f80321aedce197b8f6be6c40da21a1e35466`, `00.01.98 (200)`에서
  전체 단위 테스트 `7,319 PASS / 2 SKIP / 0 FAIL`을 확인했다. 전용 iPad
  Air 11-inch (M4), iOS 26.5 Simulator의 canonical XCUITest는
  `28 PASS / 67 FAIL / 6 SKIP`이므로 전체 lane은 FAIL이다. 키보드 프레임
  보정과 해당 UI 테스트 정지·탭 경로를 수정한 working tree의 집중 회귀는
  레이아웃 `17 / 17`, 실제 좌표 탭·다중 자막 이동·키보드 유지 `1 / 1`
  PASS다. 전체 결과와 분류는
  `ios/Reports/QE9A4M2Q7V/simulator-00.01.98-200-r2/summary.md`에 있다.
  이 Simulator 결과는 아래 실기기·TestFlight·대표자 터치·VoiceOver·출력
  픽셀·thermal 게이트를 닫지 않는다.
- `QF9S5M2K7R` ran the focused physical-XCTest matrix on the connected iPad Pro
  12.9-inch (6th generation), iPadOS `26.6.1 (23G83)`, using the Debug test host
  `com.taption.studio.tests` `00.01.99 (201)`. Touch keyboard/L-handle,
  multitouch pinch, two-finger slice replay, STT prewarm/drag and the final
  video-analysis VAD/Cut/persistence/rerun path each have a named `1 / 1 PASS`
  result. The final video-analysis run took `447.147 s`, read back clip counts
  `VAD 2 -> 1`, `+10 = 63`, `-10 = 4`, rerun `4`, and logged thermal `0`, memory
  pressure `normal`, zero crash/fatal/memory-warning events. The real
  Files/Downloads picker remains an unmet fixture prerequisite because no
  matching video exists in iPad Downloads. The test host has no iCloud
  entitlement, so its exact unavailable-state UI is verified but shipping-app
  iCloud upload remains open. Full evidence and boundaries are in
  `ios/Reports/QF9S5M2K7R/PHYSICAL_IPAD_XCTEST_SUMMARY.md`. This does not prove
  TestFlight-client installation, owner-finger observation, VoiceOver or output
  pixels.
- `QE9A4M2Q7V` installed the clean Debug test app for `00.01.97 (199)` on the
  connected 12.9-inch iPad Pro without uninstalling or replacing its data
  container. The app embedded source `ee61c61d4a52ac8f12e6020464c258fcde672e32`
  and executable SHA-256
  `71a32a811b05d1a2078069f1e3b050b7f461b6dd2b0742cbff59f203ada0a5b8`.
  Its 25-plan in-app console run classified `18 PASS`, `6 intentional SKIP`
  and one unmet Photos-permission precondition; the latter executed no export
  assertion and is not a product failure. Current-session device logs prove
  the Small Whisper recognition and cut analysis started concurrently, both
  reached terminal states, thermal state stayed nominal, all 12 playback
  samples reported zero dropped frames and no crash/fatal event was logged.
  Focused physical-device tests initially exposed nine host-path source
  inspections; after classifying those checks as host-only, the iPad result is
  `10 PASS / 9 SKIP / 0 FAIL` and the matching iPad Simulator source-inspection
  result is `19 / 19 PASS`. Three physical XCUITest attempts executed zero
  tests because the iPad timed out enabling UI automation, despite a connected,
  unlocked device and valid runner install. This remains an unmet device
  prerequisite until Settings > Developer > Enable UI Automation is on, not an
  app verdict. The final direct developer app readback is `00.01.97 (199)` with
  embedded source `cbc31733040d84b95b6433b1fd0f1f0bd6f4433d`; launch and editor
  screen logging pass with nominal thermal and memory pressure. Evidence is
  under `ios/Reports/QE9A4M2Q7V/ipad-instrumented-00.01.97-199-r5-clean/`.
  Direct developer installation does not prove TestFlight-client installation,
  and no mixed physical row is closed by these partial results.
- `GC9D6F2K8R` is source-complete in clean main commit
  `bf478ffd90ae7ac53865f472b56ac6807ae4f95f`, candidate `00.02.00 (202)`.
  Its focused Simulator contract, absolute-position drag and pinch regression
  passed `79 / 79`, `1 / 1` and `1 / 1`. The app-code-identical 202 Debug test
  host was independently installed/read back on the connected iPad and its
  25-plan console run produced `18 PASS / 6 SKIP / 1 unmet prerequisite`.
  Current-session log `EB8CB9EE-B40F-4545-B0C7-4D4326D4A469` contains two
  completed Small/Large runs where Whisper and Cut Analysis overlap on the
  requested `automatic_concurrent` route with nominal thermal; it does not
  contain the 80-percent fallback marker. Evidence is under
  `ios/Reports/QE9A4M2Q7V/ipad-instrumented-00.02.00-202-r2/` and
  `ios/Reports/AllTaptionTests/QE9A4M2Q7V-ipad-console-00.02.00-202-r2/`.
  A later test-tooling-only fix is clean/pushed at
  `25205b4234516080c4ea576d18ea520be2ca60ae`; its 202 Debug products embed that
  SHA, pass strict deep code-sign verification, and the iPad reads back
  `com.taption.studio` `00.02.00 (202)` as a developer build. Physical XCUITest
  attempt r6 installed the runner but executed `0` requested tests because the
  iPad timed out enabling UI Automation. This is a device prerequisite and not
  a product verdict. Evidence is under
  `ios/Reports/GC9D6F2K8R/ipad-physical-xcui-00.02.00-202-r6/`.
- Admit one exact app version, build and embedded source SHA for each cycle.
- `FIN0902A01` built a signed Release app from clean app-source commit
  `df35efb2ffd6772d6e052383489e7c026e4c7d36`; the app embeds that exact SHA and
  `00.01.84 (186)`, executable SHA-256 is
  `d023905bda061c57ed38f938d578a6cdc5282fcee29cf3942e20c4d963644c8e`, and
  strict deep code-sign verification passes. The same app installed on the
  connected 12.9-inch iPad Pro, independently read back as
  `com.taption.studio` `00.01.84 (186)` with `builtByDeveloper=true`, and
  relaunched at PID `11880`. Build evidence is
  `ios/Reports/GOAL0902C1/release-build-r1.xcresult`; install, readback and
  launch evidence is under `ios/Reports/GOAL0902C1/ipad-device/`. Installed-app
  metadata does not independently expose the embedded SHA or executable hash.
  This closes only iPad install/readback/launch;
  actual background behavior, current-session logs, owner-finger, rendered,
  output, performance, thermal, VoiceOver and compact-iPhone gates remain open.
- Record these evidence classes separately: TestFlight-client visibility;
  installation plus version/build/embedded-SHA readback; launch; current-session
  app log; console log; direct visible touch/render behavior; export/performance;
  and iPad versus iPhone results.
- The owner has re-approved XCUITest for automatable physical-device gates.
  Keep owner-finger, visual, VoiceOver, output-pixel, thermal and sustained-motion
  observations separate; an XCUITest result does not close those gates.
- `MG260903A1` admitted the current direct-device candidate for installation
  evidence: source `81963a4e3fe98de001a966d1b0ca70c34565751c`, version
  `00.01.90`, build `192`, signed Release executable SHA-256
  `cb0e380c79abf4a52d121f07e60ba89395d8f6b0db1b1502b084f1b16449efc0`.
  Independent install, bundle/version/build readback and launch pass on the
  12.9-inch iPad Pro and iPhone 14 Pro. Raw evidence is under
  `handoff/00.01.90-192-20260902T172444Z-MG260903A1-IPAD/` and
  `handoff/00.01.90-192-20260902T173441Z-MG260903A1-IPHONE/`. This closes only
  the candidate installation/readback/launch evidence class; no physical gate
  row is deleted because owner-finger, rendered, output, current-session log,
  sustained, thermal and feature-specific behavior remain open.
- `MG260903A1-console` attempted the in-app console lane at 2026-09-03 17:46
  KST against that exact installed Release candidate with
  `TAPTION_TEST_CONSOLE_AUTORUN=all`. The source guard makes this autorun
  DEBUG-only, so the app launched but the run-store remained at `2 -> 2`
  after 280 seconds; the lane was stopped and classified as an unmet
  Release/DEBUG harness precondition, not a product result. No physical row is
  closed by this attempt. Raw launcher/poll output is in
  `/private/tmp/MG260903A1-console/`.
- `MG260903A1-package-r2` revalidated the source-only suites on 2026-09-03:
  `TaptionCoreEngine 235/235`, `TaptionCutAnalysisKit 133/133`,
  `TaptionThemeKit 25/25`, `TaptionSubtitlePolicy 37/37`,
  `TaptionSpeechPolicy 10/10`, `TaptionProjectFormatKit 6/6`,
  `TaptionVideoOutputKit 16/16`, `TaptionVADRuntime 5/5`,
  `TaptionBottomMenuKit 9/9`, `TaptionAvatarPolicy 9/9` and
  `TaptionSpeechServerCore 6/6`. `TaptionDav1d`, `TaptionWebMCodecs` and
  `TaptionCutAnalysisRuntime` are binary-only package manifests without a
  buildable SwiftPM target, so they produced no test result; this is not a
  product PASS or FAIL. These source prerequisites do not close any physical
  row.
- `MG260903A1-device-r2` read back and launched `com.taption.studio` `00.01.90
  (192)` on both devices again at 2026-09-03 03:00 KST. The launch-bound
  sessions are iPhone `87485EE3-75D7-4265-923B-1143041122C3` and iPad
  `0D1FE8E2-2A94-4C03-B325-72D3109B9B1D`; each log contains `app_launched`
  and `screen_viewed`=`editor`. Stable copies are under
  `ios/Reports/MG260903A1/device-logs/iphone/` and
  `ios/Reports/MG260903A1/device-logs/ipad/`. This is current generic
  app-log evidence only and does not close feature-run console, touch, render
  or performance rows.
- `DF26FTIP01` is the owner-authorized distribution cycle for the unchanged
  `00.01.90 (192)` candidate from source
  `81963a4e3fe98de001a966d1b0ca70c34565751c`. Archive/export and strict
  code-sign verification passed; the archive executable SHA-256 is
  `9ebe27fa1768757aa68246cf2a151b0a23488b1b82ab699d208ebe9345c580af`.
  Apple readback is `VALID`, `INTERNAL_ONLY`, `IS-ON-APP-STORE-CONNECT=true`
  for Apple ID `6797375445`, build `00.01.90 (192)`, Delivery UUID
  `a251f33b-ad31-4a3b-b6b1-e629a51adfa0`. API readback shows the build in the
  `Internal` group and one group tester. Direct archive-app installation,
  independent version/build readback and launch pass on both the iPad Pro
  12.9-inch (6th generation) and iPhone 14 Pro; raw evidence is under
  `ios/Reports/DF26FTIP01/` and the matching `handoff/` summaries. The iPhone
  TestFlight client displayed the build but returned to `설치` after its
  confirmation because the developer-signed app was already present; the iPad
  TestFlight client was not UI-automated. TestFlight-client installation is
  therefore unverified and is not merged with the direct-device PASS.
- After a device failure, do not edit source, bump the version, rebuild or upload
  until the failure is reproduced and classified on the same candidate.
- A missing fixture, locked or disconnected device, unavailable translation
  runtime or owner-only interaction is an unmet precondition, not a product
  verdict.
- `MV8H4Q2T7P` moved the physical-device gates below out of `temp.md`. Source,
  package, Simulator and generic-build work remains owned by `temp.md` until it
  reaches admission; moving a gate here does not assert that its source is
  complete.
- Audit refreshed on 2026-09-02 found no fully closed physical-verification row
  to delete: all 55 rows remain unchecked and each still has an open device, rendered,
  output, log, owner-finger or runtime condition. Source/focused-test PASS
  paragraphs are retained as prerequisite evidence and do not close a mixed
  physical gate; rows will be removed only after every condition in that row is
  independently confirmed.
- `GA8R4N2Q7V` moved the remaining owner-finger, sustained-motion,
  output-pixel, VoiceOver-reading-order and thermal clauses below. Their source,
  package, Simulator and generic-build prerequisites remain in `temp.md`.
- `20260828-190737-current-main-log-6e803cd36` is the newest connected-iPad
  app-container capture. `devicectl` read back `com.taption.studio` version
  `00.01.73` build `175`; the stable input and automation logs are
  `ios/Reports/DeviceLog/20260828-190737-current-main-log-6e803cd36-input.jsonl`
  and
  `ios/Reports/DeviceLog/20260828-190737-current-main-log-6e803cd36-latest.jsonl`.
  This session predates the current main source candidate and is diagnostic
  evidence only, not a current-candidate install or product PASS.
- `UR2F8K7M4P` built a clean Debug candidate from main
  `f6ada28fde03bc7aece7299acbd252aaaef71fbb`; the build log records
  `** TEST BUILD SUCCEEDED **` and its embedded provenance is the same full
  SHA. The candidate installed, read back as `com.taption.studio` version
  `00.01.73` build `175`, and launched on the connected iPad. The focused
  `EditorMultiFingerUndoRedoGesturePolicyTests` passed 6 / 6 and
  `ClipReorderModeCoordinatorTests` passed 48 / 49; the single failure is a
  source-introspection test trying to read the Mac checkout from the device.
  The clean-candidate physical UI retry still failed at the `screen.editor`
  precondition even though the same-session app log recorded `screen_viewed`
  `editor` and `fixture_preload_resolved`; it is unclassified harness/UI-tree
  evidence, not a product PASS or FAIL. Logs, result bundles and copied
  device logs are under `ios/Reports/UR2F8K7M4P/`. No row is closed by this
  session because owner-finger, rendered, output, console and device-parity
  conditions remain unmet.
- `UR2F8K7M4P` reproduced and corrected the beta assertion that incorrectly
  required committed dissolve resizing to preserve subtitle timing values;
  the contract requires subtitle IDs to remain stable while timing is
  reprojected. Commit `3d3baee9de9374f259622b2c135e17d6b8342fc4` built with
  `** TEST BUILD SUCCEEDED **`, embedded that SHA, installed and read back as
  `com.taption.studio` version `00.01.73` build `175` on the connected iPad.
  The clean-candidate `nle_clip_editing_assertions` rerun completed with
  `workflow_failure_count=0`, `failures=[]` and `completed_status=ok` in
  `ios/Reports/UR2F8K7M4P/nle-clip-editing-r3/`. This is runtime/source
  prerequisite evidence only; all 49 mixed physical rows remain open because
  owner-finger, rendered, output, console and device-parity conditions are not
  independently complete.
- The same clean candidate was installed and read back on the paired iPhone 14
  Pro (`iPhone15,2`) and its `nle_clip_editing_assertions` run completed with
  `workflow_failure_count=0`, `failures=[]` and `completed_status=ok`; the
  paired iPhone log and result are under
  `ios/Reports/UR2F8K7M4P/nle-clip-editing-iphone-r1/`. The iPhone Clip Edit
  XCUITest did not reach the app flow because XCTest timed out enabling
  automation mode, so it is unclassified harness evidence. Both-device policy
  coverage passed `EditorMultiFingerUndoRedoGesturePolicyTests` 6 / 6; this
  still does not close owner-finger, rendered, output, console or full matrix
  rows.
- A clean-build iPhone UI-test retry using the iPhone destination and
  `-parallel-testing-enabled NO` again stopped before app-flow execution with
  XCTest `Timed out while enabling automation mode`; the result bundle and log
  are `ios/Reports/UR2F8K7M4P/clip-reorder-ui-iphone-r2.xcresult` and
  `ios/Reports/UR2F8K7M4P/clip-reorder-ui-iphone-r2.log`. This repeated
  automation-infrastructure failure is not a product verdict and does not
  replace owner-finger or rendered-touch evidence.
- The XCUITest host is Xcode `26.6` (`17F113`), while its local iPhoneOS
  DeviceSupport inventory stops at iOS `16.4`; both physical targets report
  iOS `26.x`. The repeated physical UI-run timeout therefore remains an
  environment limitation to resolve before using XCUITest as row-closing
  evidence, not a reason to delete any mixed physical row.
- A full current-candidate iPhone run executed `6,678` app tests in `497`
  suites and reported `712` issues. `642` source-path issues are tests that
  attempt to read the Mac checkout from the device; `109` expectation issues
  remain for separate diagnosis, including the six shared-cache concurrency
  cases in `VideoPreviewProxyCacheTests`. Clip Edit coordinator coverage was
  `48 / 49` with its one source-path issue, Clip Transition had seven
  source-path issues, and `EditorMultiFingerUndoRedoGesturePolicyTests` passed
  `6 / 6` on both iPhone and iPad. The complete log and result bundle are
  `ios/Reports/UR2F8K7M4P/all-taption-tests-iphone-r1.log` and
  `ios/Reports/UR2F8K7M4P/all-taption-tests-iphone-r1.xcresult`; these results
  classify automated coverage but do not close any mixed physical row.
- Follow-up isolation classified two full-suite signals separately: the iPad
  `TimelineCacheTimingSpliceTests` rerun passed `48 / 48`, so its full-suite
  `15.428 ms` p95 failure was load-sensitive rather than a reproducible
  isolated timing failure. `VideoPreviewProxyCacheTests` remained `6` failures
  of `18` on both iPad and iPhone; a single shared-store test passes in
  isolation, while the full cache suite still reproduces cancellation and
  missing-staged-file expectations. The iPhone `VoiceScriptAuthoringStateTests`
  rerun reached all `11` tests but retained two archive-storage expectations;
  the iPad attempt instead hit a LaunchServices app-open mismatch. These
  unresolved runtime/test-environment findings are retained as open evidence,
  not used to delete any physical-verification row.
- `GA8R4N2Q7V-real-touch-dafe67373-r2` ran on the physical iPad with 19
  requested selectors: 3 passed and 16 failed (`xcodebuild` exit 65). The
  failures remain unclassified between fixture, diagnostic-harness and product
  behavior; no affected physical gate is closed by this run.
- `GA8R4N2Q7V-debug-discriminator-dafe67373-r3` ran six physical iPad
  selectors in Debug: Playback Motion and L-handle passed; Cut Boundary,
  Scrub and the two playback-button checks failed. Debug-only sentinel recovery
  is evidence for harness/configuration separation, not a Release or product
  PASS; all owner-finger and visual gates remain open.
- `GA8R4N2Q7V-ipad-diagnostic-harness-r4` reran the two playback-button
  selectors after the physical diagnostics-root fix. Both executed and failed;
  the app log recorded `video_loaded(is_player_ready=true)` but no playback
  toggle, while XCTest reported an invalid hit point. The runner records
  `product_verdict=unclassified` until the UI hit path and fixture behavior are
  separately classified. The same-session app log is
  `ios/Reports/GA8R4N2Q7V-ipad-diagnostic-harness-r4/20260828-152941-GA8R4N2Q7V-ipad-diagnostic-harness-r4-latest.jsonl`.
- `GA8R4N2Q7V-ipad-diagnostic-harness-r5` reran the physical Debug L-handle
  selector with the corrected diagnostics ownership and passed 1 / 1. This
  closes neither the owner-finger/visual gate nor the unrelated playback
  checks; its current-session app log is
  `ios/Reports/GA8R4N2Q7V-ipad-diagnostic-harness-r5/20260828-153153-GA8R4N2Q7V-ipad-diagnostic-harness-r5-latest.jsonl`.
- `GA8R4N2Q7V-timeline-cache-r1` ran the focused physical-device cache suites
  `TimelineCacheTimingEditRebuildPinTests` and `TimelineCacheTimingSpliceTests`.
  All 61 tests passed in 0.640 s on the connected iPad; the result bundle is
  `ios/Reports/GA8R4N2Q7V-timeline-cache-r1/timeline-cache.xcresult`. This
  closes the incremental cache correctness contract only; it does not close
  any owner-finger, rendered-motion or export gate.
- `timeline-cache-focused-ipad-r1` reran the same two cache suites against
  current `main` `6642a1c3f723faec2ab4ad2dcf06830e482034ed` (version
  `00.01.73`, build `175`) on the connected iPad. All 61 tests passed in
  `0.581 s`; the preserved log and result bundle are under
  `ios/Reports/TimelineCacheTimingFocused-iPad-r1/`. This is source/cache
  correctness evidence only and does not close owner-finger, rendered-motion,
  export or compact-iPhone gates.
- `taption-storage-focused-ipad-r1` ran
  `TaptionTemporaryWorkspaceTests` and `SubtitleAutosaveBackupStoreTests` on
  the connected iPad. The autosave suite passed; the temporary-workspace
  suite recorded two issues in the concurrent full run, both in
  `coldLaunchE5RTPurgePreservesPartialRemovalAndReportsFailure`. That selector
  passed when rerun in isolation (`xcodebuild` exit 0), so the full-suite
  result remains concurrency-sensitive and unclassified rather than PASS.
  The initial and isolated result bundles and logs are preserved under
  `ios/Reports/StorageFocused-iPad-r1/`; device diagnostics collection also
  failed. This does not close the `TC9M4Q2K7P`/`CS9D4M2Q7P` physical gate.
- `GA8R4N2Q7V-release-06dc7a8-r1` built a signed Release app from main
  `06dc7a8c4a870eeb800b40631e8a63e64b67598e` with version `00.01.73` and
  build `175`; `codesign --verify --deep --strict` passed. The app installed,
  launched and read back as `com.taption.studio` `00.01.73 (175)` on both the
  connected iPad and iPhone. Provenance, install/launch/readback logs and the
  current automation/input log copies are under
  `ios/Reports/GA8R4N2Q7V-release-06dc7a8-r1/`. This is a direct-device
  diagnostic build, not a TestFlight admission; physical touch/export and the
  unresolved `TF8M4Q2K7P` release gate remain open.
- `GA8R4N2Q7V-focused-ui-r1` ran 174 focused contract tests on the connected
  iPad: 152 passed and 22 failed because source-introspection tests attempted
  to read the Mac checkout from the device (including a missing bundled
  `ThirdPartyNotices` path). The result is not a product verdict and does not
  replace the required Simulator/source-contract run; the preserved bundle is
  `ios/Reports/GA8R4N2Q7V-focused-ui-r1/focused-ui.xcresult`.
- `SC8T5M2Q7N-focused-ipad-r10` ran the focused proofreading coordinator and
  scan suites on the connected iPad: 17 / 21 tests passed. The four failures
  were source-introspection checks that attempted to read Mac-checkout Swift
  paths from the device sandbox; they are not product behavior failures. The
  complete session log is `ios/Reports/SC8T5M2Q7N-focused-ipad-r10.log`.
  This supports the source contract only and does not close the Apple
  Intelligence, rendered-touch or compact-iPhone gates below.
- `PB8T4M2Q9V-focused-ipad-r1` attempted the three focused Auto Caption/VAD
  suites on the connected iPad, but the session ended after build output with
  no test-completion summary; it is `unclassified`, not a product PASS/FAIL.
  The preserved log is `ios/Reports/PB8T4M2Q9V-focused-ipad-r1.log`.
- `PB8T4M2Q9V-real-r2` executed two physical-iPad UI selectors for the VAD and
  analysis/storage surface. Both tests failed before their target interaction
  (`Missing editor screen` and `Missing video filename label`); xcodebuild
  exited 65, so the runner records `product_verdict=unclassified`. This is
  harness/fixture evidence only and does not close the PB gate. The connected
  iPad, preflight, result bundle and full log are preserved under
  `ios/Reports/PB8T4M2Q9V-real-r2/`.
- `GA8R4Q2K7V-real-touch-r6` started the 65-selector physical iPad lane on
  main `89e2bd5aa838d5a857a762d508ac77588f33ef5b`, but produced no per-test
  completion events for 15 minutes while the iPad test runner remained active.
  The run was interrupted and is recorded as `product_verdict=unclassified`;
  its incomplete result bundle and stable current-session iPad logs are kept
  under `ios/Reports/GA8R4Q2K7V-real-touch-r6/`. Host Automation Mode was
  disabled with authentication bypass unavailable, and the disconnected
  iPhone copy is not an iPhone result.
- `HelpPhysical-iPad-r1` attempted the physical iPad selector
  `TaptionUITests.testHelpButtonOpensHelpScreen` against the current Debug
  candidate. The app launched, but neither the `Help` button nor the
  `button.phone.tab.more` fallback appeared; XCTest exited 65 and
  `devicectl diagnose` also failed. This is unclassified harness/app-state
  evidence, not a Help product verdict and does not close the Help physical
  gate. The result bundle and full log are preserved under
  `ios/Reports/HelpPhysical-iPad-r1/`; no Release or TestFlight claim is made.
- `D3Focused-iPad-r1` attempted the three D3 projection/acknowledgement
  selectors on the connected iPad. The Debug test target compiled, but
  CodeSign failed with an internal signing error before tests ran; `xcodebuild`
  exited 65 and the run is unclassified. The result bundle and build log are
  preserved under `ios/Reports/D3Focused-iPad-r1/`; no D3 PASS or retained
  layer/pixel acknowledgement is inferred.
- The diagnostics-root and verdict corrections are committed at
  `4ce25a418` on `main`; this is harness evidence only and does not create a
  new release candidate.
- `TF8M4Q2K7P` candidate admission and delivery are complete for exact source
  `a75799ac480ec248a2e17e2ddcb5016cf164fd9f`, version `00.01.78`, build `180`.
  The Distribution-signed IPA uploaded as delivery/build ID
  `15e6e9ae-8f3d-4781-8d4d-9a2cebb0e1f0`; App Store Connect API readback is
  `VALID`, `INTERNAL_ONLY`, not expired, present in the Internal group with one
  tester. The same candidate installed, read back and launched on the wired
  iPad. Authenticated browser UI readback and all owner-finger, rendered,
  output, thermal and cross-device clauses remain open. The earlier exact-SHA
  Debug run `TG8R4N2Q7V-ipad-alpha-811d5d97f-r3` remains harness evidence only;
  physical closeout of the admitted Release build must still reuse the export
  matrix below.

## Candidate 172 cold-timeline performance blocker

- [ ] `RC8Q4N2V7P` Re-run the 1,000-subtitle forced-cold timeline profile after
  the source blocker recorded in `temp.md` is fixed. Exact source candidate
  `b6a9494898137c0e4d31d19b608518004dd62e15`, version `00.01.71`, build
  `172`, was installed as a clean-provenance Debug build on the 12.9-inch iPad
  Pro and reproduced the failure across 24 runs: p50 `6.372 ms`, p95
  `6.851 ms`, max `7.410 ms` against the `4.167 ms` budget, while thermal state
  remained nominal. Preserve that failed baseline under
  `ios/Reports/BetaDeviceTest/RC8Q4N2V7P-ipad-1000-cold-b6a949489/`; do not
  upload build 172 or replace the physical evidence with Simulator timing.
  After an admitted fix, require the same subtitle/clip counts, 24 stage
  samples, p50/p95/max/count, nominal thermal state, exact version/build/SHA
  readback, save/reopen frame truth, and separate owner-visible motion proof.

## Candidate 173 fixed-center D3 performance blocker

- [ ] `D3R38R4N2Q` After a separately approved measurement/repair owner is
  admitted, rerun the reduced 0 / 50 / 100 in/out diagnosis and the full
  44-scale physical sweep on the exact candidate. Debug SHA
  `783980180148f8c28342fcc15fc76ee1cb116b7f` passed fixed-center geometry and
  content projection but failed the release performance budget at all 44
  scales in `TG8R4N2Q7V-full-783980180-r1`. The alpha-harness-only SHA
  `811d5d97f278a0eb83f628d1c5bd0f1f61f27005` has not rerun D3. Keep
  model projection, retained-layer offset readback, visible pixels, compositor
  acknowledgement, actual touch and player timebase as separate evidence.

## Candidate 168 and PV-007

- [ ] `IP9D4M2Q7T`, `RS8P7V2K4M`, `CR9L4Q2K7M`, `CT9M4Q2K7P`,
  `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P` Validate exact candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`, version `00.01.67`, build
  `168`. Archive, signed IPA identity, upload, App Store Connect `VALID`
  processing and Internal-group association are already complete and must not
  be repeated for this gate.

  - TestFlight visibility: record whether build 168 appears in the TestFlight
    client on each target device.
  - Install/readback: install that binary and independently read back bundle ID,
    version, build and full embedded SHA.
  - Launch: record a separate successful or failed app launch result.
  - Logs: capture the current-session app log and console log separately and
    bind both to the installed identity.
  - Direct touch/render: run the PV-007 Clip Edit flow with real media. Verify
    thumbnail swiping from both thumbnail and subtitle areas, immediate and
    stable thumbnails, the moving-state red border only after promotion, clip
    cells directly below playback, the first owned subtitle under each clip,
    reorder/reset/confirm behavior, and the forced Top playback-widget position
    restoring the stored position on exit. Record p50/p95/max/count separately
    for the 240 Hz input and 120 Hz presentation budgets.
  - Device comparison: record 12.9-inch iPad Pro and compact-width iPhone results
    independently. The iPad cycle does not close the iPhone or owner-finger gate.

## Clip Edit NLE project-cache and 240 Hz matrix

- [ ] `CN8L4E2Q7V` Validate the first explicitly admitted candidate containing
  the source-complete Clip Edit projection-cache pipeline. Build `00.01.69
  (170)`, source `0b0f080d107ef38d17fa625a9170dbc3bdddf457`, remains the
  pre-fix iPad baseline: its bound session contained `234` video clips and `505`
  subtitles, with repeated composition work of about `415-864 ms` and one
  player-ready interval near `1.3 s`. It is not post-fix device proof.

  - TestFlight visibility: record the admitted build's client visibility on the
    12.9-inch iPad Pro and compact-width iPhone separately.
  - Install/readback: independently record bundle ID, version, build and full
    embedded source SHA on each device; do not infer installation from upload or
    TestFlight visibility.
  - Launch: record one clean launch on each installed identity as its own gate.
  - Cache artifact: run combined Auto Caption through final Cut Analysis, save
    the project, and prove the manifest plus gzip payload exist under that
    project's managed `.assets/` directory. Reopen the saved project and bind
    `nle_clip_edit_projection_cache_saved`, `hydrated` and `consumed` events to a
    validated project-asset hit; a stale/corrupt asset must log a canonical
    rebuild without damaging FCPXML/SRT.
  - Current-session logs: capture app JSONL and console logs separately. During
    sustained dragging require `nle_clip_edit_input_latency` and
    `nle_clip_edit_presentation_latency` p50/p95/max/count, input p95 and max at
    or below `4.167 ms`, presentation p95 and max at or below the device's
    visible-frame budget, zero timeline/composition rebuilds inside pointer
    callbacks, and no more than one player rebuild after each settled lift.
  - Direct touch/frame truth: on the representative iPad project and a compact
    iPhone project, verify select-to-playhead, continuous middle-to-last and
    last-to-middle-to-last moves, subtitle/waveform materialization on lift,
    reset, cancel, confirm, Undo and save/reopen. For a caption crossing a
    deleted clip, verify exact clip-boundary splitting, deletion of the owned
    piece and frame-exact retained pieces on both sides.
  - Device comparison: report iPad and iPhone cache hit, drag metrics, touch
    behavior, frame results, memory and thermal state independently. Simulator
    and generic-build PASS do not close either physical lane.

  Source/Simulator admission is complete: TaptionCoreEngine Clip Edit tests are
  `12/12` PASS and the full package is `205/205` PASS; hosted Simulator tests are
  `44/44` PASS at
  `ios/Reports/CN8L4E2Q7V-simulator/focused-tests-r6.xcresult`, including
  `300` clips / `1,000` subtitles with input p95/max `0.147/0.167 ms` and
  display-work p95/max `0.186/0.205 ms`; generic iOS build-for-testing is PASS.
  Direct Simulator launch of `com.taption.studio` also succeeded, with settled
  render and console evidence under `ios/Reports/CN8L4E2Q7V-simulator/`. These
  facts admit, but do not replace, the post-fix physical matrix above.

  Partial post-fix iPad admission is complete for `00.01.70 (171)`, source
  `b4ca3004422529290bfe7959cc32843cf2bb41dc`, on the 12.9-inch iPad Pro
  (6th generation), iPadOS `26.6 (23G71)`. The serialized Release build and
  development signature pass; install, independent bundle/version/build
  readback, launch and running PID `20488` pass. The current app session
  `EE73A7B1-8F39-49EA-88B6-91420A36EC64` is captured under
  `handoff/00.01.70-171-20260825T165853Z/`. Automatic project restoration
  emitted one frame-sync failure with an open seek-settle window at
  `2026-08-25T17:12:08.768Z`, recovered to `pass` about `0.4 s` later and
  remained aligned in the later sample. Console capture, post-fix cache
  creation/hydration, owner-finger Clip Edit behavior, sustained drag metrics,
  frame-truth and every compact-iPhone result remain unproved, so this item
  stays open. XCUITest was not run.

## Fixed-build project recovery

- [ ] `AV8I4Q2K7M` Install and read back a candidate containing the completed
  missing-media recovery fix; build 166 proves only the old failure. On iPhone,
  reopen the reported AV1-origin project, recover a uniquely matching readable
  source from its authorized companion folder, verify ambiguous or missing
  matches fail closed, confirm playback and touch behavior, and capture the
  fixed-build runtime log. Keep TestFlight visibility, install/readback, launch,
  log and direct AV1 playback observations separate.

  Source admission proof already recorded in `temp.md` before this move was
  `16/16` focused recovery tests, `39/39` AV1 route/integration tests and a
  generic iOS build-for-testing PASS.

## Auto Caption physical matrix

- [ ] `BGA0902A01` Candidate `00.01.85 (187)`, app-source commit
  `663ed83a9b3e9d619a2f157fb6f3c7fe284b10eb`, containing the admitted `1.3.3`
  runtime was built as a signed Release, installed on the connected 12.9-inch
  iPad Pro, independently read back as `com.taption.studio` `00.01.85 (187)`,
  and launched. The final delivered executable SHA-256 is
  `f700b389c42f634d1f90245bcda0fda488ffdac7fdcedbe2b24f14fa81ea05de`;
  this is build-side evidence because installed-app metadata does not expose an
  independent device-side executable hash. Two Cut Analysis XCUITest attempts
  stopped before product test execution at `Timed out while enabling automation
  mode`; the host helper requires interactive administrator authorization to
  force the prerequisite. Keep the item open and, after restoring the physical
  XCUITest prerequisite, run STT, VAD,
  Cut Analysis, speaker recognition and automatic translation as five
  separately attributable background sessions. Start each operation in
  foreground, move the app to background before completion, wait for an exact
  terminal state, return to foreground and read back the published result plus
  save/reopen persistence where applicable. Bind the app JSONL, current console
  log, installed bundle/version/build and source-candidate provenance to every
  run. Require the fail-closed evaluators to distinguish user cancellation,
  background expiration and component failure; require Cut Analysis and speaker
  diarization to use their CPU-safe background routes; reject stale generation,
  duplicate completion, partial publication and foreground return before the
  claimed background completion. Source tests, Simulator XCTest and app launch
  do not close these five physical continuation lanes.

  On prior candidate `00.01.83 (185)`, the VAD product proof completed twice
  (`2.2705 s`, 6 speech regions; `4.6525 s`, 151 speech regions), but XCUITest
  never observed the transient `vad_background_started` value and therefore
  could not press Home. The final-candidate retest must exercise the corrected
  schedule -> started-state -> observation-window order; these foreground
  completions do not count as background continuation PASS. The prior
  TestFlight `00.01.83 (185)` Cut Analysis run progressed after Home and then
  iPadOS killed the process: the preserved `cpu_resource_fatal` report records
  48 CPU seconds over 54 seconds, an 89% average exceeding the 80% background
  limit. Its heaviest sampled stack is Vision, while thermal pressure and free
  disk remained normal. This classifies the old run as a product background-CPU
  failure, not successful suspension; the next admitted-runtime candidate lane
  remains open until its actual version/build is read back and it completes the
  same case. Evidence is
  `ios/Reports/BGA0902A01/system-crash-logs/Taption.cpu_resource_fatal-2026-09-02-132249.ips`.
  The prior STT proof did not start because the selected Small Multilingual
  Whisper model was not installed (`needs_installed_whisper_model`); the
  overlapping XCUITest run is excluded from final background evidence.

- [ ] `BG29L6Q8R4` On an exact installed candidate, select Large Multilingual
  as STT1 and Large V3 Turbo as STT2, start Auto Caption on representative
  long-form media, then background the app immediately after recognition
  preparation starts. Bind the iCloud app log and console log to the installed
  version/build/SHA. Require STT2 selection to preserve the STT1 prewarm, no
  `continued_analysis_expired` or recognition cancellation, Auto Caption
  completion, and generated-cue persistence after foreground, save and reopen.
  Current source and Simulator evidence does not close physical-iPad background
  behavior or distinguish user cancellation from system expiration.

- [ ] `BA8K4M2Q7W`, `VAD18MID50`, `VAD18DLMID`, `AC18LOGBUG`,
  `AC18POWER0`, `AC18CUTZER` Run one admitted-candidate Auto Caption matrix on
  physical iPad and compact iPhone.

  Current partial evidence for `CN8L4E2Q7V`: on iPad Pro 12.9-inch (6th
  generation), installed `00.01.69 (170)` from source
  `0b0f080d107ef38d17fa625a9170dbc3bdddf457`, the owner observed one combined
  Auto Caption run finish normally. The bound app log at
  `ios/Reports/CN8L4E2Q7V-20260825T150628Z/20260826-000628-CN8L4E2Q7V-ipad170-latest.jsonl`
  records run `3EFE4404-3CD2-4D6A-94D1-2864DF978628`: VAD `ok` in `1,070 ms`,
  Auto Caption `ok` in `227,813 ms` with `59` subtitles and both STT stages
  complete, Cut Analysis `ok` in `172,004 ms`, and terminal status `ok` with
  `3` completed / `0` failed stages. This closes only that one charging-iPad
  app-log/owner-observation lane; there is no bound console log, compact-iPhone
  result or remaining power/VAD/language/restart matrix proof.

  - Power: prove STT2 Cross-validation starts on battery without a battery
    prompt, while standalone, combined and automatic Cut Analysis refuse on
    unplugged/unknown power without creating a job or changing stored precision,
    existing progress or cut boundaries; connect the charger and prove start.
  - VAD: with a real gap, verify the shared boundary, persistence and DL-first
    or canonical integer-frame midpoint provenance.
  - Language/restart: run the 8-second English `Welcome to Taption` fixture with
    Automatic and English first in device Languages, then explicit Korean;
    stop and immediately restart, and prove the last cue never exceeds media end.
  - Logs and results: bind current app/console logs to installed identity and
    record iPad and iPhone outcomes separately.

## Editor and runtime physical matrix

- [ ] `DB31PHY001` Install and read back one candidate that contains the
  `DB31ALL001` fixes, then bind all evidence to that exact identity.

  - On the physical iPad, split a subtitle with a leading silence gap and type
    the first character directly into the gap through both software-keyboard
    and retained/hardware-keyboard paths. Require a new subtitle UUID, matching
    focus and selection, one canonical commit, one Undo, save/reopen fidelity,
    and no new duplicate-key/precondition crash report.
  - Re-run the 1,269.1679-second NLE source. Require the terminal event to
    distinguish `cache_cap`, filesystem, reader/writer, cancellation and input
    failures, including generated bytes, cap, writer/reader state and underlying
    domain/code. Rapidly reopen/change source and prove stale/cancelled
    generations cannot overwrite the latest state or cache.
  - With the representative large subtitle document, measure reconciliation
    p50/p95/max and dropped-frame/thermal impact of duplicate-ID validation;
    reject any regression outside the 240 Hz interaction budget.
  - Exact candidate `a75799ac480ec248a2e17e2ddcb5016cf164fd9f` installed and
    read back as `com.taption.studio` `00.01.78 (180)` on the wired iPad and
    launched successfully. Built-app provenance matches the same SHA and Cut
    Analysis remains `1.2.0`. Actual input/render observation, current-session
    logs bound to each flow and post-run `.ips` inventory remain separate open
    gates; the current `19/19` focused XCTest and arm64 Release Simulator build
    PASS are source evidence only.

- [ ] `OV31PHY001` On the exact `00.01.78 (180)` candidate, verify the
  edit-mode subtitle preview during fast playback and timeline search.

  - On the physical iPad, run `x2` and every faster supported playback rate
    across dense cue boundaries and gaps. Require exactly one complete active
    subtitle, immediate gap clearing, live authored-line-break updates and zero
    stale or stacked preview rows.
  - Scrub rapidly in both directions while editing. Require every intermediate
    cue to follow the canonical search frame and the final frame to hand back
    to the committed selection without a delayed refresh.
  - Record subtitle-refresh p50/p95/max/count against the 240 Hz `4.167 ms`
    interaction budget, plus dropped-frame and thermal state, a screen
    recording, current app/console logs and exact install identity.
  - The exact candidate is installed/read back and launched on the wired iPad;
    the current live-cue policy and synchronous callback set is `4 / 4` PASS on
    Simulator. Neither fact proves the x2/faster rendered behavior or 240 Hz
    measurements, so this row remains open.

- [ ] `LOG6P4N8Q2`, `LE9K4M2Q7V`, `ST18RIPBLK`, `ST18BOUND0`,
  `CR8M4Q2K7N`, `MV19K2Q7R4`, `CA9R2M7K4Q`, `SE8M3Q7K2R` On one admitted
  physical-iPad candidate with representative media, record install/readback,
  launch, current app/console logs and direct touch/render evidence separately.

  - Reproduce the named clip cut, dissolve, subtitle ripple/duration, black-tail,
    move reversal, Special-button movement, playhead/highlight, chapter/time
    popup, fullscreen seek and original-source fullscreen flows. Require exact
    projected/canonical frames and synchronized visible surfaces.
  - Re-run pinch, scrub, selection, timing edit, text edit, Undo and host
    recreation for the repaired viewport-box, shared-clock/seek-settle and
    mounted-consumer paths. Require zero genuine Contract 15, frame-sync or
    mounted-consumer failures in the bound logs.
  - For the 3840x2160 59.94 fps subtitle fixture, verify equal-delta following-
    subtitle movement, selected-only duration change, backward-crossing
    rejection, same-callback publication, save/reopen, one Undo and zero-valued
    waveform samples throughout the generated black tail.
  - In Clip Edit, verify `middle -> last` and `last -> middle -> last`, then
    confirm/cancel, clip/caption/waveform/Undo/save truth and sustained drag
    performance. Record p50/p95/max/count, peak memory and thermal state.
  - Drag both visible clip-boundary arrows and prove frame-exact live trim with
    one release commit; keep the transition handle a separate action.
  - Verify the subtitle-style footer exports exactly transparent subtitle-only
    MOV and subtitle-plus-video output, including dismissal, save/apply,
    localized status, progress, cancellation, error behavior and final files.

  The repaired retained-timeline, context-equatability and source-contract lane
  was `165/165` PASS before this move; that source result is not device proof.

## Source-frozen TP8 and current-tree render pass

- [ ] `SF8K4M2Q7P`, `SD8K4M2Q7P`, `AD8K4M2Q7P`, `IS8K4M2Q7P`,
  `PR8K4M2Q7P`, `CT8K4M2Q7P`, `VB8K4M2Q7P`, `PO8K4M2Q7P`,
  `SP9G4M2Q7R`, `DV9G4M2Q7T`, `SL9T4M2Q7P`, `AF9T4M2Q7P`,
  `ZF9K4M2Q7P` Run one source-frozen UI pass on a freshly installed and read-
  back candidate, recording iPad and compact-iPhone results separately.

  - Project open: screen-record the first visible subtitle frame and prove it
    already matches the settled saved style without an oversized flash.
  - Factory reset: verify exact Subtitle Style, Auto Caption and Settings values,
    including background width `20`, reset versus My Defaults/existing project,
    highest-quality eligible STT1 selection, repeated fresh runs and model
    selection.
  - Prefix and transition: verify 150% prefix/body spacing across preview,
    fullscreen and both export routes; verify fixed transition-popup geometry,
    semantic colors, new hard-cut defaults and exact video/audio preview/export.
  - System/project controls: verify hardware and widget volume synchronization,
    stale-panel/route changes, Project Browser trailing Edit swipe, title/memo
    save/cancel/reopen and iPhone/iPad card layout.
  - Render/touch audit: compare equal top-rail visual gaps, body-only divider,
    one-step slider endpoint controls, pan-invariant subtitle arrows and
    zoom-invariant subtitle fills during a continuous `100% -> 0% -> 100%`
    pinch. Preserve exact hit targets and record screen evidence.

  TP8 source was frozen at `167e30c28`; its generic iOS build-for-testing,
  localization and JSON checks passed. The current-tree render audit was
  `189/189` PASS in
  `ios/Reports/QE9M4Q2K7P-source-complete-audit-r4.xcresult`. These records
  admit the physical pass but do not replace it.

## Storage, fixture and Cut Analysis physical matrix

- [ ] `TC9M4Q2K7P`, `CS9D4M2Q7P` On one admitted iPad candidate, inventory
  every app-owned temporary-storage class before and after Clear Cache. Record
  logical, allocated and reclaimable bytes plus file counts by owner; prove the
  E5RT root is removed or honestly deferred, the filesystem rescan agrees, and
  iPadOS Documents & Data is observed again after its accounting refresh.
  Preserve installed Whisper models, projects and active work, and separately
  record 240 Hz editing, export throughput, memory and thermal results.

- [ ] `VC9M4Q2K7P`, `CF9R1M2Q7P` On the same admitted iPad, use the exact local
  fixture `taption_test_sample_자막입힘.MP4`, bind its checksum to the installed
  bundle/version/build/SHA, UI actions, requested/effective language, app JSONL
  and console log, and repeat Auto Caption plus Cut Analysis. Read back cue
  timing against speech/burned subtitles and require the red-to-green split and
  persisted boundary at first-changed frame `90`, not recovery frame `91`.

- [ ] `CR9V4M2Q7W`, `VH8T5M2Q7N`, `VD8T5M2Q7N`, `PL8R4M2Q7V` On the final
  admitted candidate, separately read back the app identity and run Cut
  Analysis with the canonical sealed runtime. In Help > Detailed Version on
  iPad and compact iPhone, prove the exact rendered order `App Information ->
  Packages -> Libraries`; the App rows `App Version -> Build -> Source Commit
  -> Date`; every manifest dependency partitioned once; LoRA and DL under
  Libraries; no visible Done button or reserved trailing control; left-aligned
  title, scrolling, scrim-tap dismissal and accessibility Escape. After the PL
  inventory prerequisite is complete, also prove every shipping component
  appears exactly once, nonshipping build/test tools remain in their labelled
  subsections, and installed-candidate values remain selectable and readable.
  The current source prerequisite contains `31` reconciled catalog entries,
  `TaptionProjectFormatKit 01.00.00` and `TaptionVADRuntime 01.00.00`; this is
  not installed-candidate render or accessibility evidence.

- [ ] `CO9P4M2Q7X`, `AR9M4Q2K7P` After corpus admission and source/runtime
  parity pass, run the physical-iPad Cut Analysis lane with representative
  short, controlled-ladder, Audi 4K/59.94 and 76,074-frame long sources at low,
  nominal and high sensitivity. Keep one warm-up plus seven balanced cold runs
  per lane and record exact detected/persisted frames, save/reopen, phase
  p50/p95/max, first boundary, total time, Vision requests, scratch/cache bytes,
  peak footprint, cancellation, progress, background/foreground recovery,
  energy/thermal state, current-session logs and owner-touch behavior.

## Popup, Settings and subtitle-style physical matrix

- [ ] `AB9M4Q2K7P`, `AC9P4M2Q7X`, `UI8S4Q2K7M`, `SG9M4Q2K7P`,
  `CS9B4M2Q7Y`, `SL9U4M2Q7Z`, `PM9K4Q2V7X`, `SB8T4M2Q9V`,
  `PB8T4M2Q9V`, `SS9T4M2Q8A` On iPad and compact iPhone, verify the retired Auto
  Caption controls and listed row/card/menu outlines are absent, shared trailing
  alignment and popup title/tab/footer geometry remain exact, the unified
  Text | Border | Shadow navigation works, and the shared per-tab and Start All
  controls preserve every retained toggle, model lifecycle, progress and
  selection action.

- [ ] `SL9G4M2Q8C`, `PS9G4M2Q8D`, `PV9G4M2Q8F`, `PV9A4Q2K7M`,
  `TS9M4Q2K7P`, `TS9W4Q2K7A`, `ZR9M4Q2K7P`, `PH9C4M2Q7U`,
  `BM9G4M2Q7S` Verify slider gestures and columns, preview-option taps and
  three-button geometry, multiplier-only sensitivity presentation, the restored
  red zoom button, distinct front/rear playhead colors and equal iPad bottom-menu
  optical gaps. Bind screenshots and touch results to each installed identity.

- [ ] `CT9U4M2Q7V`, `SP8K4M2Q7V`, `PT9K4M2Q7V`, `PB9K4M2Q7V`,
  `TU9M4Q2K7P` Verify factory/custom theme color editing, Prefix Style preview,
  fullscreen and transparent/burned exports, Settings-matching typography and
  footer Save reachability, plus Clip Transition popup geometry and cancellation
  on physical iPad and compact iPhone. Keep source/output readback and touch
  observations as separate evidence.

- [ ] `CI9G4M2Q8G`, `CI8T5M2Q7N`, `ST9L4M2Q7P`, `MI9P4D2Q7R`,
  `SI8T4M2Q9V` On iPad and compact iPhone, verify the clip/transition special
  icons, relocated Subtitle Time Format row, Project/File bottom-menu remap and
  exactly four 110% Touch Widget glyphs. Preserve original actions, ordering,
  cell geometry, hit targets and every unaffected glyph.

- [ ] `LP8T5M2Q7N`, `LG8T5M2Q7N` On iPad and compact iPhone, compare Settings
  and Subtitle Learning side by side: shared cards, toggles, value fields and
  footer actions; Correction Note back navigation; light, dark, split and
  custom themes; Dynamic Type; VoiceOver order and action reachability. In the
  row-warning popup and marker preview, prove title precedes detail, the Korean
  CPS value and limit use locale-aware numbers, no numbered prefix or joined em
  dash remains, and compact/regular scrolling preserves both lines.

- [ ] `WH8R4M2Q7V` On the exact iPad candidate used to author the Help capture,
  perform every documented Touch Widget, Playback Menu and sixteen Special
  Button gesture. Prove each live result matches its 12-fps Help animation and
  localized text, including cancellation and unavailable states. On iPad and
  compact iPhone, verify full Help and context-popup playback, looping,
  offscreen/background pause, Reduce Motion tap-to-play, Dynamic Type,
  VoiceOver, Obsidian Gold contrast, scroll reachability and aspect fit.

- [ ] `AL8R4M2Q7V` On iPad, verify language admission, Current Project/Files/
  Photos pairing, security-scoped and iCloud-backed selection, dataset export,
  style-policy fit, artifact import/verify/activate/remove/reset, cancellation,
  stale-source rejection, Dynamic Type and VoiceOver. Separately run the Mac
  boundary/timing and LLM-adapter trainer against source-disjoint held-out data,
  record metrics and checksum, then prove imported artifacts are consumed only
  by their admitted proposal runtimes without changing canonical frame truth.

- [ ] `TH8R4M2Q7V`, `TH0309S001` On the same source revision, compare built-in
  and custom theme switching plus idle editor updates with Instruments/signposts,
  then inspect all 36 built-in
  theme tiles plus My Themes, the right-side read-only editor preview and every
  create/rename/edit/duplicate/delete/reset path. Prove immediate draft preview,
  Cancel isolation, persistence/project transfer, zoom and pan hand feel,
  custom-theme touch/render p95, memory and thermal behavior,
  contrast under True Tone, Increase Contrast and Differentiate Without Color,
  Dynamic Type, VoiceOver order and another-device fallback.

## Font, avatar and support-flow physical matrix

- [ ] `CF9G4M2Q8B`, `FI9K4M2Q7V`, `FT8T3K9Q2M`, `FC8T4M2Q9V`,
  `FD8T4M2Q9V`, `FL8T4M2Q9V`, `FP9K4M2Q7V` On iPad, run the same Files-picker
  session with local-only fixtures
  `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaR.ttf` (SHA-256
  `81757e29122c9073f4007465ca172c4cfc87ecd110173f365f4c7eab61cc97df`)
  and `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaOTFR.otf` (SHA-256
  `c3519a3e7c28f953dd24045e4b26b959e076b2dd7ff7bdca4d03b6993132a400`).
  Prove picker presentation, import-stage diagnostics, app-owned copy, immediate
  and relaunch listing/registration, distinct face rendering, scroll-to-last,
  deletion, preview/project reopen and both output routes. Repeat the visible
  list/render/export checks on compact iPhone. Never bundle or commit the fonts.

- [ ] `SP8C4R2N7V` On the exact installed candidate, record
  version/build/embedded-SHA readback and repeat Subtitle Style > Speaker
  open/close on the crash-origin iPad Pro 12.9-inch (6th generation,
  `iPad14,6`) and compact iPhone. Visit every speaker slot and exercise prefix,
  avatar, playback, border and color controls, then Save, Cancel and reopen.
  Preserve current-session app/console logs and prove that no new Taption
  `.ips` appears. Keep XCUITest accessibility/control results separate from
  owner-finger visual, VoiceOver, Dynamic Type and hand-feel observations.
  - Recorded Debug automation subgates: clean app-source main
    `9029278b5c28297ac22a7276f25d23534e630e3a`, installed
    `com.taption.studio` `00.01.72 (174)` on the crash-origin iPad and compact
    iPhone, and exact Speaker XCUITest `1 / 1` PASS on each. Crash inventories
    stayed `34 -> 34` on iPad and `0 -> 0` on iPhone; current-session automation
    logs were collected from both. Test-only commit `a1f2ca07b` keeps the
    outside-dismiss tap relative to the popup instead of Dynamic Island system
    chrome. The installed-app service exposed bundle/version/build but not the
    embedded provenance file; the matching installed build product records the
    clean app-source SHA. Keep this item open for signed Release, independent
    embedded-SHA readback and the manual visual/accessibility gates above.
  - Recorded signed Release automation subgates: app-source main
    `26f608ad7d7ee8289d515f07b192048678616610`, installed
    `com.taption.studio` `00.01.73 (175)` on the same iPad and compact iPhone,
    and exact Speaker XCUITest `1 / 1` PASS on each in
    `RG8R4M2Q7V-speaker-release-26f608ad7-ipad-r1` and
    `RG8R4M2Q7V-speaker-release-26f608ad7-iphone-r1`. The build products contain
    matching provenance; independent installed-bundle SHA readback, Cancel,
    owner-finger visual, VoiceOver and Dynamic Type remain open.

- [ ] `SD8C4R2N7V` On the exact installed candidate, run the canonical
  `TEST_PLAN=speaker_diarization` beta-device console plan separately on the
  iPad Pro 12.9-inch (6th generation, `iPad14,6`) and compact iPhone. Record
  version/build/embedded SHA, requested and effective engine, fixture contract,
  progress, completion, assigned speaker IDs within the admitted `1...4`
  range, unchanged subtitle count/order/text/timing envelope, current console
  logs and absence of a new Taption `.ips`. The no-ground-truth lane requires
  media of at least 1,790 seconds with exactly 1,000 non-gap subtitles and a
  paired SRT. The ground-truth lane additionally requires a matching
  `.srt.taption.json` with labeled samples and at least two expected speakers;
  record permutation-invariant quality metrics. Run every release-admitted
  engine as a separate result. This runtime gate is independent of the
  `SP8C4R2N7V` Speaker-style popup gate and cannot be closed by XCUITest or
  Simulator evidence.

- [ ] `AP8T4M2Q9V`, `AT9G4M2Q8E`, `AB8T5M2Q7N`, `AV8T5M2Q7N` Verify the avatar reference
  template opens the system save browser and produces an exact `1800 x 1800`
  PNG at the chosen location. Prove the duplicate top-level pack importer is
  absent while the More Avatars importer remains. Separately prove saved avatar
  border styling in player/export and refresh of the special-button badge plus
  5x5 menu on iPad and compact iPhone.

- [ ] `AS8T5M2Q7N` On iPad and compact iPhone, verify Border Shape order
  `None -> Circle -> Square`, persistence and player/subtitle-only/burned-video
  parity. Prove the live line preview, adaptive English/Korean popup layout,
  bottom-right footer, outside-tap dismissal, Dynamic Type and VoiceOver with
  no clipped or off-screen control.

- [ ] `BR9K4M2Q7V` On physical iPhone and iPad, verify Report a Problem consent,
  bounded/redacted attachment readback, Mail-account availability, account
  selection, recipient/Bcc, Send and Cancel. Actual delivery/read receipt is a
  separate external result.

## Voice, navigation and direct-manipulation physical matrix

- [ ] `VD9T4M2Q7P`, `VP9H4M2Q7P`, `VS9R4M2Q7P` Verify Voice shows no touch-widget
  popup, leaves the full trackpad draggable, starts live replacement for the
  selected subtitle, commits after one second of verified silence, restores on
  re-tap cancel/failure and keeps playback plus boundary controls usable.

- [ ] `PS8L4Q2K7M`, `FS9X4M2Q7P` Reproduce save-failure Home navigation on the
  admitted iPad and bind the resulting app/container and iCloud logs. Reuse the
  fullscreen-seek gate to prove the dismiss control is inside the control bar,
  remains touchable and preserves frame-exact play/seek restoration.

- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P`,
  `MS9G4M2Q7V`, `MS9F4Q2K7P`, `SM8T5M2Q7N` On the connected iPad, keep the
  dragged subtitle under the owner's original fingertip anchor through
  reversals, first/last drops and edge scrolling. On every sampled touch,
  verify the timeline and subtitle editor show the same moving UUID and live
  order. Record raw finger target, grab offset, lifted range,
  p50/p95/max/count, same-session app/console logs, exact frame result, Undo and
  save/reopen.

- [ ] `SA8T5M2Q7N`, `AH8R4M2Q7V`, `TR8T4M2Q9V`, `TP8T5M2Q7V`,
  `SM8T4M2Q9V`, `UT8R4M2Q7V` On iPad and compact iPhone, verify whole-row
  movement and leading/trailing trim retain one dimmed origin arrow at exact
  `0.50` opacity while the active arrow follows the live guide on every sample
  across attached seams, snapping, reversal, cancel and release. Prove waveform
  pixels stay above arrow pixels while hit priority remains unchanged, with no
  duplicate visual or accessibility nodes on retained/fallback and
  dense/edit/normal surfaces. In Subtitle Time Edit, prove the large Start/End
  hierarchy, one canonical value per row, editable duration, direct entry and
  press-and-hold minus/plus one-frame controls; then prove the Time/Frame
  selector shape, absence of sign-toggle buttons and signed-value entry.
  Exercise every previous/following checkbox combination, duration-only
  selected-row behavior, signed cross-zero leading/trailing filler, cancel, one
  Undo, save/reopen, player, waveform and export frame truth.

- [ ] `GC29D6R8P4`, `GC9D6F2K8R` On one admitted iPad and compact-iPhone
  candidate, compare one-finger Global Canvas drags with Track Direction
  reversal Off and On. From a playhead position different from the touch-down
  position, the first moving sample and every reversal must place the project
  frame at the current finger X on the full-duration overview without zoom or
  sensitivity scaling; both ends must clamp exactly. The detailed playhead must
  remain fixed at center while video, ruler, waveform, clips and subtitles stay
  on that frame. A right/left Global Canvas drag must keep the same respective
  physical mapping in both settings, while Touch Widget, waveform, precise
  scrub and shuttle must still flip with the setting. Verify tap/marker and
  two-finger pinch remain distinct, and record exact finger/start/end frames,
  synchronized surfaces, owner-finger observation and current-session console
  logs. Focused Simulator prerequisites passed `79 / 79`, absolute-position
  drag `1 / 1` and pinch regression `1 / 1` under
  `ios/Reports/Focused/20260906T035940Z-GC9D6F2K8R-unit-r3/`,
  `ios/Reports/Focused/20260906T040053Z-GC9D6F2K8R-xcui/` and
  `ios/Reports/Focused/20260906T040243Z-GC9D6F2K8R-pinch-regression/`.
  The earlier direction prerequisite passed `35 / 35` under
  `ios/Reports/Focused/20260829T084341Z-SE29F6P8Q4-GC29D6R8P4-r2/`; none of
  these Simulator runs is physical-touch evidence. The current physical r6
  attempt built, signed and installed the requested runner but executed zero
  tests because the iPad timed out enabling UI Automation, so this row remains
  open pending Settings > Developer > Enable UI Automation and owner-finger
  observation.

- [ ] `SE29F6P8Q4` On an admitted physical iPad in landscape Subtitle Edit
  mode, verify the marked lower-left region shows one previous subtitle, the
  playhead subtitle fixed in the second row and every following row that fits.
  Play across real-subtitle and gap boundaries with the software keyboard up:
  the second row must follow the canonical frame without lag, the edit session
  and keyboard must remain, the caret must stay hidden while playing, and stop
  or natural end must restore it to the subtitle under the committed stop
  frame. Repeat at the first and last subtitle and capture rendered pixels,
  owner-finger behavior and same-session console logs. The focused Simulator
  prerequisite passed 35 / 35 in the report above; it does not prove physical
  playback, keyboard or touch behavior.

- [ ] `DT8R4M2Q7V`, `DH8R4M2Q7V` On the same hard-cut fixture and exact signed
  candidate, verify with owner-finger input that opening Clip Transition and
  changing effect, duration or audio leaves the video and effective transition
  unchanged until Apply; Cancel and outside dismissal must remain zero-mutation.
  Apply must publish the latest draft once. The 18pt square hard-cut handle must
  keep its idle color while ordinary, pressed, selected, popup-open and after
  Cancel, while its 44pt target and routing remain usable; an applied bow-tie
  retains its existing selected appearance. Record current-session pixels,
  frame truth, Undo, save/reopen and console logs separately from source tests.

- [ ] `FX8R4M2Q7V` After the package/schema/renderer prerequisite is admitted,
  verify all nine transition effects on physical iPad and compact iPhone using
  representative adjacent clips. Prove real A/B preview, replay/scrub and
  Reduce Motion fallback; Center/Start/End/Custom and linked/unlinked asymmetric
  frame values; effect-specific controls; exact 0/25/50/75/100% player/export
  pixels; subtitle visual-midpoint placement; SDR/HDR/alpha/audio behavior;
  Cancel zero-mutation, one Apply/Undo/save, old/new reopen and FCPXML/flatten
  parity. Record decode/texture/frame-time/CPU/RSS/thermal evidence separately
  from XCUITest control reachability.

- [ ] `SN8R4M2Q7V` On physical iPad, hold one start-edge drag and one end-edge
  drag continuously while leaving, entering, leaving and re-entering the
  four-frame magnet threshold at an exact adjacent-subtitle seam. Compare a
  zero-gap seam with one explicit silence row: both must show the snapped edge
  and subtitle guide before release, commit the last visible frame once, leave
  the neighbour unchanged and never open an overwrite/merge popup. Repeat with
  magnet Off and record frame truth, Undo, save/reopen and current-session logs.

- [ ] `WD8T4M2Q9V`, `VP8T5M2Q7N`, `VR8T5M2Q7N`, `NH8R4M2Q7V` Compare
  continuous physical drags on iPad and iPhone: upper-waveform one-finger
  navigation must match Touch Widget direction and frame truth; the video-player
  `ㄴ` handle must follow both directions, diagonal reversals and clamps; and
  every Canvas Adjust sample must visibly move the retained still surface before
  release and hand off to the real player with no jump or flash. Require
  synchronous p95/max `<= 4.167 ms`, physical 120-Hz presentation p95
  `<= 8.333 ms`, zero stalls and zero per-sample player/composition rebuilds.
  Reset Canvas must immediately synchronize all three sliders, reject late
  pre-reset callbacks and preserve the reset values after reopen. Record
  current-session latency, presentation, peak RSS and thermal evidence.

## On-device runtime-only gates

- [ ] `TH9P4I2Q8K` On physical iPad, open Display > Custom Theme color editing
  and verify the preview reads as a 4:3 iPad editor with top bar, tool rail,
  video/player badge, subtitle overlay and panel, timeline/waveform, bottom
  controls and popup. Change representative dark/light/accent/status colors and
  confirm immediate preview refresh, fit/reset/zoom/pan, clipping and VoiceOver;
  verify the real editor layout and saved theme payload remain unchanged.

- [ ] `UI9N4F2Q8K`, `UI9A4I2Q8K` On iPad and compact iPhone, visually verify
  that Auto Caption > Noise Filter and Settings > AI use the same card,
  spacing, value-control and footer-action style as their sibling menus while
  preserving every existing action, disabled state and VoiceOver target.

- [ ] `EN8V5Q2K7P`, `LG9F4M2Q7P` On physical iPad and compact iPhone, use
  admitted English and supported-language audio fixtures to prove learned-
  artifact-independent fallback, exact word/VAD/midpoint/cut frame timing,
  source/runtime policy identity, save/reopen and SRT/FCPXML parity without
  hard-coded language exceptions.

- [ ] `AP8K4M2Q7X`, `AT8T4M2Q9V` On one admitted build and fixed source/device/
  charger/thermal state, compare logged stage timestamps with displayed elapsed
  and estimate. Require coordinator-only Auto Caption-to-next-stage handoff p95
  at or below `100 ms`, classify any post-analyzer Cut tail separately, and
  record peak RSS/thermal behavior.

- [ ] `SC8T5M2Q7N` On Apple Intelligence-capable hardware, verify sentence
  suggestions only when the on-device Foundation Models runtime is available;
  verify the honest unavailable state while deterministic/dictionary word
  correction continues when it is unavailable.

- [ ] `PW8R4M2Q7V` On one exact installed candidate and current-session console,
  finish Auto Caption on physical iPad and compact iPhone, then verify only the
  finalized non-gap cues receive exact destructive-red word waves in both the
  normal row and active editor. Owner-finger tap a marked glyph once to open its
  suggestions; prove unmarked single tap, unmarked double tap, row selection and
  ordinary editing remain unchanged. Apply one word candidate and record one
  Undo plus save/reopen text and timing truth; Cancel/outside dismissal remains
  zero-mutation. Confirm player, Clip Edit, SRT and video output contain no
  proofreading chrome, memory-only findings do not persist, Apple Intelligence
  available/unavailable states remain honest, and no local-LLM UI or execution
  appears before `AI8R4M2Q7V` admission. The scan scope is only the finalized
  generated cues; provider selection is deterministic rules + UITextChecker,
  with Apple AI when supported and an approved local LLM only after admission;
  the marked word opens on one tap and findings remain memory-only. Record
  install readback and new `.ips` absence separately; Simulator or XCUITest
  does not close rendered-touch proof.

- [ ] `TR8T5M2Q7N` On physical iPhone and iPad, verify Apple Translation pair
  availability, system model download permission, translation, offline reuse,
  cancellation, stale-result rejection, memory and thermal behavior. Simulator
  menu/export proof does not close this runtime gate.

- [ ] `AI8R4M2Q7V`, `AI8S4M2Q7V`, `CG8P4M2Q7V` On physical iPad and compact
  iPhone, verify truthful Apple/local/manual capability states. Prove Qwen model
  download/checksum/delete and local translation, memory warning, thermal and
  cancel/stale handling. Separately prove explicit ChatGPT JSON copy/import,
  exact cue identity/order, preview then one Apply, clipboard clear,
  save/reopen/SRT parity and zero media/audio/voice or credential transfer.
  Simulator source/test proof does not close these device gates.

- [ ] `NF8R4M2Q7V`, `NR8R4M2Q7V` After the engine/artifact prerequisite is
  admitted, run Noise Filter and Taption Clear Voice on physical iPad and compact
  iPhone. Compare Off, WebRTC APM and Taption Clear Voice using
  headphones and speakers; verify background completion, A/B switching,
  waveform/VAD/Auto Caption/speaker/player/export routing, exact duration and
  channel layout, ALAC derivative readback, save/reopen, cancellation/low-space
  cleanup, blinded audio quality, runtime factor, RSS, energy and low-end thermal
  behavior. XCUITest control reachability does not replace listening or file
  readback.

- [ ] `TL8R4M2Q7V` On one exact signed candidate, compare the same named cues in
  the editor, normal and fullscreen player while paused, scrubbing and playing,
  Clip Edit, subtitle-only video, burned-subtitle video and exported SRT. The
  selected Preview Language and Auto Translation output style must republish all
  live surfaces immediately without changing canonical subtitle text. Record
  install/readback, render completion, output-file text and pixels, frame/FPS
  parity, save/reopen and current-session logs as separate facts.

  **Source-focused evidence (`2026-08-28`).** The current TL source and focused
  test diff compiles in the generic iOS `build-for-testing` run; the preserved
  log is `ios/Reports/TL8R4M2Q7V-focused-ipad-r1/TLFocused-build-r4.log` and
  ends with `** TEST BUILD SUCCEEDED **`. A named-test iPad attempt using the
  unsigned generic bundle stopped before test execution at installation with
  `MIInstallerErrorDomain Code 13 (0xe800801c, No code signature found)`;
  its log and result bundle are
  `ios/Reports/TL8R4M2Q7V-focused-ipad-r1/TLFocused-iPad-r1.log` and
  `TLFocused-iPad-r1.xcresult`. This is harness/unclassified evidence, not a
  focused-test PASS. No Simulator destination is available, so rendered and
  physical parity remain open.

  A signed focused-bundle retry also stopped before test execution because the
  local volume exhausted its free space; the preserved log is
  `ios/Reports/TL8R4M2Q7V-focused-ipad-r1/TLFocused-signed-r3.log`. A later
  retry using a mounted work volume was manually stopped during package
  compilation after prolonged network-file I/O and produced no test bundle;
  it is not build, install or test evidence.

  **Current source/simulator evidence (`2026-08-30`).** The focused translation
  suites now run on the same source candidate with exact selectors and the
  trailing `()` preserved: `TL30FOCT02` on the existing iPhone 16 Pro
  Simulator, `TL30IPAD01` on a regular iPad Pro 12.9-inch (6th generation)
  Simulator, and `TL30IPH001` on a compact iPhone SE (3rd generation)
  Simulator. Each result is `87 passed / 0 failed / 0 skipped`, with
  `executed_unit_count=87` in its zero-execution gate. The generic arm64
  simulator build and current-main Release device build also pass. These runs
  close the source and simulator checks; they do not replace the named-cue
  physical iPad comparison of player/Clip Edit/video pixels, output text,
  frame/FPS parity, save/reopen and current-session logs above, which remains
  open.

## Clip trim and Clip Edit owner-finger matrix

- [ ] `CT8H4M2Q7V`, `CM8H4N2Q7V`, `CA8H4P2Q7V`, `CS8H4P2Q7V`,
  `CE8H4P2Q7V`, `CV8T5M2Q7N` On regular iPad and compact iPhone, verify
  immediate trim from
  touch-down, no neighboring-clip ripple, subtitle-parity arrow geometry and
  outward direction, the smaller diamond-styled boundary handle, and the
  three-row per-clip subtitle viewport. Verify exact eight-card slots for 8 and
  9+ clips, stable slot width for 1 and 7 clips, the explicit compact 44 pt
  fallback, mixed-aspect fit without stretching, and stable selection, scroll,
  lift and reorder geometry through split-view/orientation resize. Keep
  horizontal filmstrip movement and vertical subtitle scrolling axis-separated;
  confirm reset/cancel/commit, frame truth, Undo/save/reopen and current-session
  console markers. XCUITest may cover the automatable path only; retain the
  owner-finger and visual checks above as separate evidence.

- [ ] `CE8D4S2K7V`, `SG8R4M2Q7V`, `CL8R4M2Q7V`, `CD8R4M2Q7V` On the exact
  installed candidate, use real media plus small, medium and hundreds-of-clips
  projects. Tap every clip class without movement and prove exact clip-start
  pause plus playhead/video/subtitle-editor identity, including explicit
  no-subtitle clearing. Prove complete multi-line cue text, `12 pt` row gaps and
  vertical scrolling; then cross the `8 pt` reorder threshold from thumbnail
  and subtitle regions in both directions, reverse, edge-scroll, cancel and
  release without a trailing tap. Exercise ordinary horizontal pan through
  both input surfaces and endpoints, matching Touch Widget direction and
  sensitivity. Require synchronous p95/max `<= 4.167 ms`, 120-Hz visible p95
  and max `<= 8.333 ms`, bounded `840 x 348 px` thumbnail decode, truthful cache
  metrics, zero timeouts/stalls/per-sample composition rebuilds and one Confirm
  Undo/save transaction after reopen. Bind cold/warm metrics, screen recording,
  current-session app and console logs to version/build/embedded SHA; XCUITest
  cannot replace owner-finger motion, visual spacing or thermal proof.

## Full-surface owner-observation closeout

- [ ] `QE8A4M2Q7V` After every automatable menu/function case has a named
  physical iPad XCUITest result, run compact-only, availability and differing
  routes on physical iPhone. Exercise real allowed/denied system permissions,
  Files/Photos outputs, configured share/mail effects, model/language
  download/delete, iCloud/project publication and reversible QE-owned cleanup;
  missing accounts or fixtures remain unmet prerequisites. Bind exact
  version/build/SHA, xcresult count, screenshots/recording, app/console logs,
  crash inventory and output readback to every case. Separately verify the
  remaining owner-finger feel, sustained motion, rendered pixels, audio quality,
  VoiceOver reading order, Dynamic Type reachability and thermal behavior;
  neither a screenshot nor XCUITest alone closes those observations.

## Subtitle file-export physical matrix

- [ ] `SE8T5M2Q7N`, `SF8T5M2Q7N` On iPad and compact iPhone, verify the final
  footer `Export SRT Subtitles` route for both video-backed and subtitle-only
  projects, then export video-backed SRT files
  through the real Files browser and prove the exact media stem is preserved
  for spaces, Unicode, dots, apostrophes and hyphens. Record system collision
  renaming separately, then verify project-sidecar/save/reopen readback and the
  exported subtitle contents without substituting an autosave or fallback
  project name.

- [ ] `RP8T5M2Q7N` On iPad and compact iPhone, delete managed projects through
  every supported exact-path, alias and in-flight persistence state and verify
  matching Home recents disappear without removing unrelated rows. Reopen the
  app and confirm the same canonical recent-project state.

- [ ] `TX8R4M2Q7V`, `MT8R4M2Q7V` After the export and multi-translation source
  prerequisites pass, use physical iPad and compact iPhone to export Original,
  Combined and Translated text to plain/speaker-tagged SRT, transparent subtitle
  video and burned video. Exercise One Language and All Selected Languages,
  exact stored order, partial failure/cancel, Files/Photos completion, collision
  replacement, Unicode media/language stems, output pixels/text, frame/FPS truth
  and reopened project files while canonical source rows remain unchanged.

## Encoded-video export and performance matrix

- [ ] `AV1R4M2Q7V` After codec/dependency admission, verify MP4, MOV, WebM and
  MKV AV1 import, thumbnail, seek, scrub, playback, editing, save/reopen and AV1
  export on representative physical iPad hardware and compact iPhone. Cover Main
  8/10-bit SDR/HLG/PQ, separately labelled Professional 12-bit, CFR/VFR, PTS,
  orientation, long-GOP, audio/silent routes and independent output readback.
  Bind FPS/frame/color/audio truth, cancellation, storage, memory and thermal
  metrics to the exact candidate. Direct dav1d is primary; offer the HEVC edit
  proxy only after this device evidence proves the admitted budget is missed,
  and never silently substitute HEVC output or AV1 alpha.

- [ ] `EN18HOT148`, `TE18ENGIN1`, `GH18ENCOPT`, `ENC7H3M9Q2`,
  `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` On the same admitted physical
  iPad and representative 4K fixture, run each matrix cell once rather than once
  per historical request.

  - Export repeated H.264, HEVC, HDR/10-bit and full-canvas HEVC-alpha outputs;
    bind each artifact to settings, source and installed identity.
  - Verify SDR BT.709, real HLG/PQ HDR, quality envelope, unchanged-audio packet
    passthrough, edited-audio AAC fallback without a cut click, duration,
    aspect/resolution, alpha metadata and transparent/opaque pixel behavior.
  - Record effective VideoToolbox encoder ID and hardware flag, Metal/direct-
    pool path, stage timings including writer backpressure, cancellation, total
    elapsed time, peak RSS and thermal state. Compare the exact fixture with the
    build-143 `551,936 ms` baseline and the build-148 heat report.
  - Force hardware unavailability once and prove the localized notice appears
    before any encode or output-file creation.
  - `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R` have a passing cue-exact Debug
    hardware baseline on `811d5d97f278a0eb83f628d1c5bd0f1f61f27005`, but
    may consume this Release matrix only after a new candidate is explicitly
    admitted. On that exact signed build also complete independent
    bundle/version/build/SHA readback, launch, current-session app and console
    logs, direct touch and non-empty subtitle-only alpha MOV readback.
