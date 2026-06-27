# ACTION_ITEMS.md

## 운영 규칙

- 이 파일은 현재 해야 할 live queue만 유지한다.
- 완료된 작업과 proof 요약은 `complete_action_item.md`로 옮긴다.
- 기각된 실험과 잘못된 검증법은 `waste_action_item.md`로 옮긴다.
- NLE 설계/증거 컨텍스트는 `docs/nle_engine/optimize.md`에 두고, 실행 항목만 이 파일에 둔다.
- Whisper/STT 설계/증거 컨텍스트는 `docs/speech_stt/Whisper_STT.md`에 두고, 실행 항목만 이 파일에 둔다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.
- 완전 NLE 전환 실행은 `docs/nle_engine/NLE_GOAL_PROTOCOL.md`와
  `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`를 따른다.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest release checkpoint: `01.00.19 (75)`
- latest TestFlight result: build `75`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `7919fed2-fa94-433b-8ee8-44d4b6384376`
- latest release tag: `v01.00.19`
- release baseline UI/UX contract: `v01.00.15`
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라
  AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다.
- completed NLE/Whisper/STT/AV1 proof summary is archived in
  `docs/planning_queue/complete_action_item.md`.

## P0. Release Ship Blockers

### `Recognition progressive one-line generation`

- Owner requirement: Recognition-generated subtitles must always be created as
  single-line subtitle rows. Do not auto-create multi-line generated subtitle
  text or split a generated subtitle into stacked visual lines.
- Real-time visibility is a release blocker:
  - pressing Recognition Start must immediately show an active progress bar outside
    the dismissed popup.
  - generated draft rows must appear progressively while Recognition is running,
    not only after completion.
  - the UI must make it obvious that subtitle generation is still active even
    during model download/finalization/preprocessing gaps.
- Performance target:
  - keep first visible draft latency, per-window snapshot latency, total elapsed
    time, SwiftUI publish budget, memory, thermal, and playback/edit responsiveness
    in focused logs.
  - prefer streaming/progressive updates and small UI publishes over blocking
    main-thread batch updates.
- Required proof:
  - connected iPad automation/log proof with first visible draft latency and
    `progress_visible=true`.
  - if the test starts from a video+subtitle pair, close subtitles with the
    subtitle-editor `[x]` first, verify the editor is blank while the video stays
    loaded, then start Auto Caption from that blank subtitle state.
  - `one_line_violation_count=0` or equivalent assertion for generated Recognition
    subtitles.
  - snapshot/progress logs showing multiple progressive draft updates before
    final completion on a non-trivial clip.
- Likely owner files:
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Speech/*`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Popups.swift`

### `Recognition VAD-on and fixed STT2 candidate`

- Owner requirement:
  - Recognition menu must show VAD as active/on by default because speech-region
    analysis is automatic in the Recognition path.
  - VAD must not appear as `off` while automatic Recognition analysis is enabled.
  - STT2 is not a model picker. It is one fixed secondary Whisper model with a
    simple `Use STT2` on/off control.
- Current first candidate for STT2:
  - prefer `openai/whisper-large-v3-turbo` as the source-model family because
    current upstream metadata marks it MIT, it is multilingual, and it is the
    speed-focused large-v3 derivative.
  - for Taption/WhisperKit integration, first validate the available CoreML
    variant `large-v3-v20240930_626MB` / `openai_whisper-large-v3-v20240930_626MB`
    because Argmax recommends it across iOS/macOS for multilingual accuracy.
  - keep `openai/whisper-large-v3` as a quality-only comparison point, not the
    default STT2 candidate, unless memory/thermal proof beats the turbo/compressed
    path on real iPad.
  - do not pick English-only Distil-Whisper variants for STT2 release behavior
    unless Korean/multilingual proof is explicitly re-established.
- Commercial/legal gate:
  - record source model id, converted model id, license, model card URL, upstream
    checksum/version, notices, and App Review/privacy copy impact before enabling
    public release behavior.
  - permissive license metadata is not enough by itself; final release still needs
    local-only processing proof, privacy disclosure, and no-surveillance/no-biometric
    misuse wording where applicable.
- Runtime contract:
  - STT1 remains the primary visible Recognition path.
  - STT2 runs only when `Use STT2` is on and device resource policy allows it.
  - If playback/editing stutters, memory pressure rises, battery is low, or thermal
    state worsens, STT2 must pause/skip/fail soft before STT1 or editor UI is
    degraded.
  - STT2 may improve only unedited generated rows; user-edited rows are protected.
- Required proof:
  - VAD indicator shows on/analyzing/complete instead of off during Recognition.
  - STT2 toggle off path has identical behavior to current single-model Recognition.
  - STT2 toggle on path logs model id, license/source metadata, coverage ratio,
    candidate count, selected-source ratio, latency, memory, thermal, battery, and
    cancellation behavior.
  - connected iPad proof verifies Korean and English clips, progressive visibility,
    one-line generated rows, playback/edit responsiveness, and clean model delete.
- Likely owner files:
  - `ios/Taption/Core/Release/Speech/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `docs/speech_stt/Whisper_STT.md`

### `Recognition menu naming: Auto Caption / 자동자막`

- Owner requirement:
  - Replace user-facing Korean `자막인식` naming with `자동자막`.
  - Replace user-facing English `Recognition` menu/action naming with `Auto Caption`.
  - Keep internal type/file names stable unless the implementation owner explicitly
    chooses a narrow rename; this item is first about visible product copy.
- Scope:
  - menu label, popup title, start button/progress status, Help text, accessibility
    labels, screenshots/test expectations, and release/App Store copy.
  - keep lower-level engineering docs free to mention `Recognition` when referring
    to existing owner files or code paths.
- Required proof:
  - Korean locale shows `자동자막` in the automatic-caption menu flow.
  - English locale shows `Auto Caption` in the same flow.
  - no remaining user-facing `자막인식` or ambiguous English `Recognition` label on
    the release surface.

### `Exit red-box visual cleanup`

- Owner requirement:
  - `종료` flow에서 보이는 빨간 박스를 삭제한다.
  - 이 항목은 owner가 지적한 visible red-box 제거만 다룬다. 종료 버튼/팝업의
    정상 동작, 안전한 종료 처리, 저장/검증/광고/프리미엄 상태는 바꾸지 않는다.
- First diagnosis:
  - 실제 빨간 박스가 종료 버튼의 의도된 스타일인지, Debug/Beta 검증 overlay인지,
    focus/accessibility/debug border인지, validation snapshot marker인지 먼저 식별한다.
  - source owner를 찾기 전에는 red 계열 색상 전체 제거처럼 넓게 수정하지 않는다.
- Required proof:
  - 수정 전/후 screenshot 또는 connected iPad visual proof로 빨간 박스가 사라졌음을 확인한다.
  - `종료` 동작 자체는 그대로 동작해야 하며, app termination/status log나 최소 UI
    smoke proof로 회귀가 없음을 남긴다.
  - Debug/Beta real-device validation overlay를 제거한 경우, 필요한 내부 검증 로그는
    계속 남아야 한다.
- Likely owner discovery:
  - 종료 버튼/팝업 UI owner, Debug/Beta validation overlay owner, accessibility/focus
    border owner를 `rg`로 먼저 좁힌 뒤 가장 작은 파일만 수정한다.

### `Video player L-handle topmost touch target`

- Owner requirement:
  - 비디오 플레이어의 `ㄴ`자 핸들은 일반모드와 편집모드 모두에서 `ㄴ` 모양 전체를
    포함하는 터치 영역을 가져야 한다.
  - 이 터치 영역은 레이어 제일 앞으로 올라와야 하며, hit-test에서 가장 먼저 입력을
    받아야 한다.
  - 보이는 핸들 모양은 유지하되, 터치 가능한 영역이 `ㄴ` stroke 일부나 좁은 코너
    포인트에만 걸리지 않게 한다.
- Interaction contract:
  - 일반모드와 편집모드에서 동일하게 자막 패널 너비 / 비디오 영역 높이 조절이
    시작되어야 한다.
  - 주변 비디오 플레이어, 자막 에디터, 타임라인, 팝업, 플레이헤드/슬라이스 입력과
    hit-test 경쟁이 생기면 `ㄴ` 핸들이 우선 입력을 받아야 한다.
  - 다른 조절 핸들, 텍스트 편집 포커스, 재생 제어, 자막 선택 동작을 깨지 않는다.
- Required proof:
  - connected iPad visual/input proof에서 일반모드와 편집모드 각각 `ㄴ` 전체 영역
    안쪽의 vertical stroke, horizontal stroke, corner를 터치해 drag가 시작되는지 확인한다.
  - minimal UI trace에 touch source, mode, hit target, drag start/end, resulting
    video/editor layout delta를 남긴다.
  - overlap/z-order 회귀가 없도록 편집모드 텍스트 포커스와 재생 컨트롤 근처 터치를
    함께 확인한다.
- Likely owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Release/EditorWidgetLayout.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`

### `Subtitle/video close controls for regeneration workflow`

- Owner requirement:
  - 자막 에디터 왼쪽 상단에 `[x]`를 추가해 현재 불러온 자막만 닫을 수 있어야 한다.
  - 비디오 플레이어 오른쪽 하단에 `[x]`를 추가해 현재 불러온 영상과 waveform을
    닫을 수 있어야 한다.
  - 자막 닫기는 STT/Auto Caption 재생성을 위한 blank subtitle state를 만들어야 하며,
    영상과 waveform은 유지한다.
  - 영상 닫기는 waveform과 player 상태를 같이 닫고, 사용자가 파일/앨범에서 다른
    영상을 다시 불러올 수 있게 한다. 자막 row는 별도 `[x]`로 닫기 전까지 보존한다.
- Required proof:
  - video+SRT pair를 불러온 뒤 subtitle `[x]`를 눌러 자막 row/source만 비워지고
    video loaded 상태가 유지되는지 확인한다.
  - 이후 Auto Caption/STT 테스트는 이 blank subtitle state에서 시작한다.
  - video `[x]`는 video/player/waveform state를 비우고 subtitle state를 보존해야 한다.
  - app-container/iCloud automation log에 `subtitles_closed_for_regeneration`,
    `video_closed` 이벤트와 preserved/cleared state fields를 남긴다.
- Likely owner files:
  - `ios/Taption/UI/Release/SubtitleEditorPanelView.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/TaptionTests/UI/ContentViewModelTests.swift`

### `release monetization / paid-first policy decision`

- Decide whether the first public release is paid-upfront/no-ads or free/ad-supported.
- Current docs still contain both older ad-supported roadmap language and newer
  paid-first Recognition release direction.
- After owner decision:
  - align `ProductManager`, `MonetizationManager`, Help, App Store copy, privacy copy, and screenshots.
  - remove or hide any release-surface conflict between ads, paid app, Remove Ads, and Recognition value claims.
  - prove free/paid/internal surfaces with focused logs or screenshots.

### `App Store closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, and review notes.
- Keep input/output support claims code-backed.
- Re-check open-source notices for WebRTC/libfvad and any speech/codec dependency used by the release candidate.
- Next release requires build number bump and `cd ios && Scripts/validate_version.sh`.

### `real-device automatic validation proof`

- Latest clean proof:
  - `2026-06-28` silence-segment UI validation reran connected iPad `basic`
    then `full` on `01.00.19 (75)` after adding full assertions and minimal
    UI trace fields for normal silence `+`, subtitle-editor silence row `Add`,
    subtitle-editor silence row `Del`, and subtitle-editor text input.
  - Basic clean run:
    `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/`
    (`assertion_count=15`, `assertion_failure_count=0`, `completed_status=ok`).
  - Full clean run:
    `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/`
    (`assertion_count=25`, `assertion_failure_count=0`, `completed_status=ok`).
  - P0 proof details are recorded in `docs/real_device_testing/debug.md`.
- Rerun command pattern for future Debug/Beta real-device validation:
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh full`
- 잼민이(서린)가 실기기 자동화 테스트 진행과 1차 검사 owner다.
- Future `full` runs should still follow a passing `basic` gate unless explicitly
  overridden for exploratory evidence.
- Required evidence:
  - proof JSONL copied from app container
  - `automation-latest.jsonl`
  - `automation-input.jsonl` when available
  - visual snapshots under `device-test-output/`
  - post-test app termination status
- Basic mode must verify video+SRT pair loading, zoom widget, touch widget drag,
  global canvas drag, playhead drag, playback frame/time changes, video info
  popup, subtitle-editor edit focus, special buttons, repeat playback, and
  layout visual probes.
- Full mode must also verify subtitle boundary resize, overwrite, diamond merge,
  split/delete, normal silence `+` -> subtitle-editor text input, subtitle-editor
  silence row `Add`, subtitle-editor silence row `Del`, precise playhead scrub,
  undo, and redo.
- STT/Auto Caption full proof must start from a blank subtitle state. If a fixture
  or user session loaded a video+SRT pair, the automation must tap subtitle
  editor `[x]`, assert `No subtitles loaded.` while the video remains loaded, and
  only then press Auto Caption Start.

### `change-scoped connected iPad auto verification`

- Owner requirement:
  - When a feature is modified or added, the repo must be able to auto-select the
    smallest relevant real-device validation plan and run it if a paired iPad is
    connected and unlocked.
  - This must verify the touched feature path, not only build/install/launch.
  - If no usable iPad is connected, locked, or unavailable, record an explicit
    blocked proof surface instead of substituting simulator proof or saying the
    feature was device-verified.
- Implementation direction:
  - add a script such as `ios/Scripts/run_changed_feature_device_validation.sh`.
  - input: `--base <sha>` / `--head <sha>` or current `git diff --name-only`.
  - output: a manifest under `ios/Reports/BetaDeviceTest/<run-id>/` containing
    changed files, matched owner groups, selected `TEST_PLAN`s, skipped plans,
    device id, lock-state result, command list, exit codes, and artifact paths.
  - use existing runners first:
    - `TEST_PLAN=basic_features ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=editor_workflow ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=speech_recognition ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=stt_menu_actions ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=nle_playback ANALYZE_NLE_TIMELINE_LOG=1 ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=device_regression ios/Scripts/run_beta_device_test.sh`
    - `TEST_PLAN=av1_route` / `av1_cancel_cleanup` only when codec/AV1 routes changed
    - `Scripts/run_real_device_validation.sh basic|full` when the change spans broad
      editor behavior or an owner explicitly requests the older basic/full path.
  - reuse `ios/Scripts/run_nle_validation_matrix.sh` for broad NLE changes, but
    keep this new script focused on changed-feature routing instead of always
    running the full matrix.
- First owner-path mapping:
  - `ContentViewModel+WhisperProgressiveRecognition.swift`,
    `ios/Taption/Core/Speech/*`, STT menu UI, or model lifecycle code ->
    `speech_recognition` and/or `stt_menu_actions`.
  - `VideoPlayerPanelView.swift`, `PlaybackRefreshClock.swift`,
    `TimelinePlayheadOverlayComponents.swift`, playhead/frame/time widgets,
    active subtitle sync, or subtitle-boundary playback hitch work -> `nle_playback`
    plus `basic_features` when visible playback controls changed.
  - `TimelineTrackpadView.swift`, `TimelineTrackpadGesturePolicy.swift`,
    `TimelineTrackpadCompletionPolicy.swift`, `TimelineViewportState.swift`,
    `NLEDragSkimmingPolicy.swift`, global canvas, touch widget, playhead drag,
    subtitle boundary handles, or slice handle work -> `basic_features` plus
    `editor_workflow`; add `nle_playback` when playback can run during the gesture.
  - subtitle editor focus, silence-row add/delete, overwrite/merge/split/undo/redo,
    popup dismissal, or keyboard paths -> `editor_workflow` and `device_regression`;
    run `run_real_device_validation.sh full` when the change touches multiple edit
    operations.
  - import/pairing/codec/AV1/transcode route changes -> `basic_features`, relevant
    codec plan, and media fixture proof.
  - localization/help/user-facing menu copy changes -> screenshot/visual snapshot
    evidence plus the smallest plan that opens the changed surface.
- Required checks:
  - detect connected devices with `ios/Scripts/list_test_devices.sh` or
    `xcrun devicectl list devices`.
  - check lock state before build/install and again before launch.
  - preserve quiet logs; success output should summarize manifest path and selected
    plans, while raw command output stays under `Reports/`.
  - fail closed when a changed owner path has no mapping: print the unmapped file
    list and require owner selection instead of silently skipping device proof.
  - never run this in App Store release behavior; keep it Debug/Beta-only.
- Required proof:
  - unit test the file-to-plan mapper with representative changed-file sets.
  - dry-run mode prints selected plans without installing.
  - connected iPad proof shows at least one mapped feature change selecting and
    running only the relevant plan(s).
  - unavailable/locked iPad proof records `device_unavailable` or `device_locked`
    with the lock/status log path.

## P0. NLE Migration Remaining Work

### `cut-boundary candidates`

- Goal: stitched video cut boundary에 subtitle boundary resize가 정확히 snap.
- Current policy:
  - sidecar/project metadata -> `cut_exact`
  - low-resolution background pre-scan -> `cut_detected`
  - drag 중 PySceneDetect/OpenCV-style analysis 금지, 후보 binary search만 허용
- Remaining actions:
  1. visual/performance proof에서 snap jump가 보이면 drag-session candidate snapshot lock 적용.
  2. playback 중 scan CPU/GPU 경합이 보이면 playback-aware defer scheduler 적용.
- Owner focus:
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/Core/Files/*`
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/*`

### `subtitle-boundary playback hitch / NLE structure`

- Symptom: playback still briefly hesitates at subtitle boundaries even when
  magnetic snap is on or off, so do not treat this as only a snap-toggle bug.
- Goal: derive an NLE-structured improvement plan that keeps playback smooth
  across subtitle boundary crossings while preserving edit accuracy.
- Required diagnosis:
  - separate AVPlayer/decode cadence, playback clock publication, active subtitle
    lookup, render-packet/cache rebuild, SwiftUI publish pressure, and boundary
    snap/resize state.
  - capture before/after logs that mark boundary crossing timestamps, frame/time
    widget updates, dropped-frame/stall samples, cache rebuild count, render packet
    sample count, and subtitle active-index changes.
  - prove the symptom with magnetic snap both on and off before selecting the fix.
- NLE direction:
  - playback must read a stable timeline projection/snapshot instead of recomputing
    edit-boundary state on the hot frame path.
  - boundary edits may update model state, but playback/render should consume a
    cheap immutable packet or indexed projection for the current frame.
  - defer nonessential boundary analysis, snapping candidate refresh, and cache
    rebuild work while playback is active.
- Required proof:
  - connected iPad playback proof over clips with dense subtitle boundaries.
  - 120Hz visual cadence / observer-source decoupling remains intact.
  - frame/time widgets, active subtitle, and rendered subtitle remain in sync across
    boundary crossings.
- Likely owner files:
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
  - `ios/Taption/UX/Release/PlayheadVisualState.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift`
  - `docs/nle_engine/optimize.md`

### `touch latency / Procreate-class input pipeline`

- Symptom: touch response feels much slower during editor interaction. Treat this
  as an input-latency bug, not only as a visual animation issue.
- NLE answer:
  - a more aggressive NLE owner split can make this faster if touch movement is
    currently blocked by document commits, boundary/snap recomputation, SwiftUI
    publishes, render-cache rebuilds, playback-clock work, or heavy diagnostics.
  - do not assume NLE alone fixed it; prove touch-down-to-preview, move-to-preview,
    and commit latency before/after on a connected iPad.
- Procreate / Apple-style input techniques to adapt:
  - use a raw high-fidelity touch path for the touch widget and timeline handles
    where SwiftUI gesture delivery is not fast enough.
  - consume UIKit coalesced touches so high-rate touch samples are not thrown away.
  - use predicted touches only for a visual preview layer, then correct to actual
    samples on the next committed frame so edits remain frame-accurate.
  - keep a Procreate-like stabilization layer: speed-aware smoothing, short-window
    moving average, and motion-filtering-style wobble rejection for drag/trackpad
    preview; keep it adjustable/disableable for precision operations.
  - lock gesture intent early after the minimum evidence window, then avoid
    re-arbitrating scroll/scrub/boundary-resize/slice intent on every move.
- NLE structure:
  - input preview owner: updates a lightweight overlay or render packet every frame.
  - command owner: commits the final model mutation at gesture end or at a bounded
    low-frequency checkpoint.
  - snap owner: reads a precomputed candidate snapshot and never performs heavy
    search on the touch hot path.
  - render owner: consumes immutable timeline/input packets instead of rebuilding
    SwiftUI view state on every sample.
- Minimal logs:
  - `touch_down_to_first_preview_ms`
  - `touch_move_to_visual_ms`
  - `touch_sample_rate_hz`
  - `coalesced_touch_count`
  - `predicted_touch_count`
  - `gesture_intent_lock_ms`
  - `swiftui_publish_count_per_drag`
  - `model_commit_count_per_drag`
  - `snap_candidate_lookup_ms`
  - `render_packet_rebuild_count`
- Required proof:
  - connected iPad drag/scrub proof on touch widget, playhead, subtitle boundary
    handles, red slice handle, and global canvas movement.
  - visual preview appears within one frame budget on supported iPads whenever
    possible, with no frame/time/subtitle sync regression.
  - smoothing must reduce jitter without creating an artificial laggy feel or
    changing final frame-accurate edit results.
  - validation must include magnetic snap on/off and playback running/not running.
- External reference concepts:
  - Apple UIKit coalesced touches / predicted touches / Apple Pencil handling.
  - Apple ProMotion 120Hz display guidance.
  - Procreate Brush Studio StreamLine, Stabilization, and Motion Filtering concepts.
- Likely owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UX/Release/NLEDragSkimmingPolicy.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Actions.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UX/Common/PlayheadVisualState.swift`
  - `docs/nle_engine/optimize.md`

### `runtime optimization / validation guard`

- Goal: NLE owner 변경이 120Hz visual cadence, AVPlayer observer-source
  decoupling, render-packet evidence, cache rebuild budget, and SwiftUI publish
  budget을 깨지 않게 유지.
- Remaining actions:
  1. playback / playhead / global canvas / subtitle segment regression이 보고되면 최신 beta-device
     `automation-latest` / `automation-input` 로그와 strict NLE analyzer 결과를 먼저 수집한다.
  2. NLE owner를 건드리는 변경은 validation matrix coverage basic features / editor workflow /
     UI visual proof / performance trace / Whisper STT / AV1 route를 유지한다.
  3. build/install/TestFlight success를 behavior proof로 말하지 않는다.

## P1. Release-Adjacent Backlog

### `subtitle video export includes source audio`

- 자막 출력 진행 중 자막영상을 만들 때 원본 비디오의 음성 트랙을 함께 포함한다.
- export path별 오디오 트랙 유지 여부, 무음/무오디오 소스 fallback, 싱크 drift,
  파일 크기/코덱 로그를 자동 테스트와 실기기 로그로 검증한다.

### `beta basic_features cut-boundary sampling truth`

- simulator `basic_features`에서 `background_cut_detection`이
  `sample_count=0` / `empty_no_detected_cuts`로 실패하는 경로를 분리한다.
- final status가 실패 assertion을 숨기지 않도록 유지하고,
  `AVAssetImageGenerator` 실패 원인/샘플 실패 카운트/환경 차이를 로그로 남긴다.
- Reference proof:
  `ios/Reports/BetaDeviceTest/20260627T134529Z-sim-video-info-strict/beta-device-test.jsonl`

### `first-release feature gating / internal-vs-release surface`

- hidden/disabled/upsell surface proof
- Help/App Store/popup wording conflict check
- Internal settings vs release surface check
- Debug/Beta-only automation, diagnostics, model-management, and test harness entries must stay out of App Store release behavior.
- Modernize TestFlight/internal-channel detection away from deprecated
  `Bundle.main.appStoreReceiptURL` without breaking sandbox/TestFlight routing.

### `edit-mode stabilization watchlist`

- Analyze latest iPad automation/input logs when owner reports regression.
- Split keyboard hide, overwrite popup, playback hitch by owner path.
- Preserve the current subtitle-editor edit focus contract unless owner changes it.

## P1. Recognition / STT Release Work

### `Recognition quality release gate`

- Prove on-device Recognition quality with Korean, English, noisy/low-volume,
  mixed silence/dialogue, medium, and long clips.
- Generated Recognition subtitles must remain one-line rows and visibly appear
  progressively during Recognition, not only after completion.
- Required evidence:
  - real iPad/iPhone logs, not simulator performance
  - subtitle count and duration distribution
  - first stable draft latency and total elapsed time
  - first visible draft latency and progressive snapshot count
  - memory, battery, thermal, cancellation latency
  - playback/scrubbing/edit responsiveness while Recognition runs
  - user-edited draft overwrite protection

### `Recognition model lifecycle hardening`

- Keep model selection/download/delete behavior aligned with the STT menu proof.
- Add checksum, rollback, partial-download repair, disk cleanup, and storage-pressure behavior before public release.
- Help and App Store review notes must say downloaded models are local ML resources, not executable code.

### `Recognition backend alternatives benchmark`

- WhisperKit remains the current primary path.
- Alternative backend candidates can become release candidates only if they match or beat WhisperKit on quality, speed,
  memory, battery, storage, privacy, App Review risk, timestamp support, and subtitle packaging.
- Candidate families:
  - Apple SpeechAnalyzer / SpeechTranscriber
  - Apple SFSpeechRecognizer on-device
  - whisper.cpp
  - sherpa-onnx / sherpa-ncnn
  - Vosk
  - Speech Swift / Soniqo
  - Picovoice Leopard/Cheetah

## P2. Post-Release Roadmap

### `iPad portrait refinement and iPhone support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit for timeline/footer controls
- low-memory iPhone Recognition/AVPlayer peak guard
- iPhone touch-target and 2D gesture arbitration proof for timeline scroll vs boundary handles

### `high-tier STT1/STT2/VAD ensemble`

- Keep single-model Recognition as default.
- VAD is automatic for Recognition and should be shown as active/on when the
  Recognition path is analyzing speech regions.
- STT2 is one fixed secondary Whisper model with a simple use/don't-use toggle,
  not a user-facing model picker.
- For eligible high-tier devices, benchmark optional `STT1 + STT2 + VAD` quality mode.
- Do not expose as public release UI until real-device memory/thermal/performance proof passes.

### `external AI subtitle review`

- First path: beta-only manual SRT AI review round trip.
- Future path: structured API provider mode for OpenAI/Gemini/Claude only after privacy, cost, provider-key,
  rollback, and UI review.
- Never send source media by default; subtitle text leaves device only after explicit user action and disclosure.

### `desktop-to-mobile recognition profile bridge`

- Import only schema-valid, checksum-valid, source-versioned Taption recognition profile packs.
- Use distilled static policies, not desktop LLM/LoRA runtime.

### `RNNoise audio noise reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
