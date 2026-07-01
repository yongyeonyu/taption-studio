# lesson_n_learned.md

Compact repeat-mistake ledger. Full historical text is archived at
`docs/archive_legacy/live_doc_full_snapshots_20260628/lesson_n_learned_full.md`.

## Current Rules

- queue 정리 요청은 구현으로 확장하지 않는다.
- connected iPad 설치 요청이 오면 `Scripts/install_connected_device.sh`를 우선 사용한다.
- touch-widget / timeline 문제는 screenshot만으로 판단하지 않는다.
- UI runner 실패와 앱 회귀를 같은 것으로 취급하지 않는다.
- keyboard layout flag만 켠 스냅샷을 실제 키보드 증거로 보고하지 않는다.
- 2026-06-28 이후 public v1 방향은 paid-upfront/no-ads다. 광고/무료 모드
  교훈은 historical/internal regression context로만 본다.
- 비디오 플레이어의 `VerticalVolumeSlider` / `VolumeSliderWindowOverlayManager`
  구조는 임의 삭제하지 않는다.
- 현재 release path는 AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다.
  Direct original-AV1 editor playback은 future gate다.
- 플레이헤드 시간/프레임 위젯과 자막 프리뷰 위젯은 측정 전에 tiny
  bootstrap/fixed width로 잠그지 않는다. 한 줄 텍스트는 줄바꿈 없이 전체
  intrinsic width를 먼저 확보하고, 명시적 두 줄 텍스트만 2줄 wrapping을
  허용한다. 현재 subtitle preview bootstrap/minimum width는 measured max
  `227.5pt`를 덮는 `240pt` 이상이어야 한다.
- 플레이헤드 UI acceptance는 좌측 time/frame 위젯, 우측 subtitle preview
  위젯, 플레이헤드 라인/핸들을 한 묶음으로 본다. 스냅샷만
  보고 닫지 말고 intrinsic width, viewport clamp, raw placement transaction
  로그를 함께 확인한다.
- 2026-07-01 KST: 비디오 정보 팝업은 수정불가 UI 계약이다. 비디오 플레이어의
  `button.video.info` / `popup.video.info` 경로는 항상 동작해야 하며,
  파일명/정보 버튼은 플레이어 오른쪽 상단에서 전체 파일명을 표시하는
  primary affordance다. 폭이 좁아도 filename 문자열을 임의 축약하지 말고
  줄바꿈/축소로 보존하며, 이 버튼의 `onRequestVideoInfo` 액션을 삭제하거나
  닫기/재생/키보드 보존 overlay로 대체하지 않는다.
  중앙 재생/일시정지 tap overlay는 `VideoPlayerPanelView` 내부 Route A SwiftUI /
  Route B UIKit keyboard-preserving 경로만 사용하고, `EditorCanvasView+Widgets`에
  별도 외부 center playback hit overlay를 다시 올려 우측 상단 정보 버튼을 덮지
  않는다. 중앙 playback hit layer를 XCUITest용 accessibility button으로 되살리지
  말고, center coordinate tap 또는 `video_center_playback_button_tapped` 로그로
  검증한다.

## NLE Proof Rules

- 시뮬레이터 성공은 connected-iPad behavior proof를 대체하지 않는다.
- Playback proof는 AV baseline, active subtitle sync, timeline render fan-out,
  SwiftUI publish pressure, cache rebuild, diagnostics I/O를 분리한다.
- 새 trace는 `ACTION_ITEMS.md`와 active handoff의 required event/field를 먼저
  대조하고, high-frequency 로그는 sampling/coalescing을 유지한다.
- 플레이헤드 핸들, 세로선, 빨간 slice grip, 시간/프레임 위젯, 자막 프리뷰
  위젯은 하나의 placement transaction으로 검증한다. 스크린샷만으로
  “안 날아감”을 닫지 말고 measured/applied width, min-width violation,
  handle-line desync 로그를 함께 확인한다. 특히 핸들 비행 재발은
  `playhead_line_x`, `playhead_handle_center_x/y`, `playhead_grip_center_x/y`,
  `playhead_drag_intent` 같은 raw 좌표 필드 없이 통과시키지 않는다.
- 재생 중 base playhead X와 live playback projection X가 벌어지는 것은
  핸들 비행 증거가 아니다. 플레이헤드/좌우 위젯 회귀 판단은 handle-line/
  grip-line desync, rail 이탈, widget measured/applied width, 현재 세션
  detachment 이벤트를 함께 필터링해서 닫는다.

## STT Proof Rules

- Auto Caption Start는 즉시 popup을 닫고 bottom-menu progress를 보여야 한다.
- Progressive rows는 최종 결과를 기다리지 않고 보이며, 바로 편집 가능해야 한다.
- Medium/partial model cleanup은 force-delete path를 유지한다.
- Medium/partial model cleanup은 base URL 직하만 보지 않는다. 모델 저장소가
  Documents로 이동하면 실제 잔여물은
  `WhisperModels/Menu/models/<repo>/.cache/huggingface/download/openai_whisper-medium`
  같은 깊은 cache 경로에 남을 수 있으므로, force-delete 후보와 테스트는
  repository cache depth까지 포함해야 한다.
- STT proof에서 raw edited text는 로그에 남기지 않고 hash만 남긴다.
- Large STT 실기기 proof는 iPad Downloads fixture인
  `디자인_주행성능_안정성까지*` 영상으로만 닫는다. 기본
  `/tmp/taption-heydealer-first180s.mp4` 또는 임의 fixture로
  `stt_large_document_picker_repro`를 통과시키지 말고,
  `required_media_filename_prefix` / `stt_large_downloads_fixture_filename_prefix`
  로그를 확인한다.
