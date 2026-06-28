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

### `Recognition VAD-on and fixed STT2 candidate`

- Owner requirement:
  - Recognition menu must show VAD as active/on by default because speech-region
    analysis is automatic in the Recognition path.
  - VAD must not appear as `off` while automatic Recognition analysis is enabled.
  - STT2 is not a model picker. It is one fixed secondary Whisper model with a
    simple `Use STT2` on/off control.
- Current implementation status:
  - VAD defaults to on and remains visible as on during the current single-runtime
    progressive Recognition path.
  - `Use STT2` is now a fixed-candidate toggle with metadata/logging only.
  - Current runtime mode remains `single_whisperkit_progressive`; STT2 and VAD
    runtime fields must honestly log `not_run` until the second runtime path is
    benchmarked and enabled.
  - connected iPad proof `current-stt2-proof-fields-device` now records the rich
    STT2/VAD not-run diagnostics in the copied `stt_menu_actions` proof JSONL,
    including source/model/repository/license metadata, candidate count,
    coverage ratio, selected-source ratio, latency, memory, thermal, low-power,
    battery, VAD runtime, and cancellation fields.
  - connected iPad blank-state hard-gate proof
    `stt-blank-state-speech-hard-gate` / `stt-blank-state-menu-hard-gate` now
    requires paired SRT staging and analyzer-required `[x]` close assertions
    before Auto Caption/Recognition generation.
  - connected iPad progressive proof
    `stt-progressive-locale-ko-20260628` now records Korean clip identity fields:
    `locale=ko-KR`, `language_code=ko`, `clip_id=heydealer-ko-first180s`,
    `media_sha256`, `media_byte_count`, and `proof_run_id`.
  - connected iPad warm-start progressive proof
    `stt-first-visible-warm-ko-20260628T064313Z` now passes the fast
    first-visible gate: `proof_prewarm_before_timer=true`,
    `proof_timing_baseline=post_prepare_start`,
    `prestart_prepare_elapsed_sec=24.196`,
    `model_prepare_elapsed_sec=0`,
    `first_visible_draft_latency_sec=0.350`,
    `recognition_first_visible_draft_latency_sec=0.350`,
    `progressive_update_count=2`, generated subtitle count `26`, and
    `one_line_violation_count=0`.
  - current cold-start replay intentionally fails the new total
    first-visible gate because model prepare dominates before Recognition can
    publish; keep cold latency visible as a UX/prewarm risk instead of hiding it
    behind the warm metric.
  - Internal C102 STT support review keeps runtime STT implementation blocked:
    English proof still needs an accepted Taption-owned English fixture, and
    STT2/VAD runtime remains `not_run` under `single_whisperkit_progressive`.
    The next safe non-runtime slice is cold/prewarm lifecycle diagnostic clarity:
    distinguish `direct_prepare` cold start from `prewarm_task` reuse in
    Recognition status/log wording without claiming STT2 runtime or English
    acceptance proof.
  - installed-Small menu proof
    `stt-prewarm-heartbeat-current-20260628T1609Z` proves the Start button
    shows Recognition progress immediately at `progress_fraction=0.08` and
    reuses `recognition_prepare_source=prewarm_task` with
    `recognition_prepare_cache_hit=true`.
  - installed-Small prewarm proof now also hard-gates lightweight UI
    responsiveness during prewarm: the connected-iPad run reports
    `main_actor_heartbeat_p95_ms=17.308`,
    `main_actor_heartbeat_max_ms=17.352`, and analyzer `failures=[]` under
    `--require-whisper-menu-prewarm-ui-responsiveness`.
  - C95 installed-Small proof now separates Start progress from live subtitle
    proof: the connected-iPad run
    `stt-start-live-c95-20260628` passes with `failures=[]`,
    `tap_to_progress_elapsed_sec=0.032`,
    `whisper_progressive_live_snapshot_elapsed_sec_min=0.517`,
    `whisper_progressive_one_line_violation_count_max=0`, and
    `matching_whisper_progressive_live_editable_record_count=1`.
    The beta analyzer now requires live snapshot, one-line, and live-editable
    gates for the installed-Small prewarm wrapper; Jammini placeholder test names
    are not used.
  - C96 implements STT cancel/failure temp-row cleanup. `ContentViewModel` now
    tracks live `.recognizing` draft IDs separately from stable generated rows,
    and cancel/failure/Stop cleanup removes only unprotected live recognizing
    rows. User-edited protected rows and rows under an active drag/session are
    preserved to avoid data loss. The cleanup emits one compact
    `whisper_progressive_temp_rows_cleanup` record with candidate, removed,
    protected-preserved, drag-session, pending-clear, and remaining subtitle
    counts. Jammini/Hangyeol handoffs
    `review_taption_stt_temp_row_cleanup_20260628.md` and
    `review_taption_stt_c96_cross_check_20260628.md` are modified-adopted for
    the data-loss guard direction; their placeholder test commands are rejected
    in favor of the actual `ContentViewModelTests` owner path.
  - C10 drag guard now defers progressive Whisper snapshots while
    `timelineDragSession` is active, retains only the latest pending packet, and
    flushes it after boundary drag finish/cancel once protected ranges are
    refreshed. Focused simulator tests cover boundary defer/finish/cancel.
  - C100 local slice changes the visible VAD lifecycle from the static `VAD on`
    state to `VAD running` during Start/active Recognition and `VAD complete` on
    successful completion, while keeping the runtime truth fields honest as
    `vad_runtime_status=not_run` until a real VAD runtime is enabled. The
    immediate Start log now records `vad_status=running`; completion records
    `vad_status=complete`.
  - C100 also hardens the busy `Use STT2` toggle path. If Recognition is already
    busy, the ignored-toggle log now includes requested/current STT2 state, the
    fixed candidate metadata, `stt2_runtime_status=not_run`, VAD not-run fields,
    and battery/thermal/resource context without starting or cancelling any
    second runtime.
  - Jammini handoffs
    `review_taption_stt_p0_vad_stt2_gap_20260628.md` and
    `review_taption_stt2_gap_20260628.md` are only partially adopted. The
    direction to keep STT2/VAD not-run diagnostics visible is accepted, but the
    UserDefaults-default-off, SpeechAnalyzer hot-swap, and placeholder test
    claims are rejected because the current shipped path is fixed-candidate
    metadata on top of `single_whisperkit_progressive`, not a second engine.
  - keep this item live for separate English connected-iPad clip proof, faster
    first visible draft latency, and final release privacy/App Review review for
    the fixed STT2 candidate. The C100 connected-iPad proof
    `ios/Reports/BetaDeviceTest/c100-vad-stt2-touch-overlap/` verifies the new
    VAD wording in current-session app-container logs: Start has
    `vad_status=running`, completion has `vad_status=complete`, and both keep
    `vad_runtime_status=not_run` / `stt2_runtime_status=not_run`.
- Current first candidate for STT2:
  - `openai/whisper-large-v3-turbo` is the source-model family candidate because
    the official model card lists `license: mit`, it is multilingual, and it is the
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
  - record source model id, converted model id, current license/source metadata,
    model card URL, upstream checksum/version, notices, and App Review/privacy copy
    impact before enabling public release behavior.
  - Current code records `source_license=mit` and
    `license_metadata_status=source_license_mit_checked_2026-06-28_release_review_required`.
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
  - current Korean warm-start proof passes the fast first-visible gate and the
    installed-Small prewarm heartbeat gate passes. The connected-iPad physical
    XCUI prewarm-plus-current-drag overlap proof is now covered by
    `ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`, which stages
    media/SRT into appDataContainer `Documents/test`, launches
    `TaptionUITests/TaptionUITests/testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`
    without Mac-local preload/log overrides, collects app-container
    `latest.jsonl` / `input.jsonl`, and requires both beta STT proof analysis
    and `analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap`.
    Latest connected-iPad run
    `ios/Reports/BetaDeviceTest/stt-prewarm-touch-overlap-xcui-20260628-r3/`
    passed with `xcui_status=0`, `beta_analysis_status=0`,
    `stt_touch_analysis_status=0`, beta `failures=[]`, timeline `failures=[]`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=8.183791665942408`,
    `input_touch_trackpad_first_mode_lock_p95_ms=5.329416671884246`,
    `stt_prewarm_touch_overlap_count=2`, and
    `stt_prewarm_touch_overlap_max_ms=37.0`. Remaining gates are accepted English
    fixture proof, cold/prewarm lifecycle wording, and final release privacy/App
    Review review for the fixed STT2 candidate.
  - Jammini/Seryn follow-up
    `docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_gap_20260628.md`
    is modified-adopted for the proof-runner false-confidence risks: prewarm can
    finish before drag, fixture staging can silently fail, test runner success can
    be misreported without xcresult confirmation, and overlap timestamps must come
    from the same app-run clock domain. Its direct `devicectl copy-to Documents`
    sketch is not accepted as-is; keep the implementation on the repo-owned
    `run_beta_device_test.sh` appDataContainer staging and
    `collect_device_automation_log.sh` collection path.
  - Jammini/Seryn implementation follow-up
    `docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_impl_20260628.md`
    is modified-adopted for the physical XCUI runner direction. Its direct target
    app `FileManager.documentDirectory` suggestion is not accepted because the UI
    test runner sandbox is not the target app sandbox; the landed path keeps
    target-app fixture staging in the shell runner and uses app-container log pull
    plus analyzer replay as the proof gate.
- Likely owner files:
  - `ios/Taption/Core/Release/Speech/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift`
  - `ios/Scripts/run_whisper_progressive_device_proof.sh`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `docs/speech_stt/Whisper_STT.md`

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
- Current implementation status:
  - normal-mode L-handle touch target is now 44x44 and edit-mode video L-handle
    touch target is 96x96 while the visible `ㄴ` shape stays anchored to the
    original corner.
  - edit-mode video L-handle now keeps the visible corner above the keyboard edge,
    uses an explicit frontmost transparent hit overlay, and logs
    `topmost_z_index` / `hit_test_priority`.
  - latest patch adds a window-level UIKit pan overlay for the edit-mode video
    L-handle, keeps the `handle.video.bottom_left_resize` accessibility target on
    the touch owner, and logs `editor_layout_l_handle_window_gesture_installed`,
    hit-surface diagnostics, and `editor_layout_l_handle_drag` with
    `hit_surface=window_pan_overlay`.
  - 2026-06-28 follow-up guard: the edit-mode window pan now starts only when
    the current `window.hitTest` owner is the L-handle hit view. This keeps the
    frontmost L-handle route intact while preventing warning popups/modals from
    being bypassed by the window-level pan recognizer.
  - Jammini/Yujin handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_video_l_handle_touch_20260628.md`
    was 수정채택: the topmost/window overlay audit was useful, and the popup
    hijack risk became the hit-test owner guard. Jammini/Seryn follow-up
    `docs/agent_communication/sentinel/handoffs/review_taption_l_handle_hit_test_guard_20260628.md`
    was also 수정채택; placeholder proof wording was replaced with current
    Taption commands/artifacts below.
  - connected iPad changed-feature proof `current-l-handle-drag-proof-device`
    passed `basic_features`, `editor_workflow`, and `device_regression` with
    model-level drag-delta/no-steal assertions for normal and edit vertical
    stroke, horizontal stroke, and corner probes.
  - connected iPad changed-feature proof
    `current-l-handle-hit-test-guard-device-20260628T062623Z` passed
    `basic_features` and `editor_workflow`: analysis JSON reported
    `completed_status=ok`, `assertion_failure_count=0`, and L-handle model
    assertions confirmed `handle.video.bottom_left_resize`, 96x96 edit target,
    `hit_test_priority=frontmost_l_handle`, `topmost_z_index=10000`, edit
    vertical/horizontal/corner drag deltas, and nearby no-steal. Automation logs
    recorded window gesture install/hit-surface readiness and no
    `editor_layout_l_handle_window_gesture_rejected` event during the model run.
  - normal-mode actual XCUI coordinate drag/no-steal proof passes in
    `testLHandleNormalActualDragAndNoStealProof`.
  - simulator actual XCUI coordinate drag/no-steal proof now passes for edit mode
    in `testLHandleLandscapeEditingActualDragAndNoStealProof`.
  - keep this item live until connected-iPad XCTest UI automation can run the
    same edit-mode literal coordinate proof; current iPad attempts still fail
    before test body with `Timed out while enabling automation mode`.
- Required proof:
  - connected iPad visual/input proof에서 일반모드와 편집모드 각각 `ㄴ` 전체 영역
    안쪽의 vertical stroke, horizontal stroke, corner를 터치해 drag가 시작되는지 확인한다.
  - minimal UI trace에 touch source, mode, hit target, drag start/end, resulting
    video/editor layout delta를 남긴다.
  - remaining hard gate is literal edit-mode coordinate proof for
    `handle.video.bottom_left_resize`, not only layout/hit-test model proof.
  - overlap/z-order 회귀가 없도록 편집모드 텍스트 포커스와 재생 컨트롤 근처 터치를
    함께 확인한다.
- Likely owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`

### `release monetization / paid-first policy decision`

- Decision: first public release is paid-upfront/no-ads.
- Runtime policy is already mostly aligned: public release resolves paid-active,
  ad surfaces and Remove Ads surfaces are hidden, and Recognition quality remains
  part of the paid app value.
- Remaining blocker:
  - run a release packaging/privacy audit for live AdMob plist keys, SKAdNetwork
    metadata, linked ad SDKs, public Remove Ads exposure, stale roadmap copy, and
    App Store/privacy copy conflicts.
  - keep internal Debug/Beta StoreKit/ad regression surfaces documented as
    non-public if they remain in the target for tests.
  - prove public release, beta/internal, and debug surfaces with focused logs or
    screenshots before App Store closeout.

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
- 잼민이(서린)가 분석한 실기기 P0/P1 리스크, 로그 최소화 기준 및 침묵(Silence) 세그먼트 검증 흐름 분석은 `docs/real_device_testing/debug.md`에 반영되었습니다.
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
- All STT/Auto Caption work must test generation from a blank subtitle state.
  If a fixture or user session loaded a video+SRT pair, the automation must tap
  subtitle editor `[x]`, assert `No subtitles loaded.` while the video remains
  loaded, and only then press Auto Caption Start from scratch.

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
- Current implementation status:
  - C89 adds a playback-only playhead subtitle measurement bypass:
    `PlayheadSubtitleWidget` stops installing its subtitle-width
    `GeometryReader` while playback is active and keeps the last measured width.
  - current harness adds dense paired-SRT NLE playback proof fields, forced
    magnetic snap on/off env control, active-subtitle boundary crossing counts,
    and analyzer gates for dense paired subtitles, subtitle count, expected
    magnet state, and minimum boundary crossings.
  - `run_nle_validation_matrix.sh` now plans separate `nle_playback_snap_on`
    and `nle_playback_snap_off` legs.
  - direct connected-iPad dense NLE proof now passes both snap states:
    - `20260628T0222-dense-nle-snap-on`: dense paired SRT `48`, boundary
      crossings `70`, magnet `on`, frame drops `0`, display `120`, observer
      `30`, SwiftUI publish events `0`, CPU p95 `97.0`.
    - `20260628T0224-dense-nle-snap-off`: dense paired SRT `48`, boundary
      crossings `70`, magnet `off`, frame drops `0`, display `120`, observer
      `30`, SwiftUI publish events `0`, CPU p95 `98.4`.
  - connected iPad changed-feature proof `playhead-measurement-bypass-device`
    passed `basic_features`, `editor_workflow`, and `nle_playback`.
  - strict connected iPad NLE analyzer proof
    `playhead-measurement-bypass-strict-nle` passed with display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    SwiftUI publish events `0`, and render packet samples present.
  - keep this item live because dense-boundary snap on/off proof preserves
    cadence/frame-drop gates but still shows high CPU p95, so the remaining work
    is hot-path NLE optimization rather than snap-toggle diagnosis.
  - Jammini/Seryn 2026-06-28 follow-up: next smallest safe NLE patch candidates
    are (1) a precomputed snap-candidate cache before snap calculation enters the
    touch/playback hot path, (2) a throttled/coalesced playhead state publisher for
    scrubbing/playback UI updates, and (3) a touch-widget gesture deferring
    interceptor that avoids re-arbitrating intent on every move.
  - Current changed-feature slice batches playback-origin `selected_subtitle_change`
    input diagnostics instead of forcing per-boundary file flushes. Connected iPad
    dense NLE proof now passes snap on/off with `frame_drop_count=0`,
    `display_fps_max=120.0`, boundary crossings `70`, and
    `playback_batched_selected_subtitle_change_count=69` / `66`.
  - C90 adds the first `SubtitleBoundarySnapCandidateCache` slice. Boundary drag
    update/release now reuses one sorted/deduplicated snap-candidate cache per
    resolution, guards total-frame mismatches, and skips cache construction when
    magnetic snapping is off or paired-boundary drag is rejected.
  - C90 connected-iPad proof passes `basic_features` and dense NLE snap on/off:
    `20260628T-c90-snap-cache-basic`,
    `20260628T-c90-snap-cache-nle-snap-on`, and
    `20260628T-c90-snap-cache-nle-snap-off` with dense paired SRT `48`,
    boundary crossings `70`, display `120.0`, observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, SwiftUI publish events `0`, and `failures=[]`.
  - Keep this item live because CPU p95 remains high (`95.0` / `96.7`) even after
    C90. The next NLE implementation slice should target the remaining
    adjustment-frame recomputation or a publisher/coalescing owner rather than
    treating SnapCandidateCache as the full hitch fix.
  - C91 adds the boundary recomputation summary proof gate. Boundary drag and
    direct editor boundary recomputation now emit one
    `nle_boundary_recomputation_summary` per drag/session, and the NLE analyzer
    can require `--require-boundary-recomputation-summary-evidence` plus
    `--max-boundary-recomputation-ms`.
  - C91 connected-iPad editor workflow proof passed at
    `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/`
    with `nle_boundary_recomputation_summary_record_count=1`,
    `boundary_adjusted_rows_total=1`,
    `boundary_recomputation_max_ms=0.08570833597332239`, `display_fps_max=120.0`,
    `observer_fps_max=30.0`, `swiftui_publish_event_count=0`, and
    `failures=[]`.
  - Keep this item live after C91 because the summary/gate path is proved, but
    the dense-boundary playback CPU p95 and touch/publisher coalescing owners
    still need measured hot-path optimization.
  - Planck 2026-06-28 next-slice review: the next smallest NLE slice should be
    playback-boundary active-subtitle publisher/projection coalescing, not a new
    snap-toggle fix. Ground the patch in `ContentViewModel+Playback.swift`,
    `PlaybackSubtitleSync.swift`, `FrameClockSync.swift`, and the existing NLE
    analyzer gates. Required proof remains dense-boundary snap on/off with
    frame-drop, cache-rebuild, render-packet, SwiftUI publish, and 120Hz
    display/30fps observer-source decoupling evidence.
  - C97 closes the first playback projection reuse slice:
    `FrameClockSegmentProjection` and `PlaybackSubtitleSync.activeSubtitleProjection`
    keep active subtitle projection lookup centralized, while
    `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` reuses the cached
    projection inside the same segment when no selection override or drag session
    is active. The existing `swiftui_playback_publish_budget` record now carries
    compact `active_subtitle_projection_reuse_count` evidence without adding
    per-frame logs. Focused simulator tests cover same-segment reuse, gap/override
    bypass, subtitle mutation invalidation, and drag-session bypass.
    Connected-iPad dense NLE proof passed snap on/off:
    `c97-projection-reuse-snap-on` and `c97-projection-reuse-snap-off` with
    boundary crossings `70`, display `120.0`, observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, SwiftUI publish events `0`, and current-session
    projection reuse summaries `236` / `239`. CPU p95 remains high (`95.1` /
    `95.0`), so final CPU budget remains open.
  - C99 starts the next publisher/touch coalescing slice. Playback now routes
    live frame/time fan-out through `publishPlaybackPositionIfNeeded(_:)`, drops
    duplicate same-frame `playTimePublisher` sends, resets the signature on seek
    and play-state changes, and records `playback_position_publish_count` /
    `playback_position_publish_skip_count` inside the existing
    `swiftui_playback_publish_budget` event. The NLE analyzer now summarizes
    those counters plus `active_subtitle_projection_reuse_count` directly.
    Touch-widget global-canvas navigation also skips duplicate same-frame
    `viewportState.centerOnFrame(...)` writes before mutating viewport state while
    preserving final `finished` delivery. Local proof covers analyzer parsing and
    duplicate playback-position coalescing; connected-iPad dense snap on/off CPU
    proof did not close the CPU budget:
    `c99-cpu-publisher-snap-on` preserved dense paired SRT `48`, boundary
    crossings `70`, display `120.0`, observer/source `30.0`, frame drops `0`,
    playback cache rebuilds `0`, SwiftUI publish events `0`, projection reuse
    `239`, and playback position publish/skip `266` / `40`, but failed
    `--max-cpu-p95 94.9` with CPU p95 `96.4`.
    `c99-cpu-publisher-snap-off` preserved the same cadence/cache/publish gates
    with projection reuse `226` and playback position publish/skip `262` / `31`,
    but failed CPU p95 at `96.6`. Keep the CPU p95 budget open.
  - C99 touch/STT regression passed on connected iPad at
    `c99-stt-prewarm-touch-overlap`: beta and timeline analyzers had
    `failures=[]`, installed-Small prewarm cache hit was true, first preview p95
    was `7.870624991483055ms`, first mode-lock p95 was `5.199749997700565ms`,
    touch move-to-visual p95 was `7.610833330545574ms`, sample rate was
    `120.39061763620113Hz`, render rebuild and snap lookup totals were `0`,
    STT/touch overlap count was `2`, and overlap max was `32.0ms`.
  - C100 adds a DEBUG-only AV-only CPU probe gate,
    `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE=1`, inside the playback sync path. When
    enabled it samples playback performance and updates only the silent video
    state before returning, so the next dense-device experiment can distinguish
    AV/baseline CPU from active-subtitle, timeline, and frame/time publisher
    fan-out. The existing `swiftui_playback_publish_budget` record now exposes
    `debug_av_only_cpu_probe_tick_count`, and the analyzer summarizes it. This is
    instrumentation only; it has not closed the dense CPU p95 gate yet.
  - C101 closes that diagnostic split. `run_beta_device_test.sh` now forwards
    `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE=1` into the app launch environment, and
    `analyze_device_timeline_log.py --require-debug-av-only-cpu-probe` fails
    unless the current-session budget records prove probe ticks. Connected-iPad
    dense AV-only proof passed snap on/off:
    `c101-av-only-cpu-probe-snap-on` recorded dense paired SRT `48`, display
    `120.0`, observer/source `30.0`, frame drops `0`, playback samples `8`,
    probe ticks `476`, CPU p95 `5.3`, and `failures=[]`.
    `c101-av-only-cpu-probe-snap-off` recorded dense paired SRT `48`, display
    `120.0`, observer/source `30.0`, frame drops `0`, playback samples `8`,
    probe ticks `473`, CPU p95 `5.9`, and `failures=[]`. This rules out
    AV/baseline playback as the C99 CPU p95 root owner; keep the next patch on
    UI fan-out/active-subtitle/timeline publish. Do not require dense boundary
    crossings in this AV-only probe because the probe intentionally returns
    before active-subtitle sync.
  - C102 Jammini/Hangyeol handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_ui_fanout_20260628.md`
    confirms the next direction should stay on UI fan-out / active-subtitle /
    timeline publish. Its direct scroll offset / CALayer binding suggestion is
    not accepted as an immediate implementation because it may break playback-vs-
    drag interlock, visible subtitle text layout refresh, and frame/time widget
    sync. A follow-up Jammini/Seryn reality-check packet is active to narrow the
    smallest proof-first C102 slice and reject placeholder analyzer fields.
  - C102 follow-up handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_reality_check_20260628.md`
    confirms the CALayer/direct binding path is too risky for touch hit-testing.
    Treat visible-range subtitle lazy rendering as a later candidate that needs
    padding/edge-case proof. The first C102 implementation candidate is now
    timeline playback-tick consumer coalescing in `TimelineViewportCanvas.swift`
    and `SubtitleFrameTrackView.swift`: keep `playTimePublisher` source-frame
    truth and `display_fps=120`, but only consume timeline ticks that can change
    visible geometry. Add compact analyzer evidence such as
    `is_playback_tick_coalescing_active`,
    `timeline_playback_tick_skip_count`, and
    `timeline_playback_tick_dispatch_count`; preserve frame/time widget sync and
    leave `selectedSubtitleID` playback semantics unchanged.
  - C102 tick-coalescing handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_tick_coalescing_audit_20260628.md`
    is modified-adopted for subscriber owner points and snap on/off proof gates.
    Do not accept a fixed `50ms` threshold blindly; design the policy around
    same-pixel/same-visible-geometry buckets plus forced consume on seek, scrub,
    play-state, source FPS, total-frame, zoom, or discontinuity changes so audio
    lip-sync and frame/time widgets remain visibly current.
  - C102 implementation now coalesces playback anchor syncs that remain inside
    the same visible-geometry bucket and logs one compact
    `timeline_playback_tick_coalescing_budget` sample per second. The analyzer
    exposes and gates `timeline_playback_tick_skip_count`,
    `timeline_playback_tick_dispatch_count`, display tick split fields, and
    `timeline_playback_source_sync_skip_count` via
    `--require-timeline-playback-tick-coalescing`.
  - Connected-iPad dense proof:
    `c102-source-sync-coalescing-snap-on` passed cadence/cache/frame-drop gates
    with display `120.0`, observer/source `30.0`, frame drops `0`,
    source-sync skips `260`, total skip/dispatch `754` / `402`, but CPU p95
    remained high at `96.6`.
    `c102-source-sync-coalescing-snap-off` passed the same gates with
    source-sync skips `262`, total skip/dispatch `777` / `385`, and CPU p95
    `94.0`.
    Keep this item live: snap-off is under the previous `94.9` target, but
    snap-on still misses it, so the next owner is visible-range/render-node
    fan-out rather than AV baseline or raw touch input.
  - C103 Jammini/Seryn handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_c103_visible_range_render_node_audit_20260628.md`
    is modified-adopted for the next owner direction. Do not carry forward its
    fixed `5~10` rendered-node expectation or placeholder test wording as a
    requirement. The next implementation slice should use the actual
    `SubtitleFrameTrackView` render block owner, `layout.visibleFrameRange` or
    `visibleTimeRange`, at least one viewport-width off-screen padding buffer,
    and compact diagnostics such as
    `is_c103_visible_range_filtering_active` and
    `visible_subtitle_render_node_count` before claiming CPU improvement.
  - C100 also extracts the trackpad duplicate-frame viewport write decision into
    `TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(...)`
    and adds focused coverage for nil, duplicate-unfinished, duplicate-finished,
    and different-frame cases.
  - C100 connected-iPad STT/touch regression passed at
    `c100-vad-stt2-touch-overlap`: `xcui_status=0`, `beta_analysis_status=0`,
    `stt_touch_analysis_status=0`, beta and timeline `failures=[]`, Start
    progress `0.08`, live snapshot elapsed `0.5169933333381778s`,
    `whisper_progressive_one_line_violation_count_max=0`, first preview p95
    `6.819916670792736ms`, mode-lock p95 `4.424291677423753ms`,
    touch move-to-visual p95 `8.281166665256023ms`, sample rate
    `120.34462591586691Hz`, STT/touch overlap count `2`, and overlap max `31.0ms`.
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
  - `ios/Taption/UX/Common/PlayheadVisualState.swift`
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
- Current implementation status:
  - `analyze_device_timeline_log.py` now summarizes existing
    `input_touch_trackpad_latency` records from `automation-input.jsonl` without
    adding noisy per-move app logs.
  - Optional analyzer gates are available:
    `--require-touch-latency-evidence`,
    `--require-touch-drag-summary-evidence`,
    `--max-touch-first-preview-p95-ms`, and
    `--max-touch-mode-lock-p95-ms`.
  - Current analyzer evidence covers `touch_down_elapsed_ms` by `latency_kind`,
    derived first-preview p50/p95/max, gesture intent lock p50/p95/max, and
    trackpad coalesced/predicted touch count summaries.
  - copied proof logs can contain stale touch-latency records from older
    sessions; analyzer summary now reports stale/session-mismatch exclusion
    counts so missing current-session touch proof is explicit.
  - copied proof logs can also contain stale or mismatched drag summaries; the
    drag-summary gate now fails unless a current-session
    `input_touch_trackpad_drag_summary` record is present.
  - `testTrackpadDragKeepsMovedFrameAfterRelease` now requires current-run
    first mode-lock and first-preview trackpad latency diagnostics after a real
    drag; simulator focused proof passes, while connected-iPad UI automation
    initialization timed out before runner startup.
  - Still missing for final Procreate-class proof: true per-move
    `touch_move_to_visual_ms`, sample-rate Hz, model commit count, snap lookup
    time, and render rebuild count per drag.
  - Jammini/Seryn 2026-06-28 false-confidence note: current STT/device proof is
    useful but does not prove the final installed Small prewarm/cache-hit path or
    multi-runtime STT2/VAD edit-protection timing. Keep touch/NLE proof minimal
    and focused on `touch_move_to_visual_ms`, `model_commit_count_per_drag`,
    `snap_candidate_lookup_ms`, and `render_packet_rebuild_count` before claiming
    Procreate-class responsiveness.
  - Euler 2026-06-28 follow-up: next smallest safe touch slice is one compact
    per-drag `input_touch_trackpad_drag_summary` record, not per-move logging,
    with touch move-to-visual latency, sample rate, coalesced/predicted totals,
    model commit count, snap lookup time, render rebuild count, and SwiftUI
    publish count.
  - C93 closes the first same-ID timeline-navigation publish-pressure slice:
    `ContentViewModel+Playback.swift` `syncTimelineNavigationSelection(...)`
    now computes the focused timeline row first and returns without reassigning
    `selectedSubtitleID` when the focused ID is unchanged. The guard deliberately
    stays open while selected-subtitle loop playback is active, preserving the
    existing `selectedSubtitleID.didSet` loop-range refresh side effect. Focused
    tests prove same-ID navigation emits no extra `$selectedSubtitleID` publish,
    crossing into another segment emits once, and loop-active same-ID navigation
    still refreshes `selectedSubtitleLoopTimeRange`. This is a publish-pressure
    reduction only, not a full Procreate-class touch fix or connected-iPad
    runtime performance proof. Jammini's extra `timelineDragSession == nil` and
    history-hash guard suggestions remain review inputs only, not accepted
    design.
  - C94 closes the compact touch-drag summary detail gate slice. The touch surface
    now records `gesture_intent_lock_ms` into the existing single
    `input_touch_trackpad_drag_summary` record, alongside the already compact
    `touch_move_to_visual_ms`, sample rate, sample/move counts,
    coalesced/predicted totals, model commit count, snap lookup fields, render
    rebuild count, and SwiftUI publish count. The analyzer adds opt-in
    `--require-touch-drag-summary-detail-fields` /
    `--require-compact-touch-drag-summary-fields`, preserving old-log
    compatibility while allowing focused proof to fail if the compact fields
    disappear. Focused simulator UITest + analyzer passed with `failures=[]`,
    `touch_drag_summary_detail_field_counts` containing all required fields,
    `gesture_intent_lock_p95_ms=4.701`, `touch_down_to_first_preview_p95_ms=5.663`,
    and `touch_move_to_visual_p95_ms=2.744`. This remains diagnostics/proof
    infrastructure, not final connected-iPad Procreate-class responsiveness proof.
  - Jammini/Seryn 2026-06-28 touch/STT conflict audit was received at
    `docs/agent_communication/sentinel/handoffs/review_taption_touch_stt_drag_conflict_next_20260628.md`.
    Treat its `--require-drag-summary-proof` / `--assert-no-per-move-logs`
    wording as placeholder only; the current repo analyzer owner is
    `--require-touch-drag-summary-evidence` plus the existing touch p95 gates.
  - Next STT/touch conflict slice should prove whether progressive ASR subtitle
    snapshot application is safely deferred, merged, or rejected while
    `timelineDragSession != nil`, without adding per-move logs.
  - C10 STT drag guard covers the progressive Whisper snapshot path.
  - C11 closes the older full-replacement STT path:
    `applySpeechAutoCaptionSegments(_:sourceLabel:)` now defers the latest
    replacement during `timelineDragSession != nil`. Drag finish protects the
    just-committed user edit before applying pending replacement rows; drag
    cancel applies the latest pending replacement. Source of truth:
    `docs/speech_stt/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`.
    Do not reuse Jammini handoff placeholder analyzer flags or queue names
    verbatim.
  - C92 closes the first touch drag-summary proof slice. UI-test diagnostics now
    persist under repo-local `ios/Reports/Automation/UITests/...` even when
    `TAPTION_UI_TEST_LOG_ROOT` is not forwarded into the XCUITest runner. Forced
    playhead-movement lock now promotes to playhead drag on touch begin instead
    of waiting for the first move event.
  - C92 focused simulator proof:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testTrackpadDragKeepsMovedFrameAfterRelease/A2A883FE-FF0B-4705-BE88-380DAD22DA99/`.
    `analyze_device_timeline_log.py --require-touch-latency-evidence --require-touch-drag-summary-evidence --max-touch-first-preview-p95-ms 8.3 --max-touch-mode-lock-p95-ms 8.3`
    passed with `failures=[]`, `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=6.678458419628441`,
    `input_touch_trackpad_first_mode_lock_p95_ms=5.728375050239265`, and
    `touch_move_to_visual_p95_ms=3.8291249657049775`.
  - C98 closes the same-launch STT/prewarm plus real `trackpad.timeline` drag
    overlap proof-runner gap for physical iPad. It uses existing
    `input_touch_trackpad_drag_summary` fields and
    `--require-stt-prewarm-touch-overlap`; no per-move log stream was added.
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
- Current Korean iPad warm-start proof shows progressive updates and one-line
  rows. Recognition after model prepare now publishes the first visible row in
  about `0.350s`, while cold WhisperKit prepare remains measured separately as
  an open UX/prewarm lifecycle risk.
- Start Recognition now logs `whisper_menu_model_recognition_prepare_completed`
  with `recognition_prepare_source` and `recognition_prepare_cache_hit`, so the
  next fully installed Small proof can distinguish popup prewarm reuse from a
  direct prepare.
- `analyze_beta_device_test.py` now has an installed-model prewarm gate covering
  prewarm reuse, immediate Recognition progress, and lightweight MainActor
  heartbeat responsiveness during prewarm.
- Current connected-iPad `stt_menu_actions` proof:
  `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  passes `assertion_failure_count=0`, proves Medium force-delete aliases with
  `extra_remaining_file_count=0`, and proves Start Recognition immediately logs
  `progress_fraction=0.12`, `progress_visible=true`, bottom-menu
  `progress.stt_recognition` visibility after a render turn,
  `tap_to_progress_elapsed_sec=0.0280945`, Core ML accelerated compute policy
  fields, and `whisper_parallel_worker_count=4`.
- English connected-iPad proof is blocked until an accepted Taption-owned English
  STT fixture is added; dependency audio and Taption Encoder codec samples are
  not accepted release proof fixtures.
- All STT/Auto Caption tests that begin from a loaded video+subtitle pair must
  tap subtitle editor `[x]`, assert a blank subtitle state while the video stays
  loaded, and only then start fresh generation.
- Current connected-iPad installed-Small proof:
  `ios/Reports/BetaDeviceTest/stt-prewarm-heartbeat-current-20260628T1609Z/`
  passes `assertion_failure_count=0`, resolves the app-recorded installed model
  URL before prewarm, proves `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`,
  `recognition_prepare_wait_elapsed_sec=0.0000012083`, proves immediate
  Recognition progress visibility with `progress_fraction=0.08`, and passes
  MainActor heartbeat gates with `p95=17.308ms`, `max=17.352ms`.
- Remaining STT quality work is no longer the installed-Small prewarm handoff
  itself. The next proof gate now has
  `ios/Scripts/analyze_whisper_progressive_proof.py`, which fails the
  progressive JSONL unless simulated user edit, active recognition stream, later
  protected snapshots, final protected row, visible progress, one-line rows, and
  progressive updates are present. Connected-iPad run
  `ios/Reports/WhisperProgressiveProof/stt-progressive-edit-hash-gate-20260628/`
  also requires `--require-edited-text-hash-match` and passes with
  `failures=[]`, `later_edited_text_hash_match_count=3`,
  `final_snapshot_edited_text_hash_matched=true`, and
  `completed_edited_text_hash_matched=true`. Continue with broader quality clips,
  long-clip responsiveness, accepted English fixture proof, cold/prewarm
  lifecycle wording, and connected-iPad XCUI prewarm-plus-current-drag overlap
  proof. The overlap analyzer gate is implemented and unit-tested, and the
  simulator same-launch `TaptionUITests` path passes after launching the
  `stt_installed_small_prewarm` beta plan and performing a real
  `trackpad.timeline` `press(forDuration:thenDragTo:)` before collecting paired
  latest/input logs.
- Required evidence:
  - real iPad/iPhone logs, not simulator performance
  - subtitle count and duration distribution
  - first stable draft latency and total elapsed time
  - first visible draft latency and progressive snapshot count
  - memory, battery, thermal, cancellation latency
  - playback/scrubbing/edit responsiveness while Recognition runs
  - user-edited draft overwrite protection with exact `sha256_utf8` hash match
    proof and no raw edited text in logs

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
