# Real Device Debug

이 파일은 Debug/Beta 전용 실기기 자동화 테스트에서 발견한 개선 필요 항목만 기록한다. TestFlight 업로드, 빌드 성공, 설치 성공은 실제 UX 동작 proof와 분리해서 판단한다.

## 운영 원칙

- Owner: 잼민이(서린)가 실기기 자동화 테스트 진행과 1차 검사 owner다.
- 덱스는 최종 실행, 로그 회수, handoff 채택/수정채택/보류/폐기 판정, 문서 반영 owner다.
- current-run 로그가 없는 과거 handoff 발견은 바로 개선 항목으로 확정하지 않고 `needs-current-run-confirmation`으로 둔다.
- 필수 증거는 `ios/Reports/BetaDeviceTest/<run-id>/` 아래 proof JSONL, `automation-latest.jsonl`, `automation-input.jsonl`, visual snapshot, termination status다.

## 2026-06-28 01.00.19 iPad Quick Basic Attempt

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` (`iPad Pro (12.9-inch) (6th generation)`)
- Command:
  `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260628T164145Z-quick-ipad-basic Scripts/run_real_device_validation.sh basic`
- Result: blocked before build/install/test.
- Exit: `3`
- Blocking log:
  `ios/Reports/BetaDeviceTest/20260628T164145Z-quick-ipad-basic/device-lock-state.log`
- Evidence:
  - `passcodeRequired: true`
  - `unlockedSinceBoot: true`

### Findings

| Status | Item | Detail | Next Action |
| --- | --- | --- | --- |
| blocked | iPad passcode lock blocks automation launch | `run_real_device_validation.sh` correctly stopped before staging or launching because the device was locked. | Unlock iPad, keep screen awake, rerun `basic`, then run `full` once. |
| needs-current-run-confirmation | HEVC route warning from older Jammini-read logs | Jammini reported older `20260627` logs with unsupported H.264 to HEVC route warnings. This is not accepted as current `01.00.19` proof yet. | Confirm or reject with fresh `01.00.19` iPad run logs before code action. |
| needs-current-run-confirmation | Cut exact candidate count from older Jammini-read logs | Jammini reported older cut-detection exact-frame mismatch. This is not accepted as current `01.00.19` proof yet. | Confirm with fresh `01.00.19` `automation-latest.jsonl` and analyzer output. |

### Rerun Checklist

1. Unlock the connected iPad and keep it awake.
2. Run:
   `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/run_real_device_validation.sh basic`
3. If `basic` completes, run:
   `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/run_real_device_validation.sh full`
4. Jammini inspects the run folder and writes a current-run handoff.
5. 덱스 updates this file with only current-run confirmed improvements.

## 2026-06-28 01.00.19 iPad Quick Basic Current Run

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` (`iPad Pro (12.9-inch) (6th generation)`)
- Version: `01.00.19 (75)`
- Run folder:
  `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/`
- Command:
  `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260628T164508Z-quick-ipad-basic-unlocked Scripts/run_real_device_validation.sh basic`
- Result: app installed, launched, logs copied, snapshots copied, app terminated, but `basic` failed.
- Termination:
  `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/device-terminate-status.txt`
  shows `status=terminated`.
- Jammini current-run handoff:
  `docs/archive_legacy/handoff_packets_20260708/review_real_device_ipad_validation_20260628_0148.md`
- `full` was not run because `basic` failed.

### Evidence

- Proof log:
  `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/real-device-basic-validation.jsonl`
- Analysis:
  `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/beta-device-test-analysis.json`
- Automation logs:
  - `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/automation-input.jsonl`
- Timeline analyzer:
  `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/nle-device-timeline-analysis.txt`
- Visual snapshots:
  - `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/device-test-output/beta-device-test-real_device_06_playback_progress.png`
  - `ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/device-test-output/beta-device-test-real_device_09_edit_mode_subtitle_editor.png`

### Summary

- `assertion_count`: `15`
- `assertion_failure_count`: `2`
- `workflow_failure_count`: `1`
- `completed_status`: `failed`
- `visual_snapshot_count`: `6`
- `missing_snapshot_files`: none
- `display_fps_max`: `120.0`
- `observer_fps_max`: `30.0`
- `frame_drop_count`: `0`
- `cpu_p95_percent`: `97.4`
- `codec_route_record_count`: `4`

### Confirmed Findings

| Priority | Status | Item | Current-Run Evidence | Next Action |
| --- | --- | --- | --- | --- |
| P0 | confirmed | Playback frame/time/playhead progress can stall during playback sampling | `real_device_playback_progress_widgets` failed. During `ui_is_playing=true`, `sample_frames` stayed `540@18.000` for all 6 samples, with `frame_before=540`, `frame_after=540`, `time_before_sec=18`, `time_after_sec=18`. The screenshot taken immediately after shows the UI later reached `00:19` / `F 590`, so both real update latency and assertion sampling timing must be investigated. | Inspect playback clock publication, video panel frame/time binding, playhead visual state update path, and the beta-device sampling window. Add a stricter post-`timeControlStatus == playing` wait before declaring UI progress failure only if the UI path is healthy. |
| P0 | confirmed | Video info popup remains open into edit-mode focus step | Step `08_video_info_popup_cancel` reports `probe_surface=popup_presented` and status `ok`, but step `09_edit_mode_subtitle_editor_focus` still has `ui_video_info_probe_surface=popup_presented`. The step 09 screenshot shows the `Video Information` modal covering the editor. | Make the real-device test actually dismiss/cancel the video info popup and assert the dismissed state before entering edit mode. Also verify the app exposes a reliable close route. |
| P0 | confirmed | Edit-mode focus probe reports timeline instead of subtitle editor | `real_device_edit_mode_subtitle_editor_focus` failed with `expected_surface=subtitleEditor`, `probe_surface=timeline`, `ui_edit_mode_probe_status=failed`. `automation-input.jsonl` shows text focus eventually reaches first responder for `field.subtitle_timeline_text.1`, but the mode remains `keyboard_navigation_mode=timeline`, so state/probe semantics are inconsistent. | After popup dismissal is fixed, retest. If still failing, align edit-mode focus state so the editor text field is the authoritative focus surface instead of the timeline segment. |
| P1 | confirmed-warning | H.264 to HEVC codec route warning appears in current basic run | The current proof log reports `codec_route_support=unsupported` and `codec_route_reason=No first-release codec route is registered for H.264 / AVC to H.265 / HEVC.` Capabilities indicate HEVC encode support is true, but route selection is unsupported. | Decide whether H.264 source in basic validation should use a no-transcode/pass-through route, suppress this diagnostic for normal playback, or register a first-release H.264 to HEVC route. Do not treat as playback proof failure until product route policy is confirmed. |
| P1 | confirmed-metric | CPU p95 remains high during quick run | Timeline analyzer reports `cpu_p95_percent=97.4`, with `frame_drop_count=0` and display FPS max `120.0`. | Keep as NLE/runtime performance follow-up tied to real-device playback proof, not as a build/TestFlight blocker by itself. |

### Passed Checkpoints In This Run

- Video and paired SRT staged and loaded.
- Launch interstitial and import-repair blocking surfaces were not active.
- Zoom widget model sequence completed.
- Touch widget drag moved to target frame with `latency_ms=269`.
- Global canvas full drag reached end frame with `latency_ms=268`.
- Playhead drag reached target frame with `latency_ms=267`.
- Video player touch play/pause route completed.
- Video information popup opened.
- Edit-mode playback highlight selected one matching subtitle.
- Special button navigation model routes completed.
- Keyboard-hide state routes completed.
- Normal special playback and repeat playback routes completed.
- Layout visual probe snapshot was captured.

## STT Medium Force Delete and Start Progress Proof (2026-06-28)

- Report: `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
- Analyzer: `beta-device-test-analysis.json` reports `assertion_count=16`,
  `assertion_failure_count=0`, `blank_state_required_passed=true`, and
  `failures=[]`.
- Medium unavailable/delete proof: `stt_menu_model_force_delete_medium_multilingual_aliases`
  reports `extra_delete_candidate_count=3` and `extra_remaining_file_count=0`.
- STT start proof: `whisper_recognition_started` reports
  `progress_fraction=0.12`, `progress_visible=true`,
  `progress_surface=bottom_menu`, `progress_accessibility_id=progress.stt_recognition`,
  `progress_sample_after_render_turn=true`, `tap_to_progress_elapsed_sec=0.0280945`,
  `whisper_parallel_worker_count=4`, `whisper_compute_mel=cpu_and_gpu`,
  `whisper_compute_audio_encoder=cpu_and_neural_engine`, and
  `whisper_compute_text_decoder=cpu_and_neural_engine`.
- Boundary: this proof uses the STT menu automation marker model path; the fully
  installed Small prewarm/cache-hit proof remains a separate required proof.

## NLE Playback Selection Diagnostic Batching Proof (2026-06-28)

- Reports:
  - snap on:
    `ios/Reports/BetaDeviceTest/20260628T0317-batched-selection-snap-on/`
  - snap off:
    `ios/Reports/BetaDeviceTest/20260628T0322-batched-selection-snap-off/`
- Purpose: reduce dense-boundary playback input-log file flush pressure by
  batching playback-origin `selected_subtitle_change` diagnostics while preserving
  visible selection and boundary-crossing evidence.
- Snap on analyzer: `failures=[]`, `playback_subtitle_boundary_crossing_count=70`,
  `display_fps_max=120.0`, `observer_fps_max=30.0`, `frame_drop_count=0`,
  `swiftui_publish_event_count=0`, and
  `playback_batched_selected_subtitle_change_count=69`.
- Snap off analyzer: `failures=[]`, `playback_subtitle_boundary_crossing_count=70`,
  `display_fps_max=120.0`, `observer_fps_max=30.0`, `frame_drop_count=0`,
  `swiftui_publish_event_count=0`, and
  `playback_batched_selected_subtitle_change_count=66`.
- Remaining risk: CPU p95 is still high (`95.8` / `95.9`), so this closes only
  the diagnostic flush pressure slice. SnapCandidateCache and per-drag hot-path
  touch summaries remain live follow-up work.

## Silence Segment Add/Edit/Delete Real-Device Validation (2026-06-28)

- Source Handoff: `docs/archive_legacy/handoff_packets_20260708/review_silence_real_device_validation_20260628.md`

### 1. 검증 흐름 및 검증 포인트
- **Silence Gap -> Add -> Edit Text**:
  - `addSubtitleFromSilenceSegment(gapSegment)` 후 `selectedSubtitleID`가 신규 생성 ID와 일치하며 `isGap == false` 인지 확인. 기본 텍스트가 `AppUIStrings.newSubtitleText`이고 전체 자막 수가 1 증가하며 기존 Gap 범위와 프레임이 일치하는지 검증.
- **Silence Row Delete**:
  - `deleteSilenceSegment(gapSegment)` 후 Gap 소멸 확인. 인접 좌우 자막의 경계가 중간 지점으로 밀착 연장되었는지와 `selectedSubtitleID`가 `nil`로 초기화되었는지 검증.

### 2. 최소 로깅 필드
- `surface` (normal_timeline_silence_plus_to_subtitle_editor 등), `action` (add, delete 등), `created_segment_id`/`deleted_segment_id`, `count_before_add`/`count_after_add`/`remaining_gap_count`, `text_matches_expected`, `start_frame`/`end_frame`, `selected_subtitle_cleared` 등.

### 3. False-Confidence Risks
- **Undo/Redo 시점 포커스/키보드 꼬임**: Silence 추가/삭제 후 연속 Undo/Redo 시 텍스트 포커스 바인딩 및 키보드 상태가 유지되는지 검증 필요.
- **아바타/화자 레이아웃 Fallback**: 생성된 자막이 `source/speaker == nil`일 때 아바타 및 화자 영역 레이아웃이 정상 렌더링되는지 검증.
- **1프레임 겹침 오차(Boundary Overlap)**: 삭제 후 인접 확장 연산에서 반올림 오차로 1프레임이 겹치거나 지터가 발생하는지 유닛 테스트 가드 필요.

## Taption Goal Proof Split Analysis (2026-06-28)

- Source Handoff: `docs/archive_legacy/handoff_packets_20260708/review_taption_goal_proof_split_20260628_0335.md`

### 1. False-Confidence Risks
- **BM/광고 설정 혼재**: Paid-first 유료화 출시 기조에 구 Banner/Remove Ads UI가 혼재해 있을 때, 빌드 성공에만 의존하여 릴리즈 정렬 상태를 신뢰하는 리스크.
- **WhisperKit 로컬 자원 증명**: 다운로드된 모델이 로컬 리소스임을 App Store 심사단에 정확히 기술/증명하지 못해 리젝당할 리스크.
- **Clear Voice 클리핑 가드**: 오디오 전처리 리미터 가드(-1 dBFS)의 정상 작동 여부를 정량적 비교 없이 신뢰하는 리스크.
- **재생 지연 및 웜업**: NLE 재생 성능이 120Hz를 유지하는지 드롭 프레임 실측 없이 신뢰하는 리스크.

### 2. 변경사항별 최소 iPad Proof 매핑
- **STT/WhisperKit API/모델 변경**: `run_whisper_progressive_device_proof.sh`를 구동해 HeyDealer 180s 클립 실기기 메트릭 수집.
- **BM 및 유료화 카피 변경**: 디바이스 visual 스냅샷을 통한 광고 노출 부재 및 UI 레이아웃 충돌 무결성 입증.
- **NLE 타임라인/제스처 변경**: basic/full 실기기 자동화 테스트를 수행하여 모든 어설션 통과 입증.

### 3. STT 전체 테스트 성공 조건
- 배터리 30% 이하 경고, 저전력 모드 감지, 임계 thermal state 도달 시 안전 취소 및 기존 자막 보존.
- STT 연동 중 사용자가 수동 편집한 자막(`user_edited` 상태) 덮어쓰기 방지 검증.
- 완료/취소/실패 시 생성된 임시 PCM 파일 및 중간 후보 SRT/JSON 파일(`STT1.srt`, `STT2.srt` 등) 정상 클린업 검증.

### 4. 로그/트레이스 최소 추가 기준
- 빌드/테스트 성공 시 출력을 억제하여 토큰 최소화 유지.
- `beta-device-test.jsonl`에 명시적인 세션 기동 앵커를 심어 파서 연동 보장.
- timing 보고서에서 오디오/자막 원본 텍스트를 배제하고 메타데이터만 로깅하여 보안 강화.

## 2026-06-28 01.00.19 P0 Basic/Full Clean Proof

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` (`iPad Pro (12.9-inch) (6th generation)`)
- Version: `01.00.19 (75)`
- Patch scope:
  - playback progress sampling now reads the playback clock's silent state while `isPlaying=true` and waits for AVPlayer active playback before sampling.
  - video info probe now proves both `popup_presented` and `popup_dismissed`.
  - edit-mode probe now resolves the subtitle editor text-focus contract without changing visible UI behavior.
  - hidden probe views ignore duplicate handling for the same request ID, preventing the video info popup from reopening before edit-focus verification.

### Clean Basic

- Run folder:
  `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/`
- Result: `completed_status=ok`
- Summary:
  - `assertion_count`: `15`
  - `assertion_failure_count`: `0`
  - `workflow_failure_count`: `0`
  - `visual_snapshot_count`: `6`
  - `missing_snapshot_files`: none
  - `display_fps_max`: `120.0`
  - `observer_fps_max`: `30.0`
  - `frame_drop_count`: `0`
  - `cpu_p95_percent`: `33.4`
- Evidence:
  - proof log: `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/real-device-basic-validation.jsonl`
  - automation latest: `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/automation-latest.jsonl`
  - visual snapshots: `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/device-test-output/`
  - termination: `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/device-terminate-status.txt` shows `status=terminated`
- Evidence note:
  - `automation-input.jsonl` was missing in this basic run because `device-copy-input-log` timed out. The full clean run below includes `automation-input.jsonl`.

### Clean Full

- Run folder:
  `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/`
- Result: `completed_status=ok`
- Summary:
  - `assertion_count`: `22`
  - `assertion_failure_count`: `0`
  - `workflow_failure_count`: `0`
  - `visual_snapshot_count`: `7`
  - `missing_snapshot_files`: none
  - `display_fps_max`: `120.0`
  - `observer_fps_max`: `30.0`
  - `frame_drop_count`: `0`
  - `cpu_p95_percent`: `44.1`
- Evidence:
  - proof log: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/real-device-full-validation.jsonl`
  - automation latest: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/automation-latest.jsonl`
  - automation input: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/automation-input.jsonl`
  - analysis: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/beta-device-test-analysis.json`
  - timeline analysis: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/nle-device-timeline-analysis.txt`
  - visual snapshots: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/device-test-output/`
  - termination: `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/device-terminate-status.txt` shows `status=terminated`

### Resolved P0 Evidence

| Status | Item | Clean Evidence |
| --- | --- | --- |
| resolved | Playback frame/time/playhead progress sampling | Full clean `real_device_playback_progress_widgets` passed with `player_active_for_sampling=true`, `sample_source=silent_video_state_during_playback`, and frames `540@18.000 -> 588@19.600`. |
| resolved | Video info popup remains open into edit-mode focus step | Full clean `real_device_video_info_popup_cancel` passed with `popup_presented=true`, `popup_dismissed=true`, and `probe_surface=popup_dismissed`. |
| resolved | Edit-mode focus probe reports timeline instead of subtitle editor | Full clean `real_device_edit_mode_subtitle_editor_focus` passed with `probe_status=ok`, `probe_surface=subtitleEditor`, and `ui_video_info_probe_surface=popup_dismissed`. |

### Remaining Follow-Ups

| Priority | Status | Item | Note |
| --- | --- | --- | --- |
| P1 | still-open-policy | H.264 to HEVC codec route warning | Still a route-policy decision, not a basic/full behavior proof blocker in this run. |

## 2026-06-28 Silence Segment UI Trace/Full Validation

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` (`iPad Pro (12.9-inch) (6th generation)`)
- Version: `01.00.19 (75)`
- Patch scope:
  - full validation now covers normal timeline silence `+` -> subtitle creation
    -> subtitle-editor text input of `test입니다`.
  - full validation now covers subtitle-editor silence row `Add`.
  - full validation now covers subtitle-editor silence row `Del`.
  - UI automation logs now include minimal action/surface/segment/count/frame
    fields for silence add/split/delete and subtitle text edits.
- Jammini handoff:
  - `docs/archive_legacy/handoff_packets_20260708/review_silence_real_device_validation_20260628.md`
  - Dex decision: 수정채택. The requested method map and logging fields were
    adopted; the delete assertion was narrowed from "all gaps are gone" to
    "the target silence gap is gone" because the trailing video gap is expected.

### Clean Basic

- Run folder:
  `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/`
- Result: `completed_status=ok`
- Summary:
  - `assertion_count`: `15`
  - `assertion_failure_count`: `0`
  - `workflow_failure_count`: `0`
  - `visual_snapshot_count`: `6`
  - `missing_snapshot_files`: none
  - `display_fps_max`: `120.0`
  - `observer_fps_max`: `30.0`
  - `frame_drop_count`: `0`
  - `cpu_p95_percent`: `45.8`
- Evidence:
  - proof log: `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/real-device-basic-validation.jsonl`
  - automation latest: `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/automation-latest.jsonl`
  - automation input: `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/automation-input.jsonl`
  - visual snapshots: `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/device-test-output/`
  - termination: `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/device-terminate-status.txt` shows `status=terminated`

### Clean Full

- Run folder:
  `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/`
- Result: `completed_status=ok`
- Summary:
  - `assertion_count`: `25`
  - `assertion_failure_count`: `0`
  - `workflow_failure_count`: `0`
  - `visual_snapshot_count`: `7`
  - `missing_snapshot_files`: none
  - `display_fps_max`: `120.0`
  - `observer_fps_max`: `30.0`
  - `frame_drop_count`: `0`
  - `cpu_p95_percent`: `35.2`
- Evidence:
  - proof log: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/real-device-full-validation.jsonl`
  - automation latest: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/automation-latest.jsonl`
  - automation input: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/automation-input.jsonl`
  - analysis: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/beta-device-test-analysis.json`
  - timeline analysis: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/nle-device-timeline-analysis.txt`
  - visual snapshots: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/device-test-output/`
  - termination: `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/device-terminate-status.txt` shows `status=terminated`

### Added Assertions

| Assertion | Result | Proof Fields |
| --- | --- | --- |
| `real_device_normal_silence_plus_add_then_editor_text_input` | passed | `surface=normal_timeline_silence_plus_to_subtitle_editor`, `text_matches_expected=true`, `text_length=7`, `start_frame=30`, `end_frame=60` |
| `real_device_editor_silence_row_add` | passed | `surface=subtitle_editor_silence_row`, `count_before_add=2`, `count_after_add=3`, `start_frame=30`, `end_frame=90` |
| `real_device_editor_silence_row_delete` | passed | `target_remaining_gap_count=0`, `total_remaining_gap_count=1`, `left_end_frame=60`, `right_start_frame=60`, `selected_subtitle_cleared=true` |

### UI Trace Fields

- `silence_segment_added_as_subtitle` logs `action=add`, `surface=silence_segment`,
  `source_segment_id`, `created_segment_id`, `count_before`, `count_after`,
  `start_frame`, `end_frame`, `start_sec`, `end_sec`, and `text_length`.
- `subtitle_text_edited` logs `action=edit_text`, `surface=subtitle_editor_text`,
  `segment_id`, `text_length`, and `was_gap_conversion`.
- `silence_segment_merged` logs `action=delete`, `surface=silence_segment_row`,
  `segment_id`, `count_before`, `count_after`, `start_frame`, `end_frame`,
  `midpoint_frame`, and `mode`.
