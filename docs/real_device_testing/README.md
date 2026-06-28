# Real Device Testing

이 폴더는 Taption 실기기 자동검증 기능의 source 문서입니다. 자동검증 runner와 상세 UI 상태 로그는 Debug/Beta 검증 전용이며, App Store release 사용자 기능으로 노출하지 않습니다.

## Scope

- Script: `ios/Scripts/run_real_device_validation.sh`
- App runner: `ios/Taption/test/BetaDeviceTestRunner.swift`
- Log events:
  - `real_device_validation_started`
  - `real_device_validation_step`
  - `beta_device_test_assertion`
  - `real_device_basic_validation_completed`
  - `real_device_full_validation_completed`
  - `beta_device_test_completed`
- Snapshot artifact: `Documents/test/beta-device-test-*.png`
- Mac report folder: `ios/Reports/BetaDeviceTest/<run-id>/`
- Debug findings ledger: `docs/real_device_testing/debug.md`

## Ownership

- 잼민이(서린)가 실기기 자동화 테스트 진행과 1차 검사 owner다.
- 덱스는 기기 설치/실행 명령, 로그 회수, 잼민이 handoff 채택 여부 판정, 최종 문서 반영 owner다.
- 잼민이의 과거 로그 기반 지적은 current-run 증거가 없으면 `debug.md`에 `needs-current-run-confirmation`으로만 남긴다.

## Release Boundary

- Real-device validation is launched with `TAPTION_BETA_DEVICE_TEST=1`.
- The in-app runner is compiled inside the Debug-only beta-device test extension.
- `run_real_device_validation.sh` rejects `CONFIGURATION=Release`.
- Debug/Internal Beta keeps the screen awake while the app is running.
- App Store release channel follows the device screen-lock setting and does not run the validation plan.

## Commands

Basic validation:

```bash
cd ios
DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh basic
```

Full validation:

```bash
cd ios
DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh full
```

Optional media inputs:

```bash
cd ios
DEVICE_ID=<device-id> \
MEDIA_PATH=/path/to/video.mp4 \
SUBTITLE_PATH=/path/to/video.srt \
Scripts/run_real_device_validation.sh full
```

If `SUBTITLE_PATH` is not provided, the script stages a small same-basename SRT file so the app can verify video+subtitle pair loading.

For dense NLE playback proof, use `TEST_PLAN=nle_playback`, `STAGE_DENSE_SUBTITLE=1`, and run separate `FORCE_MAGNET_SNAPPING=1` / `FORCE_MAGNET_SNAPPING=0` passes with analyzer gates for dense paired subtitles and boundary crossings.

STT prewarm plus real touch-overlap proof:

```bash
cd ios
DEVICE_ID=<device-id> Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh
```

This runner stages media/SRT into appDataContainer `Documents/test`, runs the
physical-device XCUITest
`TaptionUITests/TaptionUITests/testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`,
pulls `latest.jsonl` / `input.jsonl`, then requires both beta STT analyzer
success and `analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap`
success. The app launch must not receive Mac-local `AISS_PRELOAD_*` or
`AISS_*_LOG_PATH` values in this physical lane.

## Basic Validation Order

The `basic` mode runs these checkpoints in order:

1. Load video with same-basename SRT pair.
2. Exercise zoom widget state and finish at fit/default scale.
3. Drag touch widget and measure response latency.
4. Drag global canvas from start to end and measure response latency.
5. Drag playhead and measure response latency.
6. Start playback and verify video frame/time plus playhead frame/time advance.
7. Toggle playback through the video player route.
8. Open the video info popup and let the probe dismiss it.
9. Enter edit mode and verify focus lands on the subtitle editor surface.
10. Play in edit mode and verify the highlighted subtitle matches the current playhead.
11. Validate special button model routes for `<<`, `>>`, `<-`, and `->`.
12. Validate keyboard-hide state routes while playing and while stopped.
13. Validate normal-mode special playback and repeat playback routes.
14. Capture visual probes for subtitle-editor drag and corner resize-handle state.

The runner logs `ui_current_frame`, `ui_current_time_sec`, `ui_selected_subtitle_id`, `ui_active_subtitle_id`, `ui_timeline_zoom_scale`, player readiness, edit-mode probe surface, video-info probe surface, and status message for each step.

For L-handle/topmost touch regressions, keep the proof surfaces separate:
basic/full visual probes and beta-model assertions can prove presence, target
size, route selection, drag-delta model behavior, and no-steal model assertions,
but they do not replace literal connected-iPad coordinate XCTest proof for the
actual `handle.video.bottom_left_resize` topmost drag capture.

## Full Validation Order

The `full` mode runs `basic` first, then validates subtitle segment operations:

1. Move segment arrows and verify duration changes.
2. Apply subtitle overwrite and verify only the retained segment remains.
3. Use the diamond merge route and verify merged text.
4. Split a subtitle segment with the two-point-down model route.
5. Delete a subtitle segment with the two-point-up model route.
6. Run long-press precise playhead scrub and capture a purple-playhead visual snapshot.
7. Run two-point undo and three-point redo model routes.

## Artifacts To Inspect

After a run, inspect:

- `real-device-*-validation.jsonl`: proof log copied from the app container.
- `beta-device-test-analysis.json`: assertion summary.
- `automation-latest.jsonl`: app automation log with UI state.
- `automation-input.jsonl`: interaction diagnostics log, if present.
- `device-test-output/`: copied `Documents/test` folder, including snapshots.
- `nle-device-timeline-analysis.txt`: timeline analyzer output when enabled.

Record confirmed failures and improvement candidates in `debug.md`. If the iPad
is locked, record the blocker with the `device-lock-state.log` path and rerun
after unlock instead of substituting simulator evidence.

## Help Copy Source

If internal Help or developer Help needs to mention this feature, use this wording:

> Real Device Validation is an internal Debug/Beta tool that automatically opens a staged video+SRT pair, checks playback, timeline movement, edit-mode focus, special controls, subtitle segment edits, and copies logs plus snapshots back to the Mac report folder. It is excluded from App Store release behavior.

Do not add this copy to user-facing release Help unless the product decision explicitly changes.
