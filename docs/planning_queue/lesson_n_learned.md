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
- Whisper model Download가 complete local cache를 발견해 네트워크 작업을
  건너뛰는 경로도 실제 artifact digest로 `taption-model-install.json`을 써야
  한다. 빈/stale checksum을 저장하면 다음 launch hydrate에서 mismatch repair
  또는 재다운로드처럼 보이는 상태가 재발한다.
- Whisper model hydrate에서 complete artifact set이 있고 실제 digest를 읽을 수
  있으면 checksum mismatch를 partial-folder cleanup으로 보내면 안 된다. 완전한
  모델 폴더를 삭제하면 사용자가 “모델을 매번 다시 받는다”고 보게 되므로,
  install-info를 현재 digest로 재작성하고 `checksum_mismatch_repaired_model_ids`
  로만 진단을 남긴다.
- Whisper model directory checksum은 Small에서도 수백 ms MainActor stall을 만들
  수 있다. download/prepare/prewarm/recognition completion/cancel/failure 경계에서
  전체 artifact digest를 계산해야 하면 utility/background task로 계산하고,
  MainActor에는 install-info write와 state update만 남긴다.
- Whisper model install-info는 메뉴 download/hydrate 경로뿐 아니라
  proof/direct `WhisperKitRecognitionRuntime.downloadModel*` 경로에서도 성공한
  모델 폴더 옆에 즉시 써야 한다. 런타임이 metadata를 읽기만 하고 쓰지 않으면
  실기기 proof가 매번 `model_install_checksum_source=artifact_digest`로 떨어져
  재다운로드/재검증처럼 보이고, Large overlap checksum-cache gate가 false fail
  된다.
- Whisper model UI metadata는 cached install-info에서만 읽는다. Version/size
  표시를 위해 SwiftUI 렌더링 시점에 모델 디렉터리 checksum이나 byte count를
  다시 계산하면 안 된다. Full SHA-256, source, path category는 compact row에
  노출하지 말고 install-info JSON, 로그, audit proof 또는 별도 detail surface로
  분리한다.
- Whisper model download 실패/취소/저장공간 정리 경로는 partial model
  artifacts를 지운 뒤 reason이 있는 cleanup/rollback 로그를 남겨야 한다.
  반쪽 모델 폴더가 남으면 다음 실행에서 installed처럼 보이거나 재다운로드
  증상으로 이어진다.
- Medium Whisper 모델은 단순히 runtime download flag를 켜서 복구하지 않는다.
  Taption-controlled manifest entry, local artifact checksum, expected byte
  count, non-executable download metadata, accepted download proof, and
  connected-iPad post-relaunch no-redownload proof를 분리해서 확인해야 한다.
  Byte-count mismatch도 checksum mismatch처럼 `medium_download_proof_missing`
  상태로 남겨야 한다.
- Medium runtime download flag는 evidence gate와 같이 움직여야 한다.
  `audit_medium_model_enablement_gate.py --require-blocked`가 현재 fail-closed
  상태를 지키고, `--require-accepted`는 connected-iPad manifest-accepted
  download proof와 post-relaunch Small/Medium/Large no-redownload proof가 둘 다
  있을 때만 통과해야 한다.
- WhisperKit/HuggingFace download가 반환하는 complete artifact 경로가
  canonical `Documents/WhisperModels/Menu/models/<repo>/<variant>`가 아니라
  `.cache/huggingface/download/<variant>`일 수 있다. 다운로드 직후와 launch
  hydrate 모두 이 cache 경로를 restore candidate로 보고 canonical Documents
  경로로 정규화해야 한다. 그렇지 않으면 같은 세션에서는 설치된 것처럼 보이다가
  앱 재시작 후 다시 다운로드처럼 보인다.
- Recognition parallelism proof는 final packet 상태만 보면 안 된다. 인식 중
  playback/edit 때문에 throttle이 걸렸다가 마지막 packet에서 idle로 끝날 수
  있으므로 completed 로그에는 `resource_governor_*_during_recognition`
  aggregate를 보존해야 한다.
- Recognition 중 active editor interaction은 모델 크기와 관계없이 UI 우선이다.
  Small 모델도 drag/text edit/split/delete 중에는 throttle 대상이 되어야 하며,
  playback-only Small 경로와는 따로 본다.
- Recognition 병렬화 proof는 playback/scrub/edit 값을 `not_measured`나 `0`
  default로 채우면 안 된다. Analyzer는 measured status, positive playback
  samples/frame progress/time delta, edit responsiveness sample/p95, 그리고
  recognition 중 interactive throttle aggregate를 함께 요구해야 한다.
- Comprehensive touch XCUITest에서 optional beta/basic-features subrun이 stale
  analyzer args로 실패해도 touch behavior failure로 합치지 않는다. Touch
  rows는 touch/lhandle/multitouch/slice/playback split analyzer evidence로
  판정하고, beta/basic analyzer drift는 별도 runner maintenance item으로
  분리한다.
- Direct proof 경로도 실제 앱 자동자막 경로와 같은 resource-governor
  state provider를 써야 한다. Proof-only stream에서 provider를 빼면 실제
  playback/edit 중 throttle이 가능한 코드라도 strict proof에서는
  `resource_governor_*_during_recognition`이 비어 false failure가 난다.
- 자막 텍스트 편집은 `timelineDragSession`을 만들지 않으므로, 자동자막 중
  text edit이 발생하면 짧은 interactive-edit window를 별도로 표시해야 한다.
  그렇지 않으면 Small 모델은 playback-only로 판단되어 editor lane에 양보하지
  않는다.
- Large Recognition beta proof는 background-lane priority 로그도 요구해야
  한다. `whisper_menu_recognition_background_lane_started` 없이 heartbeat나
  playback만 통과시키면 shared clip-audio cache 준비가 editor/playback lane과
  경쟁하지 않았다는 증거가 빠진다.
- STT2 fixed candidate는 proof-only actual execution과 public UI enable을
  분리한다. connected-iPad에서 fixed Large candidate 실행은 가능했지만 cold
  prepare가 약 67초, total STT2 latency가 약 75초였으므로, warm run이 9초대로
  내려와도 public 기본 경로를 바로 STT1+STT2로 바꾸면 안 된다.
- Proof-only STT2는 public UI/accessibility에도 새면 안 된다. 실제 runtime
  candidate proof가 존재해도 owner enablement와 cold Large prepare mitigation
  전에는 `Use STT2` toggle, compact STT2 status, and menu accessibility value를
  internal build gate 뒤에 두고, non-internal ViewModel toggle은 `internal_only`
  로그로 거부한다.
- STT2 final assembly proof는 completion 이벤트만 보면 안 된다. Connected
  iPad에서 Large STT2가 `download_completed` 뒤 `prepare_started` 상태로
  68초 이상 머무를 수 있으므로, proof log에는 `download_started`,
  `download_completed`, `prepare_started`, `prepare_completed`,
  `transcription_started`, `candidate_completed/failed`를 모두 남겨
  다운로드 문제, 모델 prepare 병목, transcription 병목을 구분한다.
- 비디오 플레이어의 `VerticalVolumeSlider` / `VolumeSliderWindowOverlayManager`
  구조는 임의 삭제하지 않는다.
- 비디오/자막 close `X`의 red 50% dim affordance는
  `EditorCloseIndicatorVisualContract`의 `34pt` hit target, `24pt` red dim,
  opacity `0.50` 계약과 `close_indicator_red_dim_visual_contract` analyzer
  gate로 먼저 고정한다. 이 계약은 landscape와 portrait proof를 분리해서
  확인한다. `media-open-waveform-vad-basic-20260702T052000Z`가 landscape
  loaded-video snapshot을, `portrait-close-indicator-proof-20260702T073111Z`가
  required portrait geometry result, `1024x1366` loaded-video snapshot,
  `portrait_loaded_video_snapshot_count=1`, and
  `close_indicator_visual_contract_passed=true`를 증명한다. 앞으로 이 영역을
  바꾸면 두 proof surface가 모두 유지되는지 확인해야 한다.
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
  `requestVideoInfo()`는 비디오 정보 팝업을 띄우기 위해
  `editorMode = .normal(...)`로 강제 전환하면 안 된다. 자막 에디터/타임라인
  텍스트 편집 포커스는 팝업 표시/닫기 이후에도 보존해야 한다.
  중앙 재생/일시정지 tap overlay는 `VideoPlayerPanelView` 내부 Route A SwiftUI /
  Route B UIKit keyboard-preserving 경로만 사용하고, `EditorCanvasView+Widgets`에
  별도 외부 center playback hit overlay를 다시 올려 우측 상단 정보 버튼을 덮지
  않는다. 중앙 playback hit layer를 XCUITest용 accessibility button으로 되살리지
  말고, center coordinate tap 또는 `video_center_playback_button_tapped` 로그로
  검증한다.
- 2026-07-07 KST (Photos album reopen 회귀, `d99fb0849`로 해소): Photos-backed
  프로젝트의 per-clip `ph://` 식별자는 **stale 실형식 식별자**일 수 있다
  (분할 클립은 부모 sourceURL을 verbatim 상속, 저장도 verbatim; 프로젝트 레벨
  식별자만 세션 중 재선택으로 갱신되면 둘이 갈라진다). 복원 결정 트리를
  shape 열거로만 넓히면 새 shape마다 회귀가 반복되므로, per-clip 재부착이
  전멸(전부 `asset_not_found`)하면 프로젝트 레벨 식별자로 1회 로드해 단일
  split-root 클립들에 fan-out하는 폴백(`recovered_project_level_fallback`)을
  최후 안전망으로 유지한다. 단, 프로젝트 식별자와 매칭되는 클립이 다른
  계보에 있으면 fan-out하지 않는다(엉뚱한 영상 부착 방지).
- `asset_not_found` + `photo_access_status=granted` 조합은 권한 문제가 아니라
  식별자 continuity 문제로 먼저 본다. 같은 세션의 직접 Photos 픽커 성공은
  Photos 파이프라인 대조군일 뿐 프로젝트 reopen 증거가 아니다.
- 기기 로그 캡처의 파일명 라벨(예: `after-489fd31d`, `post-a409c9d`)은 설치
  시점만 의미한다. 로그 안 reopen 세션이 실제로 어느 빌드에서 돌았는지
  (`app_launched`의 build 필드, 세션 타임스탬프 vs 커밋 타임스탬프)를 대조하기
  전에는 그 캡처로 수정 성공/실패를 판정하지 않는다. Photos reopen 건은 세
  캡처 모두 수정 이전 build 120 세션이어서 세 차례 hotfix가 pre-fix 로그로
  평가될 뻔했다.
- swift-testing(@Test) 함수 단위 `-only-testing`은 괄호 포함 셀렉터
  (`.../testName()`)여야 매칭된다. 괄호가 없으면 0개 테스트가 돌면서 exit 0
  으로 끝나 false-pass처럼 보이므로, focused test는 xcresult의
  passed/total 수까지 확인하고 닫는다.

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
- High-tier STT1+STT2 proof is not automatically STT1+STT2+VAD proof. A run can
  prove dual-model runtime, memory, thermal, battery, playback/edit
  responsiveness, and subtitle patch publishing while still leaving VAD open.
  If the proof log has `runtime_vad_elapsed_sec=0` and no explicit
  `vad_status=complete`, record it as STT1+STT2 resource proof only and keep
  the full ensemble hidden/internal. Keep a fail-closed analyzer gate for this
  (`--require-vad-runtime-evidence`) so future same-session proof cannot pass
  without VAD status, elapsed time, and segment count.
- Passing STT1+STT2+VAD runtime/resource proof still is not approval to make the
  ensemble default. Keep public/default enablement behind an owner decision and
  a separate final assembly quality gate for timestamp alignment and selected
  source behavior.
- The final assembly quality gate must reject `proof_only_benchmark` STT2 runs.
  A connected-device proof can pass STT1/STT2/VAD runtime, memory, thermal,
  battery, playback/edit, and subtitle patch checks while still failing
  `--require-high-tier-final-assembly-selection-proof` until the log contains
  explicit `final_assembly_status=complete`,
  `final_assembly_output_policy=stt1_protected_stt2_vad_aligned_patch`,
  selected-source decisions, nonzero `stt2_selected_source_ratio`, and bounded
  STT2/VAD alignment error.
- Passing the final assembly quality gate is still not public/default
  enablement. The 2026-07-02 connected-iPad proof passed final assembly with
  STT2 selected-source ratio `0.84` and VAD alignment error `0.0s`, but Large
  STT2 prepare still took `68.372s`; keep the path hidden/internal until owner
  approval plus prewarm/prepared-cache or explicit queued UI is in place.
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
- Recognition/NLE overlap proof의 `playback_toggle_responsiveness_p95_ms`는
  legacy total metric이다. 이 값에는 start command 이후 프레임 진행을
  확인하기 위한 deliberate 500ms wait가 포함되므로, command latency처럼
  읽고 playback code를 최적화하지 않는다. command 지연 판단은
  `playback_toggle_start_command_p95_ms`, observation wait 판단은
  `playback_frame_progress_wait_p95_ms`를 사용한다. player가 준비되지 않은
  샘플은 command/wait p95 요약에 0ms로 포함시키지 않는다.

## RNNoise Proof Rules

- RNNoise source acceptance and model artifact acceptance are separate gates.
  The reviewed source commit/archive can be pinned while the model remains
  blocked. For the current Xiph artifact, `model_version` equals the model
  tarball SHA-256 and `download_model.sh` constructs the official
  `rnnoise_data-<sha>.tar.gz` URL. Pin artifact name, checksum, byte count, and
  contents, but keep `model_license_named=false` until a separate model license
  surface is accepted.
- RNNoise lifecycle proof can be local/hidden before release, but it must not
  imply app-target integration. Version display should be derived from pinned
  manifest metadata, and delete proof must show RNNoise-owned folders are
  removed without touching Whisper model folders or the shared clip-audio cache.
- 영상 로드 직후 waveform/VAD 자동 시작은 구현 존재만으로 닫지 않는다.
  `basic_features` proof에서는 raw automation event
  `waveform_speech_region_auto_start_requested`,
  `waveform_speech_region_load_started`, `waveform_load_started`, 그리고
  `waveform_partial_loaded` 또는 `waveform_loaded`를 확인하거나, proof log의
  `media_open_waveform_vad_auto_start` state assertion을 확인해야 한다.
  특히 beta device media 준비 경로처럼 실제 media-open helper를 우회하는
  테스트 경로가 있을 수 있으므로, proof assertion과 automation raw event를
  모두 보고 "영상 불러오면 바로 waveform/VAD가 시작됨"을 닫는다.
  Portrait proof도 별도 gate로 유지한다.
  `portrait-waveform-vad-gate-20260702T095917Z`는 실제 iPad의 현재 열린
  `디자인, 주행 성능, 안정성까지!` 영상에서
  `portrait_loaded_video_snapshot_count=1`,
  `media_open_waveform_vad_auto_start_assertion_passed=true`, and
  `portrait_media_open_waveform_vad_auto_start_passed=true`로 통과했다.
