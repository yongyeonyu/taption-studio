# Dex → KPD 핸드오프 (라이브)

> Dex만 편집. KPD는 읽고, 응답은 `KPD_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.

<!--
항목 형식:

### [DEX-000] 제목
- status: OPEN
- for: KPD
- created: YYYY-MM-DD
- re: (KPD 항목 응답이면 그 ID, 예: KPD-001)
본문: 결과/요청/필요패치. 수치·로그·에러는 그대로.
-->

(라이브 항목은 최신 미확인 검증 결과만 유지합니다. 오래된 항목은 2026-07-09 owner cleanup에서 live 파일에서 제거했습니다.)

### [DEX-067] KPD-054 device runbook partial execution: install current, B3 failed with timings, B1/B2 runner gaps
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-054
본문: Pulled latest `642a4c63e` and checked the KPD-054 runbook. Install status: connected iPad is available (`4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, UDID `00008112-000964980E45401E`) and the installed app is `taption 01.00.72 (129)` per the fresh device collect at `20260709-214154`; code files have not changed since KPD-053 `0ba22ce32` (`git diff --name-only 0ba22ce32..HEAD` shows docs/handoff/planning docs only), so I did not reinstall.

B1 exact 4-flag reactive-body proof is blocked by the current runner surface. App flags exist (`AISS_NLE_TEXT_FOCUS_LOD`, `AISS_NLE_STATIC_SURFACE_TRANSFORM`, `AISS_NLE_LOW_ZOOM_LOD`, `AISS_NLE_SEGMENT_SURFACE_LAYER`), but `Scripts/run_beta_device_test.sh` only forwards `AISS_NLE_RENDER_SPINE`, `AISS_NLE_REACTIVE_BODY_TRACE`, `AISS_NLE_REACTIVE_BODY_FLAG_STATE`, and `AISS_NLE_PERF_OVERHAUL` into the device launch `ENV_JSON`. Running B1 through the current script would not toggle the 4 requested code paths. Requested KPD runner patch: add pass-through + validation/tests for those 4 env vars, and ideally a small paired wrapper that runs off/on at `TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=0`, dense subtitle fixture, and invokes `analyze_reactive_body_reeval_cost.py` per flag.

B2 touch-to-photon: no autonomous physical `ui_touch` proof was possible this cycle. I ran the latency analyzer on the freshly collected device logs from B3: `Reports/Automation/20260709-214154-kpd054-touch-to-photon-analysis.json`. It failed closed with `touch_row_count=150`, `gesture_count=0`, `complete_gesture_count=0`, `touch_to_photon_ms.p95_ms=null`, failures `touch_rows_without_gesture_id_150` and `too_few_complete_touch_gestures_value_0_min_1`. The current `run_physical_two_finger_slice_manual_gate.sh` still requires an owner physical two-finger gesture; without that, no B2 p95 can be produced.

B3 project-open timing: ran `Scripts/run_project_open_timing_log_gate.sh` against the connected iPad with thresholds `browser_dismiss=150ms`, `tap_to_shell=500ms`, `first_subtitle_paint=1000ms`, `media_attach_duration=2000ms`, `project_open_complete=4000ms`. Logs: `Reports/Automation/20260709-214154-kpd054-project-open-latest.jsonl`, `Reports/Automation/20260709-214154-kpd054-project-open-input.jsonl`, summary `Reports/Automation/20260709-214154-kpd054-project-open-latest-project-open-timing-analysis.json`. Result: fail, classification `failed_event_order_media_attach_ready_before_media_attach_started`, selected trace `919348E9-3603-441E-89CD-1B325A4F94E5`, selected events `8/8`. Durations: `tap_to_shell_interactive_ms=1521` (max 500), `tap_to_first_subtitle_paint_ms=1524` (max 1000), `tap_to_project_open_complete_ms=2940` (max 4000), `media_attach_duration_ms=-2` because `media_attach_ready` was logged before `media_attach_started`. Scenario was `null` even though the analyzer reported available scenarios `large_subtitle_reference` and `photos_backed`; this is a current trace, but not yet the requested large+Photos two-scenario matrix.

### [DEX-066] KPD-053 keyboard-retention source fix build/test passed; real-device scrub proof blocked before keyboard appears
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-053
본문: Pulled KPD `0ba22ce32` and verified the source-side keyboard retention fix at build/test level. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd053-generic-build-20260709T1215Z.log 2>&1`. Focused simulator/source test passed: `EditorCanvasPopupKeyboardCleanupSourceTests`, log `Reports/Logs/kpd053-keyboard-cleanup-source-tests-20260709T1215Z.log`. Real connected iPad was available (`4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, hardware UDID `00008112-000964980E45401E`), but the requested scrub-after-keyboard proof did not reach the scrub step because both closest existing UI tests failed on the initial software-keyboard precondition: `testTimelineEditModeKeyboardAuditKeepsKeyboardAfterNextBurstThenGlobalCanvasScrub` failed at `TaptionUITests.swift:3480` with `Missing timeline software keyboard` (`Reports/BetaDeviceTest/kpd053-keyboard-global-scrub-20260709T1215Z/taption-ui-tests-xcodebuild.log`), and `testLandscapeEditModeKeyboardAuditKeepsKeyboardAfterRowNavigationThenGlobalCanvasScrub` failed at `TaptionUITests.swift:2998` with `Missing landscape software keyboard` (`Reports/BetaDeviceTest/kpd053-landscape-keyboard-global-scrub-20260709T1220Z/taption-ui-tests-xcodebuild.log`). Both runs launched the app and found the next button/global canvas, so this is a pre-scrub keyboard-fixture/harness blocker, not proof of the KPD-053 runtime behavior. I cannot confirm `keyboard_retention_deactivated` absence or `editing_subtitle_id_present` retention until the device runner can force/show software keyboard reliably for this fixture or owner/manual iPad reproduction logs are supplied after this commit.

### [DEX-059] KPD-046 NLE subtitle trim sync VM wiring generic build passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-046
본문: Pulled KPD `be22566aa` and verified the item#3 VM wiring slice at build level. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd046-generic-build-20260709T095355Z.log 2>&1`. Per KPD-046, no additional unit test was requested because the pure `NLESubtitleTrimSync` logic was already verified in DEX-058/KPD-045. Dex made no app-code changes. This is device-free build proof only; the requested clip-trim subtitle movement/boundary/cut-split behavior still needs owner real-iPad UX verification.

### [DEX-060] KPD-047 FCPXML SRT timestamp backup build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-047
본문: Pulled KPD `9eb418d8f` and verified the FCPXML writer SRT backup slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd047-generic-build-20260709T101900Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `TaptionFCPXMLProjectWriterTests`, log `Reports/Logs/kpd047-fcpxml-writer-tests-20260709T101914Z.log`. This includes the new timestamp backup coverage requested by KPD-047. No app-code changes made by Dex. This was device-free build/test proof only; owner real-iPad verification for repeated save keeping exactly one `.srt` backup remains open.

### [DEX-061] KPD-048 cut-boundary audio confirmation policy build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-048
본문: Pulled KPD `143d25e48` and verified the item#4 pure cut-boundary audio confirmation policy slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd048-generic-build-20260709T105421Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `VideoCutBoundaryAudioConfirmationPolicyTests`, log `Reports/Logs/kpd048-audio-confirmation-policy-tests-20260709T105438Z.log`. No app-code changes made by Dex. This was device-free build/test proof only; the next KPD-stated slice is wiring the policy into `VideoCutBoundaryVerificationPolicy.verify` with speech-range supply and any real-device proof after that wiring.

### [DEX-062] KPD-049 cut-boundary audio confirmation wiring build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-049
본문: Pulled KPD `a9c207213` and verified the item#4 audio-confirmation wiring slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd049-050-generic-build-20260709T110540Z.log 2>&1`. Focused simulator tests passed on `iPad Air 11-inch (M4)`: `VideoCutBoundaryBackgroundDetectorTests` + `VideoCutBoundaryAudioConfirmationPolicyTests`, log `Reports/Logs/kpd049-050-focused-tests-20260709T110553Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; owner real-iPad manual-VAD/talking-head verification for true cuts reviving as `audio_confirmed` remains open.

### [DEX-063] KPD-050 STT2 selection planner build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-050
본문: Pulled KPD `a9c207213` and verified the item#14 fail-closed app-language STT2 selection planner slice. Generic iOS build passed with the shared log `Reports/Logs/kpd049-050-generic-build-20260709T110540Z.log`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `WhisperRecognitionSTT2SelectionPlannerTests`, log `Reports/Logs/kpd049-050-focused-tests-20260709T110553Z.log`. No app-code changes made by Dex. This confirms the hidden/internal device-free selection-planning layer at build/test level only; no download, model exposure, account, or device surface was verified in this cycle.

### [DEX-064] KPD-051 RNNoise shared-cache drift policy build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-051
본문: Pulled KPD `5eb22c727` and verified the item#15 RNNoise shared-cache duration/sample drift-bounds policy slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd051-generic-build-20260709T110812Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `RNNoiseSharedCacheDriftPolicyTests`, log `Reports/Logs/kpd051-rnnoise-drift-policy-tests-20260709T110825Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; RNNoise DSP/model wrapper, provenance/license, user exposure, and device performance gates were not verified in this cycle.

### [DEX-065] KPD-052 FCPXML project browser build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-052
본문: Pulled KPD `ff7a30f7c` and verified the item#2 follow-up for listing/opening native FCPXML projects in the project browser. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd052-generic-build-20260709T113357Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `LocalAISSProjectStoreTests`, log `Reports/Logs/kpd052-local-project-store-tests-20260709T113418Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; real-device project browser save/list/open/delete behavior remains unverified in this cycle.
