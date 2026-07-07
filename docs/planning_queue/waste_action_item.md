# waste_action_item.md

다시 반복하지 않을 아이디어나 잘못된 검증법만 남긴다.

## 폐기 규칙
- 새 근거가 없으면 같은 실험을 반복하지 않는다
- 폐기 이유가 UX인지, 품질인지, 증거 부족인지 짧게 적는다

## Discarded

### `retained_tile_calayer_overlay_as_performance_fix`
- 결과: connected-iPad proof에서 retained-tile flag-on CPU p95가 flag-off보다
  악화됐다 (`93.9 -> 97.8`). CALayer retained tiles가 기존 SwiftUI path를
  제거하지 못하고 함께 존재해 오버헤드만 추가했다.
- 추가 실패: CJK subtitle parity와 large-segment fallback parity가 구조적으로
  실패했다. Retained CALayer vs SwiftUI Canvas/Text byte-identical parity는
  목표로 삼지 않는다.
- 결론: 폐기. Waveform/ruler/subtitle-static retained-tile lane은 negative
  evidence로 보존하되 main에 병합하거나 default-on하지 않는다.
- 대체: CPU 타깃은 already-cached rasterization이 아니라 reactive SwiftUI body
  re-evaluation, signature/fan-out cost, single render clock, FrameInput
  mailbox, and retained-spine isolation이다.

### `keyboard_layout_only_snapshot_as_keyboard_proof`
- 결과: 실제 소프트 키보드 증거가 아니었다
- 결론: 폐기

### `single_keyboard_context_for_all_edit_modes`
- 결과: subtitle editor와 timeline inline edit의 요구 UX가 달랐다
- 결론: 폐기

### `simulator_drag_only_as_touch_widget_truth`
- 결과: simulator drag만으로는 touch-widget 손맛과 edge behavior를 확정하기 어려웠다
- 결론: 폐기
- 대체: focused tests + longer fixture + 필요 시 connected iPad proof

### `visible_text_view_only_keyboard_hide`
- 결과: 편집 row가 화면 밖이거나 remount 중이면 visible `UITextView`가 없어도 edit session target은 살아 있을 수 있었다
- 결론: 폐기
- 대체: explicit keyboard hide는 `EditorMode.editing` session target과 pending hide intent 기준으로 처리

### `synchronous_focus_restore_during_playback`
- 결과: 재생 중 자막 경계마다 text focus를 즉시 복구하면 keyboard flicker와 playback hitch가 재발할 수 있었다
- 결론: 폐기
- 대체: 재생 중에는 inline text focus acquisition을 막고, 정지 시점에 deferred restoration만 허용

### `testflight_valid_as_behavior_proof`
- 결과: TestFlight `VALID`와 iPad install/launch 성공은 배포 가능성 증거일 뿐, edit-mode UX 재현 해결 증거가 아니었다
- 결론: 폐기
- 대체: keyboard/popup/playback 회귀는 최신 iPad automation/input log와 사용자 artifact를 source of truth로 판단

### `automation_timeout_container_logs_as_touch_proof`
- 결과: XCUITest runner가 `Timed out while enabling automation mode`로 test body
  진입 전에 실패한 뒤 복사된 app-container logs는 직전 세션 로그일 수 있고,
  touch latency / drag summary / edit L-handle evidence가 전부 `0`일 수 있었다.
- 반복 확인: `2026-07-02`
  `ios/Reports/BetaDeviceTest/c132-touch-latency-retained-render-20260702T015247Z/`
  역시 build/install은 통과했지만 automation mode timeout으로 test body 전
  실패했고, 복사된 automation logs mtime은 `2026-07-02 09:28:11`로 stale이었다.
- 결론: 폐기
- 대체: `/usr/bin/automationmodetool status`가 실제 enabled 상태이고 XCUITest
  body가 실행된 run만 touch behavior proof로 인정한다.
