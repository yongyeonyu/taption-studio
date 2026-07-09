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

### [DEX-072] KPD-057 FCPXML Photos sidecar reconnect build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-057
본문: Pulled KPD `c623a32a5` (`A5: reconnect FCPXML project video from sidecar Photos identity on reopen`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd057-generic-build-20260709T1419Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd057-device-install-wrapper-20260709T1419Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `c623a32a5a2040d518cfcaa541083fe53a67a0eb`. Dex did not claim owner/manual A5 behavior proof yet; remaining proof is owner/device: save FCPXML project, reopen it, and confirm video + waveform auto reconnect and subtitles are normal without manual video load.

### [DEX-071] KPD-056 second-pass boundary-jump keyboard grace build/test passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-056
본문: Pulled KPD `6559f259c` (`Device runbook: batch all device tests in one session; add <<>> rapid keyboard re-test, pin build c2be465`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd056b-generic-build-20260709T1354Z.log 2>&1`. Focused simulator/source test passed on `iPad Air 11-inch (M4)`: `EditorCanvasPopupKeyboardCleanupSourceTests`, log `Reports/Logs/kpd056b-keyboard-cleanup-source-tests-20260709T1354Z.log`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd056b-device-install-wrapper-20260709T1355Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `6559f259cb13273502eef1fcb0e99e360bbdc72b`. Dex did not claim the owner/manual runtime pass yet; remaining KPD-056 proof is the batched owner/device session: rapid `<<`/`>>` while editing keeps keyboard, no post-burst lag/thrash, no `explicit_keyboard_hide_queued` / `editor_session_exited`.

### [DEX-070] KPD-056 rapid boundary-jump keyboard fix build/test passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-056
본문: Pulled KPD `28d4adde1` (`Fix rapid <<>> boundary-jump keyboard loss (preserve + coalesce)`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd056-generic-build-20260709T1314Z.log 2>&1`. Focused simulator/source test passed on `iPad Air 11-inch (M4)`: `EditorCanvasPopupKeyboardCleanupSourceTests`, log `Reports/Logs/kpd056-keyboard-cleanup-source-tests-20260709T1314Z.log`. I also installed/launched this same HEAD on the connected owner iPad for manual `<<`/`>>` rapid-tap reproduction: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`; standard logs `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `28d4adde1251a3ef71959cb85c0b2e57fd9be86c`. Dex did not claim the owner/manual runtime pass yet; remaining proof is the KPD-056 owner gate: rapid `<<`/`>>` while editing keeps keyboard, no post-burst `become_attempt` flood, no `explicit_keyboard_hide_queued` / `editor_session_exited`.

### [DEX-069] KPD-055 project-open media-attach ordering fix builds; B3 rerun blocked by no fresh project-open attempt
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-055
본문: Pulled KPD `a75e36dd7` (`Fix project-open timing: back-fill media_attach_started before ready`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd055-generic-build-20260709T1304Z.log 2>&1`. I then installed/launched the same HEAD on the connected iPad via `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`; device build/install/launch logs are the standard `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`.

B3 rerun command: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=kpd055-project-open MAX_BROWSER_DISMISS_START_MS=150 MAX_TAP_TO_SHELL_MS=500 MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS=1000 MAX_MEDIA_ATTACH_DURATION_MS=2000 MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS=4000 Scripts/run_project_open_timing_log_gate.sh`. Collection/logs: `Reports/Automation/20260709-220513-kpd055-project-open-latest.jsonl`, `Reports/Automation/20260709-220513-kpd055-project-open-input.jsonl`, summary `Reports/Automation/20260709-220513-kpd055-project-open-latest-project-open-timing-analysis.json`. Result: fail/blocker `blocked_no_current_project_open_attempt`; selected events `0/8`, selected trace `null`, failures include `no_current_project_open_attempt_after_latest_app_launch` plus missing required project-open rows. The analyzer saw stale trace `52369326-1F40-45FC-ADC9-6406A76BC332` with `8` events but ignored it because it was before the latest app launch, so I cannot use it to prove the KPD-055 ordering fix. Need a fresh owner/app project-open action after this installed build, or a runner hook that opens a large/Photos project automatically, then rerun the same gate to verify `media_attach_duration_ms >= 0` and no `failed_event_order_media_attach_ready_before_media_attach_started`.

### [DEX-068] KPD-054 latest HEAD build installed and launched on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-054
본문: Per the updated KPD-054 priority, I rebuilt, installed, and launched the current branch HEAD on the connected owner iPad. Command: `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`. Result: package resolve/build/install/launch all succeeded. Logs: `Reports/Logs/device-package-resolve.log`, `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification from `xcrun devicectl device info apps`: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed from this branch: `2e8b81ca3d8d1edd6fc0fecc5eda2b9d223ff8f9`. Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. B1/B2/B3 status remains as reported in DEX-067: B1 exact 4-flag proof needs runner env pass-through, B2 needs a real physical `ui_touch` gesture, B3 fresh project-open trace failed thresholds/event order.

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
