# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.19) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은
  [history_ledgers_20260628/complete_action_item_complete.md](../archive_legacy/history_ledgers_20260628/complete_action_item_complete.md)로
  이관하여 보존한다.

## 이관 메모
- 2026-06-27 기준으로 `01.00.18 (74)` 이전 완료 항목들을
  `docs/archive_legacy/history_ledgers_20260628/complete_action_item_complete.md`로
  분리 이관했다.

## 2026-06-27

- `bottom STT menu / Whisper action proof`
  - 완료: 하단 오른쪽 메인 메뉴의 `자막` 다음 위치에 STT 메뉴 유지,
    당시 Korean/English STT 메뉴 표시, 모델 3종 선택, 다운로드 진행 상태,
    다운로드 취소, 삭제, start/stop, 생성 자막 형광 파랑 스타일 proof를
    연결된 iPad에서 검증했다. 현재 user-facing 메뉴명은 `자동자막` /
    `Auto Caption`으로 정리되어 있다.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`

## 2026-06-28

- `C103 visible-range render-node filtering and NLE analyzer gates`
  - 완료: subtitle timeline render path가 `layout.visibleFrameRange(totalFrames:)`
    기준 one-viewport padding window를 사용하도록 전환했고, active/selected/editing
    등 pinned subtitle block은 C103 visible window 밖이어도 보존했다.
  - 완료: compact diagnostics와 analyzer gate를 추가했다:
    `is_c103_visible_range_filtering_active`,
    `visible_subtitle_render_node_count`,
    `subtitle_render_node_skipped_count`,
    `frame_time_widget_sync_sample_count`.
  - 완료: playhead time/frame widget runtime placement sample과 analyzer failure
    fields를 추가해 out-of-bounds, unexpected right-side, overlap 상태를
    connected-iPad proof에서 잡을 수 있게 했다.
  - commit: `5333020c Implement C103 NLE visible range diagnostics`
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c103-changed-feature-20260628T2234Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-on-20260628T2238Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-off-20260628T2240Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      `swiftui_publish_event_count=0`, `failures=[]`.
    - C103 evidence: all four required C103 fields recorded `17` times and
      filtering state was `active`.
    - widget proof: snap-on placement samples `138`, snap-off placement samples
      `147`, with out-of-bounds/unexpected-right/overlap counts all `0`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. CPU p95 실측, frame-drop/cache rebuild
    count, visual snapshot, and widget error-count proof를 completion ledger에
    명시해야 한다는 QA 지적을 반영했다.
  - residual risk: C103 proof kept CPU p95 near `97.0` and
    `subtitle_render_node_skipped_count=0` in the 48-subtitle dense proof, so the
    next live NLE owner remains retained render packets, off-main text
    measurement, overlay layer ownership, or diagnostics I/O.

- `C104 retained render packet diagnostics and proof gate`
  - 완료: render packet samples now include retained render-window state,
    retained-window cache hit/miss, render frame-window lower/upper/span, stable
    static-render signature ID, and render packet stability key.
  - 완료: `analyze_device_timeline_log.py` now supports
    `--require-c104-retained-render-packet-evidence` / `--require-c104-evidence`
    and summarizes retained-window hit/miss counts, unique stable signatures,
    render-window span, and playback stability-key changes.
  - 완료: changed-feature validation maps C104 owner files to `basic_features`
    and `nle_playback`, while analyzer/script changes map to validation infra so
    C104 proof does not fail as `unmapped_files`.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/c104-changed-feature-20260628T2303Z/`
    with `basic_features` and `nle_playback` passed.
  - 핵심 fields from `nle-device-timeline-analysis.txt`:
    `render_packet_sample_count=16`, C104 required fields recorded `16` times,
    `c104_retained_render_window_cache_hit_count=15`,
    `c104_retained_render_window_cache_miss_count=0`,
    `c104_playback_stability_key_change_count=0`,
    `c104_render_packet_stability_key_unique_count=2`,
    `playback_cache_rebuild_event_count=0`, `frame_drop_count=0`,
    `cpu_p95_percent=95.6`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. Static signature rect-X canonicalization은
    potential optimization으로 보류했다. 현재 `SubtitleSegmentTrackCanvasLayer`
    Equatable이 drawing rect와 직접 연결되어 있어 X 좌표를 바로 제외하면 segment
    position이 freeze될 UI 위험이 있으므로, C104 device proof 결과에 따라
    다음 owner를 C105/C106/C107로 넘긴다.

- `C105 static text reuse diagnostics and paid-first bundle audit`
  - 완료: timeline subtitle text body를 equatable static wrapper로 감싸 playback
    tick churn과 static text reuse path를 분리하고, render packet sample에 C105
    text measurement evidence fields를 추가했다.
  - 완료: analyzer/runner가 `--require-c105-text-layout-measurement-evidence`
    gate를 사용하도록 확장했고, changed-feature routing에
    `SegmentTimelineBlockView.swift`와 `Info.plist` owner mapping을 추가했다.
  - 완료: paid-upfront/no-ads public runtime audit 결과 production AdMob app/ad-unit
    IDs와 SKAdNetwork metadata를 public bundle surface에서 제거했다. Google
    Mobile Ads SDK가 아직 링크된 상태라 bootstrap crash 방지를 위해 sample
    `GADApplicationIdentifier`는 남겼다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105-changed-feature-20260628T2326Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-on-20260628T2328Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-off-20260628T2330Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105 required fields recorded `17` times, failures `[]`.
    - CPU p95: snap-on `96.3`, snap-off `94.9`.
    - C105 text measurement counts were `0` in dense playback because the current
      viewport collapsed timeline text; this rules out visible text measurement
      as the current dense CPU owner.
  - Jammini / subagent handoff 판정: 수정채택. Runtime paid-first direction and
    missing text-measurement proof concerns were useful, but speculative
    main-thread stall fields were rejected until Swift emits such timing evidence.
  - residual risk: GoogleMobileAds/UMP remain linked in the release target, and
    dormant premium/ad code remains hidden by policy gates. Final App Review
    privacy closeout should either remove the linked SDK path or keep proving it
    never starts in public runtime.

- `C106 overlay layer ownership diagnostics`
  - 완료: subtitle frame track의 dynamic fill overlays와 subtitle playhead tail
    primitives를 `SubtitleFrameTrackDynamicOverlayLayer` owner로 묶고, static
    subtitle canvas는 기존 `SubtitleSegmentTrackCanvasLayer(...).equatable()` 경로에
    유지했다.
  - 완료: render packet sample에 C106 overlay ownership fields를 추가하고,
    analyzer/runner가 `--require-c106-overlay-ownership-evidence` gate를 snap-on /
    snap-off NLE proof에 포함하도록 확장했다.
  - connected-iPad proof:
    - changed-feature snap-on:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z/`
      with `basic_features` and `nle_playback` passed.
    - strict snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105/C106 required fields recorded `17` times, failures `[]`.
    - C106: `c106_overlay_ownership_record_count=17`,
      `c106_dynamic_overlay_count_max=6.0`,
      `c106_playback_overlay_packet_stability_key_change_count=0`.
    - CPU p95: snap-on `97.2`, snap-off `100.1`.
  - Jammini / subagent handoff 판정: 수정채택. QA packet의 false-confidence
    warning은 채택했지만, actual body reevaluation count를 새로 주장하지 않고
    static packet / dynamic overlay owner separation evidence로 범위를 좁혔다.
  - residual risk: C106 proves overlay ownership evidence and analyzer gates, but
    the dense playback CPU owner remains unresolved. Next owner is C107 diagnostics
    I/O rate measurement before any logging throttle or batching experiment.

- `C107 diagnostics I/O budget measurement gate`
  - 완료: `analyze_device_timeline_log.py` now summarizes current-session
    diagnostics I/O evidence: latest file bytes, session record count, session
    duration, records/sec, top event counts/rates, and hot-event counts/rates.
  - 완료: analyzer gates now fail when C107 evidence is missing or when optional
    records/sec, latest-file-bytes, or hot-event-rate thresholds are exceeded.
    C107 session scoping is strict: post-launch unscoped or mismatched session
    records are reported and fail the C107 gate.
  - 완료: changed-feature and NLE validation matrix runners now require
    `--require-c107-diagnostics-io-budget-evidence` for dense `nle_playback`
    proof.
  - proof:
    - focused Python tests:
      `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
      passed `75` tests.
    - `git diff --check` passed.
    - C106 snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-c107.txt`.
    - C106 snap-off reanalysis:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis-c107.txt`.
  - 핵심 fields:
    - snap-on: failures `[]`, `c107_records_per_second=13.810`,
      `c107_latest_file_bytes=18997589`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.750/sec`, `playhead_time_widget_placement_sample` rate
      `6.442/sec`, `playback_active_subtitle_synced` rate `3.133/sec`,
      CPU p95 `97.2`.
    - snap-off: failures `[]`, `c107_records_per_second=13.508`,
      `c107_latest_file_bytes=19198658`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.746/sec`, `playhead_time_widget_placement_sample` rate
      `6.184/sec`, `playback_active_subtitle_synced` rate `3.114/sec`,
      CPU p95 `100.1`.
  - subagent 판정: Agent 1/Bohr 수정채택. Strict C107 session scoping and
    threshold-missing-evidence failures were added. Agent 2/Descartes 채택:
    C107 runner scope is NLE-only, with negative tests for non-NLE commands.
    Agent 3/Faraday 채택: analyzer-only C107 does not trigger STT/full
    validation, App Store pricing, or generic iOS build.
  - Jammini handoff 판정: 수정채택. `render_packet_sample` is already low-rate
    proof and should not be the first throttling target; the next optimization
    owner is high-frequency playhead widget placement and active-subtitle sync
    publish coalescing.
  - residual risk: This checkpoint measures and gates diagnostics I/O evidence
    but does not reduce CPU by itself. A fresh connected-iPad run is required
    after C107b publish coalescing changes.

- `C107b playback publish coalescing`
  - 완료: clean playback time/frame widget placement diagnostics are coalesced
    while anomaly, layout-change, paused, scrub/edit, and failure samples remain
    immediate.
  - 완료: automatic playback selected-subtitle publishes are deferred during
    ordinary playback. The visible playback highlight follows the active
    subtitle, deferred selection flushes once on playback stop, and silent gap
    projections no longer become pending playback selections.
  - 완료: analyzer/runner gates now require C107b evidence and fail if playhead
    widget placement or active-subtitle sync rates exceed the configured budget.
    Changed-feature routing now maps
    `EditorCanvasView+TimelineContextFactory.swift` to `basic_features` and
    `nle_playback` so this playback-visible owner cannot bypass device proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.922`,
      `c107b_playhead_widget_placement_rate_per_second=0.487`,
      `c107b_playhead_widget_diagnostic_coalesced_count=190`,
      `c107b_active_subtitle_sync_rate_per_second=3.142`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `91.3`.
    - snap-off: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.870`,
      `c107b_playhead_widget_placement_rate_per_second=0.442`,
      `c107b_playhead_widget_diagnostic_coalesced_count=177`,
      `c107b_active_subtitle_sync_rate_per_second=3.139`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `90.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_00-55-11-+0900.xcresult` passed `7` focused
    C107b/version tests on connected iPad.
  - Jammini handoff 판정: 수정채택. The 120 Hz visual cadence warning was
    adopted by coalescing diagnostic/selection streams only, not the display
    tick path. The requested screenshot/log proof is recorded above.
  - residual risk: CPU p95 improved from the C106/C107 saturated range but
    remains around `90-91`. Do not guess the next reducer; use boundary
    transaction proof or a wider text-visible C105b fixture before changing
    another hot path.

- `C108 boundary transaction proof gate`
  - 완료: playback active-subtitle boundary crossings now log C108 transaction
    identity, frame/delta context, previous/next segment context, and transition
    kind. SwiftUI playback publish budget samples also include `current_frame`.
  - 완료: analyzer/runner gates now require boundary-adjacent evidence and can
    fail a no-video-drop run when C108 identity, active sync, render packet,
    playhead widget, CPU, tick budget, publish budget, or frame-drop counter
    proof is missing/under-covered. Boundary and playback-sync owner paths now
    route to `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.643`,
      boundary-near tick-skip max `38`, boundary-near playback position publish
      max `49`, CPU p95 `94.7`.
    - snap-off: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.629`,
      boundary-near tick-skip max `41`, boundary-near playback position publish
      max `49`, CPU p95 `94.5`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_01-28-25-+0900.xcresult` passed `3` focused
    C108/version tests on connected iPad.
  - subagent 판정: Hubble 수정채택 for runtime event/field ownership, Dirac
    수정채택 for analyzer/test gate design, Euler 채택 for validation scope.
    Jammini bootstrap succeeded, but C108 delegate/probe physical handoff was
    not received before closeout, so no Jammini C108 packet was adopted.
  - residual risk: C108 is proof/instrumentation, not a CPU fix. CPU p95 remains
    about `94-95`; the next reducer should target boundary-near playback
    position publishes and tick-skip bursts while preserving C108 identity proof
    and `display_fps=120`.

- `C109 boundary reducer`
  - 완료: ordinary playback live-position anchors are coalesced to a model-update
    cadence while the 120 Hz display-link render path remains untouched.
    Boundary live-position publishes are coalesced into the same tick's full
    boundary videoState transaction, and timeline drag/scrub/loop paths bypass
    the reducer.
  - 완료: analyzer/runner gates now require C109 playback-position coalescing
    evidence and fail when boundary-near playback position publish or tick-skip
    bursts exceed the configured budget.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=33`,
      `c109_playback_position_publish_coalesced_count=241`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `89.0`.
    - snap-off: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=32`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `92.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-08-54-+0900.xcresult` was run with five focused
    C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Hubble 수정채택 for Swift reducer direction, Dirac
    수정채택 for analyzer gate, Euler 채택 for validation checklist. Jammini
    handoff `review_taption_c109_boundary_reducer_20260629.md` is 수정채택:
    the reducer preserves `display_fps=120`, keeps C108 identity, and now
    bypasses timeline drag/scrub/loop paths.
  - residual risk: CPU p95 improved but remains around `89-92`. The next owner
    is C110 localized boundary visual transaction: reduce whole-surface
    videoState invalidation around active subtitle changes while preserving C108
    identity, C109 coalescing, and 120 Hz display cadence.

- `C110 localized boundary visual transaction`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    require a whole-surface `videoState` publish. The model keeps C109
    playback-position coalescing, then sends a localized previous/next subtitle
    visual transaction for playback highlight and video subtitle overlay updates.
  - 완료: scrub preview, timeline drag, and selected-subtitle loop playback stay
    on the existing immediate publish path so editing precision and loop
    behavior bypass the reducer.
  - 완료: analyzer/runner gates now require C110 localized boundary visual
    transaction evidence, previous/next cell identity, affected cell counts, and
    whole-surface videoState invalidation counts.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=30`,
      `c109_playback_position_publish_coalesced_count=248`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `91.0`.
    - snap-off: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=27`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `85.7`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-32-48-+0900.xcresult` was run with five focused
    C110/C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Chandrasekhar 수정채택 for Swift localized
    transaction implementation, Parfit 채택 for fail-closed analyzer gate,
    Lovelace 수정채택 for commercial-NLE invariant review. Jammini handoff
    `review_taption_c110_localized_visual_transaction_20260629.md` is
    수정채택: C110 proof must preserve `display_fps=120`, C108/C109 evidence,
    two-cell localization, and snap-on/off iPad proof.
  - residual risk: C110 proves whole-surface `videoState` invalidation is not
    the remaining boundary owner, but snap-on CPU p95 is still `91.0`. The next
    owner is C111 snap-on CPU root-cause isolation across localized overlay body
    fan-out, visible density, snap diagnostics, and tick-budget pressure.

- `C111 playback overlay publish reducer`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    publish `playbackVisualActiveSubtitleID` through the root editor model.
    The active subtitle ID is kept on the localized visual transaction bus, and
    subtitle, playhead, and video overlay subscribers were moved into narrower
    wrapper views.
  - 완료: analyzer/runner gates now require C111 root publish suppression
    evidence, localized playback bus counts, snap state, boundary-near snap tick
    budget, and snap-on/off proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=21`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.00429166539106518`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `81.8`.
    - snap-off: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=22`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.006416667019948363`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `79.1`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized overlay wrapper views,
    Agent 2 수정채택 for analyzer/runner gates plus C111 Swift fields, Agent 3
    채택 for read-only commercial-NLE invariant audit. Jammini handoff
    `20260629-c111-qa-skepticism.md` is 수정채택: snap-on/off device proof and
    false-confidence checks were required before closeout.
  - residual risk: CPU p95 improved into the high `70-80` range but boundary
    tick-skip max is still `37`. The next owner is C112 remaining boundary
    tick-skip / CPU owner selection across overlay body fan-out, visible density,
    and diagnostics still correlated with boundary crossings.

- `C112 boundary tick-skip owner selection`
  - 완료: localized active-subtitle boundary payload now reuses the current
    `FrameClockSegmentProjection` segment instead of resolving the subtitle again
    on the playback boundary path.
  - 완료: `TimelinePlaybackRenderClockPublishPolicy` exposes C112 scheduler
    evidence that distinguishes expected pixel-threshold display tick coalescing
    from unexpected boundary pressure.
  - 완료: analyzer and device runners require C112 scheduler evidence, owner
    selection ratio, overlay fanout, and tick-skip burst gates for dense
    `nle_playback`; analyzer session windows now stop at
    `beta_device_test_completed` to avoid post-proof log contamination.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `80.6`.
    - snap-off: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `78.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized projection reuse,
    Agent 2 수정채택 for analyzer/runner gates after replacing fake public
    fields with Swift-emitted scheduler evidence, Agent 3 채택 for read-only NLE
    invariant audit. Jammini handoff
    `review_taption_c112_boundary_tick_skip_20260629.md` is 수정채택: proof had
    to reject false confidence and preserve snap-on/off separation.
  - residual risk: C112 proves remaining boundary tick-skip is expected
    pixel-threshold coalescing and overlay fanout max is `1`; the next owner is
    C113 visible-density / static primitive pressure around visible density max
    `96`, not display cadence reduction.

- `C113 visible-density primitive-pressure owner selection`
  - 완료: timeline render packets now expose compact C113 primitive-pressure
    fields for visible density, static render canvas count, interactive segment
    view count, chrome overlay count, localized playback primitive count,
    dynamic overlay count, retained geometry state, pressure score, violation
    count, and owner candidate.
  - 완료: analyzer and changed-feature/NLE matrix runners now fail closed when
    C113 evidence is missing from dense `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 16, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `77.3`.
    - snap-off: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 15, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `80.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for Swift packet diagnostics, Agent 2
    채택 for analyzer/runner gates, Agent 3 수정채택 for owner-candidate
    precedence and ruler/static proof risks. Jammini handoff
    `review_taption_c113_visible_density_20260629.md` is 수정채택: static
    primitive pressure proof is accepted, while ruler/grid duration proof remains
    a follow-up if C114 does not reduce CPU enough.
  - residual risk: C113 proves retained geometry and dynamic overlay fanout are
    not the next primary owner; dense subtitle track primitives remain the next
    reducer target.

- `C114 dense subtitle track primitive reducer`
  - 완료: dense playback에서 subtitle body/chrome per-block primitives를
    interaction-critical segment로 제한하는 reducer를 추가했다. Active,
    selected, editing, overlap, boundary-adjusted, long-press, selection/drag,
    merge-preview 상태는 reducer 밖으로 빠지지 않게 보존한다.
  - 완료: render packet에 C114 active state, visible count, baseline/reduced
    static primitive count, skipped interactive/chrome primitive count, pressure
    reduction, reduced static pressure score, owner candidate, violation count를
    기록한다.
  - 완료: analyzer와 changed-feature/NLE runner가 C114 evidence를 fail-closed로
    요구하고, 120Hz display에서 source-FPS visual publish로 의도적으로 발생한
    tick-skip은 C112 expected-skip proof가 있을 때만 threshold failure에서
    제외한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
    - snap-off: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 수정채택 for Swift reducer and C114 packet
    fields, Agent 2 수정채택 for analyzer/runner gates, Agent 3 수정채택 for
    owner-candidate skepticism and paid-first audit boundaries. Jammini handoffs
    `review_taption_c114_primitive_reducer_20260629.md` and
    `review_taption_c114_render_path_20260629.md` are 수정채택: full chrome for
    interaction-critical states and false-confidence proof gaps were reflected,
    while wider ruler/grid static proof remains follow-up only if fresh C114
    proof reopens CPU.
  - residual risk: C114 reduced static primitive pressure from C113 max `288` to
    `98` and CPU p95 to `48.5`. Further CPU work must start from fresh proof
    instead of guessing the next owner.

- `C105b text-visible playback probe and C114 input-hit-test preservation`
  - 완료: Debug/Beta device runner에 `TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE` fixture를
    추가하고, dedicated `run_nle_text_visible_playback_probe.sh`로 C105 text
    measurement count가 실제로 nonzero인 playback proof를 만들었다.
  - 완료: dense C114 reducer가 시각적으로 줄인 subtitle body도 tap/select/edit
    hit-test만은 유지하도록 cheap transparent recognizer layer를 추가했다.
  - 완료: analyzer가 C105 text measurement min gates와 C114 input hit-test
    preservation fields를 fail-closed로 검증한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`
      passed.
  - 핵심 fields:
    - C114 hit-test preservation: `app_version=01.00.28`, `app_build=84`,
      failures `[]`, display/source/observer `120/30/30`, frame drops `0`,
      playback cache rebuilds `0`, render packet samples `16`, CPU p95 `55.2`,
      hit-test-only primitive max `95`, input hit-test primitive max `96`,
      preservation violation sum `0`.
    - C105b text-visible: `app_version=01.00.28`, `app_build=84`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, render packet
      samples `17`, static text block max `48`, line max `48`, character max
      `1911`, CPU p95 `99.2`, playback cache rebuild events `2`, cache rebuild
      events `8`.
  - local proof:
    `git diff --check`, focused script unittests, `Scripts/validate_version.sh`,
    focused simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Agent 1 채택 for no fresh owner from standard C114
    proof, Agent 2 채택 for text-visible fixture trigger, Agent 3 수정채택 for
    hit-test preservation risk. Jammini handoff
    `review_taption_c114_render_path_20260629.md` is 수정채택: full chrome for
    interaction-critical states was already covered, and the body tap loss risk
    was closed with hit-test-only proof.
  - residual risk: text-visible playback is intentionally heavier than the
    collapsed dense viewport. Its nonzero C105 counts and cache rebuild events
    make C105b visible text measurement/cache behavior the next evidence-backed
    NLE owner.

- `C115 visible-text display-line cache and high-zoom retained prewarm`
  - 완료: visible static subtitle timeline text의 display-line 계산을 retained
    cache로 분리하고, render packet에 compact C115 evidence
    `is_c115_text_measurement_cache_active`,
    `c115_text_measurement_cache_hit_count`,
    `c115_text_measurement_cache_miss_count`를 추가했다.
  - 완료: high-zoom text-visible playback에서 재생 시작 직후 static surface가
    normal window에서 retained playback window로 바뀌며 생기던 playback rebuild
    1건을 막기 위해 retained playback window prewarm 정책을 추가했다.
  - 완료: changed-feature runner가 `TimelineSubtitleSegmentVisuals.swift`를
    playback/NLE owner로 라우팅하도록 보강했다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c115-visible-text-cache-prewarm-pass-20260629T011957Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c115-text-visible-prewarm-snap-on-pass-20260629T012112Z/`
      passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c115-dense-nle-snap-off-pass-20260629T012226Z/`
      passed.
  - 핵심 fields:
    - text-visible snap-on: `app_version=01.00.29`, `app_build=85`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, visible subtitle render node max
      `96`, C115 playback cache hit max `48`, miss max `0`, CPU p95 `98.1`.
    - dense snap-off: `app_version=01.00.29`, `app_build=85`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, C114 input-hit preservation
      violation sum `0`, CPU p95 `54.7`.
    - playhead/widget guard fields remained clean: handle-line desync max
      `0.0`, grip-line desync max `0.0`, handle rail violations `0`, idle grip
      detach `0`, time/subtitle widget min-width violations `0/0`.
  - local proof:
    `git diff --check`, script unittests, `Scripts/validate_version.sh`, focused
    simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Peirce 채택 for Swift cache/prewarm review, Halley
    채택 for analyzer/runner gates, Planck 수정채택 for retained/raster static
    text layer as the next commercial-grade CPU owner. Jammini C115 physical
    handoff는 수신되지 않아 보류.
  - residual risk: C115 closes visible-text cache evidence and playback rebuild
    churn, but text-visible CPU p95 remains `98.1`; the next CPU reducer should
    be retained/raster static subtitle text layer work, not another guessed
    diagnostics or AV path change.

- `STT medium force-delete and immediate progress visibility`
  - 완료: unavailable/half-installed `medium_multilingual` model cleanup이
    force-delete path를 타도록 하고, Auto Caption Start tap 직후 popup을 닫은 뒤
    bottom-menu `progress.stt_recognition` progress bar가 render turn 안에 보이도록
    연결했다.
  - commit: `d59beb02 Fix STT medium deletion and progress visibility`
  - proof:
    `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  - 핵심 fields: `progress_fraction=0.12`, `progress_visible=true`,
    `tap_to_progress_elapsed_sec=0.0280945`, Core ML accelerated compute policy,
    `whisper_parallel_worker_count=4`.

- `Action queue consolidation and paid-first direction reset`
  - 완료: 남은 NLE/Whisper/STT/real-device/release/post-release 작업을
    `docs/planning_queue/ACTION_ITEMS.md` 하나로 그룹화했다. 기존
    `docs/nle_engine/optimize.md`와 `docs/speech_stt/Whisper_STT.md`는 live queue
    역할을 제거하고 reference/archive context로 고정했다.
  - 완료: public v1 방향을 paid-upfront/no-ads로 정리하고, Auto Caption /
    Recognition을 paid v1 included value로 명시했다. AdMob/Remove Ads 중심
    monetization은 public first-release 방향에서 제외하고 Debug/Beta legacy
    regression context로만 남겼다.
  - owner docs:
    - `docs/planning_queue/ACTION_ITEMS.md`
    - `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`
    - `docs/planning_queue/development_plan.md`
    - `AGENTS.md`
    - `docs/README.md`
    - `docs/workflow_operations/AGENT_HARNESS.md`
    - `docs/agent_communication/cooperation.md`
    - `docs/nle_engine/README.md`
    - `docs/speech_stt/README.md`

- `Restore v01.00.15 playhead/time widget intrinsic contract`
  - 완료: `TimelinePlayheadView.swift`에서 시간/프레임 위젯과 자막 프리뷰
    위젯을 측정 전 fixed width로 잠그지 않도록 복원했다. Time/frame은 각 줄
    `lineLimit(1)` + intrinsic width를 유지하고, 자막 프리뷰는 단일행 텍스트는
    줄바꿈 없이, 명시적 2줄 텍스트는 2줄 wrapping으로 표시한다.
  - 완료: placement 최소폭을 time `92pt`, subtitle preview `220pt`로 올리고,
    재생 중 subtitle preview width 측정 회복을 허용했다. 위젯 적용폭은 viewport
    내부로 clamp하되 tiny bootstrap self-lock을 허용하지 않는다.
  - 완료: analyzer가 measured/applied width, min-width violation,
    `playhead_handle_line_desync_px`를 요약하고 위반 시 실패하도록 확장했다.
  - Jammini handoff 판정: 수정채택. 한 줄 `fixedSize`, 단일 placement
    transaction, handle/line desync proof gap 지적을 반영했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
    - `docs/project_reference/term_mapping.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-text -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-text build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2/`
      with `basic_features` and `nle_playback` passed.
    - connected-iPad `editor_workflow` proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2-editor_workflow/`
      with `assertion_count=11`, `assertion_failure_count=0`, snapshots `3`.
  - 핵심 device fields:
    - `playhead_time_widget_applied_width_min=92.0`
    - `playhead_time_widget_measured_width_max=100.5`
    - `playhead_time_widget_min_width_violation_count=0`
    - `subtitle_preview_widget_applied_width_min=220.0`
    - `subtitle_preview_widget_measured_width_max=227.5`
    - `subtitle_preview_widget_min_width_violation_count=0`
    - `playhead_handle_line_desync_px_max=0.0`
    - display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback
      cache rebuilds `0`, render packet samples `16`.
  - note: focused Xcode test/build still emit existing GoogleMobileAds umbrella
    header warnings. They are unchanged by this UI restoration batch.

- `Playhead widget intrinsic-width hardening`
  - 완료: 기존 01.00.15 UI 복원 proof에서 time/frame 위젯 measured max
    `100.5` 대비 applied min `92.0`이 남아 있던 것을 확인하고, left
    time/frame widget minimum width를 `108pt`로 상향했다.
  - 완료: analyzer가 viewport 안에 measured width가 들어갈 수 있는데 applied
    width가 더 작으면 실패하도록
    `playhead_time_widget_applied_below_measured_count`와
    `subtitle_preview_widget_applied_below_measured_count`를 추가했다.
  - 완료: `lesson_n_learned.md`에 01.00.15 playhead UI acceptance를
    intrinsic width, viewport clamp, raw placement transaction 로그까지 한
    묶음으로 보도록 보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `ios/Scripts/run_changed_feature_device_validation.py`
    - `ios/Scripts/run_nle_validation_matrix.sh`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-width-108 -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-width-108-v2 build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-width-108-final-20260629T015103Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.30 (86)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=108.0`,
      `playhead_time_widget_measured_width_max=100.5`,
      `playhead_time_widget_applied_below_measured_count=0`.
    - `subtitle_preview_widget_applied_width_min=220.0`,
      `subtitle_preview_widget_measured_width_max=227.5`,
      `subtitle_preview_widget_applied_below_measured_count=0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`, CPU p95 `55.3`.

- `Playhead handle detachment raw placement diagnostics`
  - 완료: 플레이헤드 세로선, 핸들, 빨간 slice grip, 시간/프레임 위젯, 자막
    프리뷰 위젯을 하나의 placement transaction으로 검증하도록 raw 좌표
    diagnostics를 추가했다.
  - 완료: `playhead_line_x`, `playhead_handle_center_x/y`,
    `playhead_grip_center_x/y`, `playhead_grip_resting_center_y`,
    `playhead_drag_intent`, `playhead_grip_line_desync_px`,
    `playhead_handle_y_out_of_rail`, `playhead_grip_detached_while_idle`를
    `playhead_time_widget_placement_sample`에 포함했다.
  - 완료: analyzer가 raw X 좌표만 있어도 handle/grip line desync를 계산하고,
    handle Y rail 이탈 또는 idle grip 분리 시 실패하도록 확장했다.
  - 완료: `lesson_n_learned.md`에 한 줄은 줄바꿈 없이 전체 텍스트,
    명시적 두 줄은 wrapping, 그리고 raw 좌표 없는 핸들 비행 proof 금지
    규칙을 유지/보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-placement -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-placement build -quiet`
    - connected-iPad install/launch:
      `ios/Reports/Logs/device-build.log`,
      `ios/Reports/Logs/device-install.log`, and
      `ios/Reports/Logs/device-launch.log`.
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-placement-raw-proof-20260629T0830Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.26 (82)`, failures `[]`, display/source/observer
      `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
      packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=92.0`,
      `subtitle_preview_widget_applied_width_min=220.0`,
      min-width violation counts `0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`.
    - visual snapshots captured: basic `4`, NLE playback `2`.

- `Playhead time/frame widget placement guard`
  - 완료: 플레이헤드 왼쪽의 frame/time popup이 줌/viewport 측정 레이스 중
    오른쪽으로 날아가지 않도록 `PlayheadUnifiedOverlayPlacementPolicy`를 추가해
    widget width와 origin을 viewport 안으로 clamp했다.
  - 완료: UI 깨짐 재발을 잡기 위해 narrow viewport, oversized measurement,
    left-of-playhead placement focused tests를 추가했고, 용어 사전에
    `타임위젯 / 프레임/시간 팝업` owner mapping을 추가했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `docs/project_reference/term_mapping.md`
  - Jammini handoff 판정: 수정채택. dynamic bounds clamp와 false-confidence
    gate 제안은 채택했고, 최종 owner는 `TimelinePlayheadView.swift` /
    `PlayheadUnifiedOverlayPlacementPolicy`로 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`
    - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-action-consolidation build -quiet`
  - note: focused test/build still emit existing GoogleMobileAds umbrella header
    warnings. Public no-ads release cleanup remains in `ACTION_ITEMS.md`.

- `Whisper C11 full-replacement drag guard`
  - 완료: `applySpeechAutoCaptionSegments(_:sourceLabel:)` full-replacement STT
    path가 active timeline drag 중 `subtitles`를 즉시 덮지 않도록
    latest-only defer guard를 추가했다. Drag finish는 방금 확정된 사용자 edit을
    보호하고, drag cancel은 latest replacement를 적용한다.
  - source of truth:
    `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`
  - 검증:
    - focused simulator tests:
      `speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive`,
      `finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit`,
      `cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

- `Exit red-box visual cleanup`
  - 완료: compact overflow Exit button의 destructive role source를 제거하고,
    shared bottom-menu presentation에 neutral exit chrome policy를 명시했다.
    종료 동작 자체는 바꾸지 않고, Debug/Beta device proof에는 최소 assertion만
    추가했다.
  - owner files:
    - `ios/Taption/UX/Release/BottomMenuPresentation.swift`
    - `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `ios/Taption/test/BetaDeviceTestRunner.swift`
    - `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`
    - `ios/Scripts/run_changed_feature_device_validation.py`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && python3 Scripts/run_changed_feature_device_validation.py --repo-root .. --run-id current-exit-red-box-dry-run --dry-run`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-exit-red-box -parallel-testing-enabled NO -only-testing:TaptionTests/BottomMenuPresentationTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-exit-red-box-device-v2/changed-feature-device-validation-manifest.json`
      with selected plans `basic_features`, `device_regression`, `unmapped_files=[]`,
      `status=passed`.
  - 핵심 assertion:
    `exit_red_box_visual_cleanup`, `exit_chrome_policy=neutral`,
    `exit_uses_destructive_role=false`, `red_box_present=false`,
    `preserves_exit_action=true`.
  - note: current connected iPad proof covers the first-release iPad surface plus
    shared role policy. If a future iPhone compact visual issue is reported,
    run an iPhone/compact visual proof as a separate surface.

- `Recognition menu naming: Auto Caption / 자동자막`
  - 완료: user-facing automatic-caption menu naming을 English `Auto Caption`,
    Korean `자동자막`으로 정리했고, internal `WhisperRecognition*` type/file/log
    vocabulary는 안정성을 위해 유지했다.
  - proof:
    - `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`
    - `ios/Taption/Resources/ko.lproj/Localizable.strings`
    - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
    - `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
    - `docs/project_reference/COMPATIBLE_DEVICES.md`
  - 검증:
    - `rg -n "자막인식" ios/Taption ios/TaptionTests ios/TaptionUITests` -> no matches
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AppUIStringsTests/projectBrowserAndSTTStringsStayActionable -only-testing:TaptionTests/AppUIStringsTests/voiceSpeechStringsStayEnglishAndActionable -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-auto-caption-naming-device/changed-feature-device-validation-manifest.json`
      with selected plan `device_regression`, `unmapped_files=[]`, `status=passed`.

- `Auto Caption progressive one-line generation proof`
  - 완료: connected iPad progressive proof에서 Auto Caption 진행 바가 보이고,
    생성 자막이 한 줄로 유지되며, 여러 progressive draft snapshot이 최종 완료 전
    기록되는 것을 확인했다.
  - proof:
    `ios/Reports/WhisperProgressiveProof/current-auto-caption-vad-touch-progressive/whisper-progressive-proof-current-auto-caption-vad-touch-progressive.jsonl`
  - 핵심 필드: `status=ok`, `progress_visible=true`,
    `first_visible_draft_latency_sec=29.93`, `one_line_violation_count=0`,
    `snapshot_count=4`, `progressive_update_count=3`.

- `Subtitle [x] blank-state regeneration proof`
  - 완료: video+SRT pair가 로드된 STT menu proof에서 subtitle `[x]` 경로로
    자막을 닫아 blank subtitle state를 만든 뒤 Auto Caption/STT 흐름을 진행하는
    전제를 검증했다.
  - 테스트 규칙: `docs/quality_validation/test_case.md`에도 video+SRT로 시작한
    STT/Auto Caption 검증은 먼저 subtitle editor `[x]`로 `No subtitles loaded.`
    상태와 video-preserved state를 확인한 뒤 Auto Caption Start를 누르도록
    명시했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_pair_subtitles_closed_before_generation`,
    `close_required=true`, `used_paired_subtitle=true`,
    `subtitle_count_before_close=4`, `subtitle_count_after_close=0`,
    `video_still_loaded=true`, `blank_state_status=blank_state_ready`.

- `Subtitle/video close controls for regeneration workflow`
  - 완료: subtitle editor `[x]`는 STT/Auto Caption 재생성을 위한 blank subtitle
    state를 만들고, video player `[x]`는 현재 video/player/waveform만 닫으면서
    subtitle rows와 selected subtitle/SRT state를 보존하는 경로를 검증했다.
  - STT 테스트 규칙: 영상+자막 세트로 시작한 STT/Auto Caption 검증은 반드시
    subtitle editor `[x]`로 자막을 먼저 닫아 `No subtitles loaded.` / video
    preserved 상태를 확인한 뒤 처음부터 새 Auto Caption 생성을 시작한다.
    video `[x]`는 새 영상 로드 경로 검증에만 사용하고, STT blank-state 전처리로
    사용하지 않는다.
  - proof:
    - subtitle `[x]`:
      `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
    - video `[x]` connected iPad manifest:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device/changed-feature-device-validation-manifest.json`
    - video `[x]` basic proof:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/beta-device-test-basic_features.jsonl`
    - video `[x]` app log:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/automation-latest.jsonl`
  - 핵심 fields: `assertion=video_closed`, `source=beta_device_video_x_close`,
    `selected_video_cleared=true`, `player_cleared=true`,
    `video_state_empty=true`, `waveform_cleared=true`,
    `subtitle_count_before=24`, `subtitle_count_after=24`,
    `subtitles_preserved=true`, `selected_subtitle_preserved=true`,
    `is_video_loaded_after=false`, `waveform_load_state_after=idle`,
    `waveform_cache_empty=true`.

- `Use STT2 fixed candidate menu proof`
  - 완료: `Use STT2` on/off control이 fixed candidate metadata를 노출하고,
    current runtime이 `single_whisperkit_progressive` / STT2 `not_run`으로
    솔직하게 기록되는 것을 connected iPad `stt_menu_actions`에서 검증했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_use_stt2_toggle_on`,
    `compact_ensemble_status=STT1 off · STT2 on · VAD on`,
    `stt2_candidate_source_model_id=openai/whisper-large-v3-turbo`,
    `stt2_candidate_model_id=large_multilingual`,
    `stt2_candidate_source_license=mit`, `stt2_runtime_status=not_run`,
    `stt_menu_use_stt2_toggle_off`.

- `change-scoped connected iPad auto verification runner`
  - 완료: 변경 파일 기준으로 관련 real-device validation plan을 선택하고,
    connected iPad에서 해당 plan들을 실행하는 changed-feature runner proof를
    확보했다.
  - dry-run proof:
    `ios/Reports/BetaDeviceTest/current-auto-caption-vad-touch-dry-run/changed-feature-device-validation-manifest.json`
  - connected iPad proof:
    `ios/Reports/BetaDeviceTest/current-stt2-blank-state-device/changed-feature-device-validation-manifest.json`
  - 핵심 필드: selected plans `basic_features`, `editor_workflow`,
    `speech_recognition`, `stt_menu_actions`, `nle_playback`,
    `device_regression`; all `status=passed`; `unmapped_files=[]`.

- `v01.00.19 TestFlight release closeout`
  - 완료: 앱 버전을 `01.00.19`, 빌드 번호를 `75`로 올리고
    `docs/release_notes/RELEASE_v01.00.19.md`를 추가했다.
  - 완료: Release archive/export/upload가 성공했고 App Store Connect에서
    `VALID` / `INTERNAL_ONLY`로 확인했다.
  - proof:
    - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
    - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
  - 검증:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`

- `docs action queue consolidation`
  - 완료: `docs/planning_queue/ACTION_ITEMS.md`에서 완료된 NLE/Whisper/STT/AV1
    proof 항목을 제거하고, live queue에는 release blocker, NLE remaining
    guard, subtitle-video audio export, real-device automatic validation proof,
    Recognition release work, post-release roadmap만 남겼다.
  - 완료: NLE/Whisper 설계 문서는 reference로 유지하고, 실행 항목의 source
    of truth는 `docs/planning_queue/ACTION_ITEMS.md`로 고정했다.
  - 완료: `docs/README.md`, `docs/project_reference/PROJECT_STRUCTURE.md`,
    `docs/quality_validation/VALIDATION.md`, `docs/quality_validation/test_case.md`,
    `docs/real_device_testing/README.md`에 실기기 검증 문서 라우팅을 반영했다.
  - 완료: 루트 `implementation_plan.md`, 루트 `ORIGINAL_REQUEST.md`,
    `ios/ORIGINAL_REQUEST.md`를
    `docs/archive_legacy/root_docs_20260628/` 아래로 보존 이동하고,
    active docs/scripts는 `docs/nle_engine/optimize.md`와
    `docs/planning_queue/ACTION_ITEMS.md`를 보도록 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_av1_current_path.py`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`

- `Debug/Beta real-device validation harness`
  - 완료: `ios/Scripts/run_real_device_validation.sh`를 추가하고, 기존
    `run_beta_device_test.sh`에 video+same-basename SRT staging을 연결했다.
  - 완료: `real_device_basic_validation` / `real_device_full_validation` 플랜을
    `ios/Taption/test/BetaDeviceTestRunner.swift`에 추가했다.
  - 완료: UI state log, assertion log, visual snapshot copy-back, post-test
    termination flow를 Debug/Beta 경로에 연결했다.
  - 완료: Release generic iOS build가 통과하여 release compile surface를 깨지
    않는 것을 확인했다.
  - 남은 증거: 실제 iPad run은 기기 잠금 때문에 실행되지 못했으며, 잠금 해제
    후 `ACTION_ITEMS.md`의 `real-device automatic validation proof`로 닫는다.

- `NLE / AV1 / software codec proof archive`
  - 완료: C71-C88 계열 NLE runtime, visual ROI, diagnostics final-gate, AV1 route,
    AV1 cancellation cleanup, 90s soak, codec route table, validation matrix,
    binary-size observation, owner decision, and software-codec release gate
    proof를 완료 증거로 보존했다.
  - 대표 proof:
    - `docs/nle_engine/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
    - `docs/nle_engine/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
    - `docs/archive_legacy/nle_checkpoints_20260628/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
    - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
    - `docs/validation_evidence/software_codec_release_gate.json`

- `Whisper/STT C09 proof archive`
  - 완료: post-v1 correction contract, progressive real-device proof, STT menu
    model management proof, generated subtitle fluorescent-cyan style proof를 완료
    증거로 보존했다.
  - 대표 proof:
    - `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
    - `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/whisper-progressive-proof-20260627T-final-whisper-progressive.jsonl`
    - `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`

## 2026-06-29

- `C116 retained static subtitle text raster layer`
  - 완료: non-editing static subtitle timeline text를 retained raster tile cache로
    이동하고, editing/drag/long-press/merge/selection 예외와 hit-test shell은
    기존 SwiftUI 경로로 보존했다.
  - 완료: C116 compact automation fields를 추가했다:
    `is_c116_retained_static_text_layer_active`,
    `c116_retained_static_text_layer_primitive_count`,
    `c116_swiftui_static_text_body_count`,
    `c116_static_text_raster_layer_cache_hit_count`,
    `c116_static_text_raster_layer_cache_miss_count`,
    `c116_static_text_raster_layer_rebuild_count`,
    `c116_static_text_raster_layer_fallback_render_count`,
    `c116_static_text_raster_layer_stability_key`.
  - 완료: subtitle preview widget bootstrap/minimum width를 `240pt`로 올려
    measured max `227.5pt` 한 줄 텍스트가 초기 샘플에서도 잘리지 않게 했다.
  - 완료: analyzer가 C116 evidence와 compact playhead-widget diagnostics를
    구분해 검증하도록 확장했다. playhead_widget은 C108에서 0개면 실패하되,
    coalesced diagnostics를 고려해 correlation ratio failure에서는 제외한다.
  - owner files:
    - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    - `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlock.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected-iPad proof:
    - install/launch: `ios/Reports/Logs/c116-device-install-launch.log`
    - changed-feature final:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`
      with `basic_features` and `nle_playback` passed.
    - text-visible C116 snap-on:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`
  - 핵심 device fields:
    - app version/build `01.00.31 (87)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`.
    - C116 raster: playback cache hit max `48`, miss max `0`, rebuild max `0`,
      fallback max `0`, stability-key changes `0`, retained static text primitive
      max `48`, SwiftUI static text body max `0`.
    - widget guard: time widget applied-below-measured `0`, subtitle preview
      applied min `240.0`, measured max `227.5`, applied-below-measured `0`.
    - CPU p95 `93.5`; remaining text-visible CPU is no longer explained by
      static text raster misses or SwiftUI static text bodies.
