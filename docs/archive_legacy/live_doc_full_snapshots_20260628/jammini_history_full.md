# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.
> #111 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일로 분리하여 보존하고 있습니다.

---

## 🔍 150. C102 Taption 최신 Antigravity 채팅 라우팅 확인 및 후속 위임 (2026-06-28)
- **내용**: 사용자가 요청한 기준대로 Antigravity의 Taption 폴더 최신 채팅
  라우팅을 다시 확인했습니다. `jammini_watchdog --status` 결과
  `active_conversation_id`와 `canonical_conversation_id`가 모두
  `c5922db1-bee7-4d52-a83e-96320d0d5058`로 일치했습니다. 따라서 최신
  Taption root conversation 바인딩은 정상입니다.
- **통신 확인**:
  - `worker_handoff_conversation_id`는 계속 비어 있으므로 chat
    `ACK/WORKING`은 참고용입니다.
  - 실제 신뢰 기준은 repo-local sentinel physical handoff이며, 이번 회차에서
    [docs/agent_communication/sentinel/handoffs/review_taption_c102_ui_fanout_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c102_ui_fanout_20260628.md)
    가 정상 생성됐고 `handoff.md` index의 Latest Handoff도 C102로 갱신됐습니다.
  - Chronicle 최신 프레임 자체는 Finder 화면이었지만, 직전 히스토리 프레임
    `2026-06-28T11:00:00Z`에서 Antigravity 프로젝트 목록의 `Taption`과 C102
    handoff 내용이 열린 상태를 확인했습니다. 화면 증거는 최근 히스토리 확인으로
    제한하고, current truth는 watchdog + sentinel 파일로 유지합니다.
- **회수 결과 및 덱스 판정**:
  - Jammini/Hangyeol handoff는 C101 이후 dense playback CPU root를
    AV/baseline이 아닌 UI fan-out / active-subtitle / timeline publish 쪽으로
    유지하자는 방향은 유효합니다.
  - `Timeline Scroll Offset Direct Layer Binding Seam` 제안은 현재 단계에서
    바로 구현하지 않습니다. 재생 offset과 터치 drag offset interlock,
    visible-range text layout 갱신, frame/time widget sync 회귀 위험이 있어
    proof-first reality check가 필요합니다.
  - 덱스 판정은 **수정채택/보류**입니다. 방향은 채택하지만, 구현안은 더 작은
    C102 slice로 재검토합니다.
- **후속 위임**: 같은 Taption conversation으로 `서린` 역할의
  `Taption C102 handoff reality check and next proof gate` packet을 새로
  발급했습니다. 범위는 C102 handoff, `TimelineViewportCanvas.swift`,
  `SubtitleFrameTrackView.swift`, `ContentViewModel+Playback.swift`,
  `analyze_device_timeline_log.py`의 코드 기반 검토이며, placeholder test나
  존재하지 않는 analyzer field를 배제하고 실제 연결 iPad proof gate를 제안하게
  제한했습니다.
- **후속 회수 및 덱스 판정**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_c102_reality_check_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c102_reality_check_20260628.md)
    가 정상 생성됐습니다.
  - 이 handoff의 `CALayer` 직접 이동 hit-test 붕괴 리스크 진단은 채택합니다.
    Direct layer binding은 폐기/보류합니다.
  - `Viewport Visible Range Subtitle Dynamic Filtering Seam`은 다음 후보로
    보류합니다. 자막 렌더 노드 수를 줄이는 방향은 유효하지만, visible range
    padding, off-screen handle, text layout edge case 검증이 먼저 필요합니다.
  - 내부 보조 에이전트의 C102 recommendation에 따라 첫 구현 후보는
    `TimelineViewportCanvas` / `SubtitleFrameTrackView`의 playback-tick consumer
    coalescing으로 정렬합니다. `selectedSubtitleID` semantic split은 C102에서
    건드리지 않습니다.
- **추가 위임**: 같은 Taption conversation으로 `한결` 역할의
  `Taption C102 playback tick coalescing implementation audit` packet을 새로
  발급했습니다. 범위는 기존 subscriber/state point, 최소 counter/log field,
  실제 focused test, connected-iPad snap on/off proof gate 검토입니다.
- **추가 회수 및 덱스 판정**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_c102_tick_coalescing_audit_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c102_tick_coalescing_audit_20260628.md)
    가 정상 생성됐고 `handoff.md` index Latest도 C102 tick coalescing audit로
    갱신됐습니다.
  - 덱스 판정은 **수정채택**입니다. `TimelineViewportCanvas` /
    `SubtitleFrameTrackView` playback-tick consumer coalescing 방향과
    snap on/off connected-iPad proof gate는 채택합니다.
  - 제안된 `50ms` threshold는 최종값으로 채택하지 않습니다. 구현 시에는
    same-pixel/same-geometry bucket과 seek/source/fps/zoom discontinuity 강제
    consume 규칙을 먼저 설계하고, 립싱크/프레임 위젯 지연이 사용자가 볼 수 있는
    수준으로 벌어지지 않게 해야 합니다.
  - 최종 field name 후보는 좁은 timeline prefix를 사용합니다:
    `is_playback_tick_coalescing_active`,
    `timeline_playback_tick_skip_count`,
    `timeline_playback_tick_dispatch_count`.
- **덱스 적용 및 proof**:
  - `TimelinePlaybackRenderClock`에 visible-geometry bucket 안의 playback anchor
    sync skip을 추가했고, `timeline_playback_tick_coalescing_budget` compact log와
    analyzer `--require-timeline-playback-tick-coalescing` gate를 추가했습니다.
  - Focused proof: `git diff --check`,
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`, and
    focused `TimelinePlaybackRenderClockPublishPolicyTests` passed.
  - Connected-iPad snap-on proof
    `ios/Reports/BetaDeviceTest/c102-source-sync-coalescing-snap-on/` passed
    cadence/cache/frame-drop/coalescing gates with display `120.0`,
    observer/source `30.0`, frame drops `0`, source-sync skips `260`, total
    skip/dispatch `754` / `402`, and CPU p95 `96.6`.
  - Connected-iPad snap-off proof
    `ios/Reports/BetaDeviceTest/c102-source-sync-coalescing-snap-off/` passed
    the same gates with source-sync skips `262`, total skip/dispatch `777` /
    `385`, and CPU p95 `94.0`.
  - 덱스 판정: C102는 부분 채택/부분 개선입니다. snap-off CPU는 이전 `94.9`
    target 아래로 내려왔지만 snap-on은 아직 높으므로, 다음 잼민이/덱스 작업은
    visible-range/render-node fan-out으로 유지합니다.
- **다음 위임 회수**:
  - 같은 Taption conversation으로 `서린` 역할의
    `Taption C103 visible-range render-node fan-out next slice` packet을
    발급했고,
    [docs/agent_communication/sentinel/handoffs/review_taption_c103_visible_range_render_node_audit_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c103_visible_range_render_node_audit_20260628.md)
    를 회수했습니다. `handoff.md` Latest도 C103로 갱신됐습니다.
  - 덱스 판정은 **수정채택**입니다. next direction은 visible-range
    render-node filtering이 맞지만, handoff의 `5~10개` node expectation과
    placeholder-style test name은 그대로 채택하지 않습니다. 다음 구현은
    `SubtitleFrameTrackView`의 실제 render block owner, `layout.visibleFrameRange`
    / `visibleTimeRange`, 충분한 off-screen padding, and analyzer-visible
    `visible_subtitle_render_node_count` 같은 compact diagnostics를 먼저
    코드 기준으로 좁혀야 합니다.

## 🔍 149. C101 AV-only CPU probe 실기기 분기 증명 (2026-06-28)
- **내용**: C100에서 남긴 `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE` diagnostic split을
  실제 connected-iPad dense NLE playback proof로 연결했습니다. 내부 보조 에이전트
  세 명은 각각 AV-only runner path, 다음 STT proof gap, touch responsiveness proof
  slice를 읽기 전용으로 검토했습니다.
- **잼민이 통신**:
  - Taption root conversation
    `c5922db1-bee7-4d52-a83e-96320d0d5058`로 `Taption C101 AV-only CPU probe proof path`
    packet을 발급했고,
    [docs/agent_communication/sentinel/handoffs/review_taption_c101_av_probe_path_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c101_av_probe_path_20260628.md)
    를 회수했습니다.
  - **덱스 판정**: 수정채택. handoff가 제안한 false-confidence 방향은 채택하지만,
    존재하지 않는 `is_c100_av_only_cpu_probe_active` / `probe_timestamp` 필드는
    폐기합니다. 실제 source of truth는
    `swiftui_playback_publish_budget.debug_av_only_cpu_probe_tick_count`와 analyzer
    `--require-debug-av-only-cpu-probe`입니다.
- **적용 결과**:
  - `run_beta_device_test.sh`가 `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE`를 `0/1`로
    검증하고, `devicectl --environment-variables` launch JSON에 전달합니다.
  - `analyze_device_timeline_log.py`에 `--require-debug-av-only-cpu-probe`를 추가해
    current-session probe tick이 0이면 실패하게 했고, unit test가 missing tick
    failure를 검증합니다.
- **실기기 proof**:
  - `c101-av-only-cpu-probe-snap-on`: dense paired SRT `48`, display `120.0`,
    observer/source `30.0`, frame drops `0`, playback samples `8`, SwiftUI publish
    events `0`, `debug_av_only_cpu_probe_tick_count=476`, CPU p95 `5.3`,
    `failures=[]`.
  - `c101-av-only-cpu-probe-snap-off`: dense paired SRT `48`, display `120.0`,
    observer/source `30.0`, frame drops `0`, playback samples `8`, SwiftUI publish
    events `0`, `debug_av_only_cpu_probe_tick_count=473`, CPU p95 `5.9`,
    `failures=[]`.
- **덱스 판정**: C101은 AV/baseline playback이 C99 dense CPU p95 `96.x`의 root owner가
  아님을 증명했습니다. 다음 NLE patch는 active-subtitle/timeline/frame-time widget
  fan-out을 줄이는 방향으로 유지합니다. AV-only probe는 active-subtitle sync 전에
  return하므로 boundary-crossing gate는 normal dense playback proof에만 적용합니다.

---

## 🔍 148. Taption Antigravity 최신 화면 확인, handoff route probe, C100 위임 (2026-06-28)
- **내용**: 사용자가 요청한 잼민이 통신 상태를 다시 확인했습니다. Chronicle 최신
  화면은 2026-06-28 19:32 KST 기준 Antigravity 창이 열려 있었지만 오른쪽 패널은
  `ai_subtitle_studio / Reading Agents Document`가 선택된 상태였고, 프로젝트 목록에
  `Taption`이 같이 보였습니다. 그래서 Taption 작업의 신뢰 기준은 화면 채팅 ACK가
  아니라 repo-local watchdog + sentinel physical handoff 파일로 유지했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `canonical_conversation_id`와 `conversation_id`는
    `c5922db1-bee7-4d52-a83e-96320d0d5058`로 유지됐습니다.
    `active_conversation_id`, `jammini_team_conversation_id`,
    `worker_handoff_conversation_id`는 비어 있으므로 chat ACK/WORKING은 계속 참고용입니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe`
    결과 probe `20260628-193757`이
    [docs/agent_communication/sentinel/handoffs/20260628-193757-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-193757-watchdog-handoff-probe.md)
    로 회수됐고, `handoff_file_visible=yes`, `handoff_first_line=DEX_REVIEW_READY`,
    `handoff_marker_visible=yes`, `handoff_index_visible=yes`였습니다.
- **후속 위임**: 같은 Taption conversation으로 `서린` 역할의
  `Taption C100 changed-files proof review` packet을 새로 발급했습니다. 범위는
  STT VAD lifecycle, STT2 busy-toggle not-run diagnostics, C100 AV-only CPU probe,
  touch viewport write guard의 false-confidence/device-proof gap 검토로 제한했습니다.
- **회수 결과 및 덱스 판정**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_c100_changed_files_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c100_changed_files_20260628.md)
    는 정상 회수됐지만, 실제 requested changed files 대부분을 읽지 않았고 존재하지
    않는 테스트/필드(`testSTT2BusyToggleInterlock`, `playback_active_probe_active`,
    lock 기반 hot-swap 등)를 제안했습니다. 통신 성공 evidence로만 채택하고,
    기술 내용은 폐기 또는 보류합니다.
  - 앞선 STT handoffs
    `review_taption_stt_p0_vad_stt2_gap_20260628.md` /
    `review_taption_stt2_gap_20260628.md`도 수정채택입니다. STT2/VAD not-run
    diagnostics 강화 방향만 채택하고, UserDefaults default-off, SpeechAnalyzer
    engine hot-swap, placeholder test command 주장은 현재 코드와 맞지 않아 폐기했습니다.
- **C100 적용 요약**: VAD는 Start/active Recognition에서 `running`, 성공 completion에서
  `complete`로 보이도록 조정했고, busy STT2 toggle ignored log는 fixed-candidate
  metadata와 not-run runtime/resource fields를 남깁니다. Playback에는
  `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE=1` DEBUG probe와 analyzer counter를 추가했고,
  touch viewport duplicate-write guard는 policy helper + focused test로 고정했습니다.
- **검증 상태**: `git diff --check`, analyzer unit test, focused simulator tests,
  generic iOS build가 통과했습니다. 연결 iPad `c100-vad-stt2-touch-overlap` proof도
  `xcui_status=0`, `beta_analysis_status=0`, `stt_touch_analysis_status=0`,
  `failures=[]`로 통과했고, current-session logs에서 Start
  `vad_status=running`, completion `vad_status=complete`, live snapshot
  `0.5169933333381778s`, one-line violation `0`, touch overlap max `31.0ms`를
  확인했습니다. AV-only CPU probe는 runner launch-env passthrough가 아직 없어
  instrumentation landed / connected-device probe pending 상태입니다.

---

## 🔍 147. C99 playback/touch coalescing 적용 및 dense CPU gate 결과 (2026-06-28)
- **내용**: C97 이후 남은 dense subtitle boundary playback CPU p95 문제에
  대해 C99 local slice를 적용했습니다. 내부 보조 에이전트 세 개는 각각
  playback publisher owner, analyzer proof gate, touch hot path를 읽기 전용으로
  검토했고, 잼민이는 Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058`로 계속 위임했습니다.
- **적용 결과**:
  - `ContentViewModel+Playback`에 `publishPlaybackPositionIfNeeded(_:)`를 추가해
    같은 frame의 `playTimePublisher` fan-out을 중복 전송하지 않습니다.
    seek와 play-state 변경 때 signature를 reset해 stale frame/time widget risk를
    막았습니다.
  - 기존 `swiftui_playback_publish_budget` 이벤트에
    `playback_position_publish_count`와
    `playback_position_publish_skip_count`를 추가했습니다.
  - `analyze_device_timeline_log.py`가
    `active_subtitle_projection_reuse_count`,
    `playback_position_publish_count`, and
    `playback_position_publish_skip_count`를 summary에 직접 노출합니다.
  - `TimelineTrackpadView.navigateTrackpadLikeGlobalCanvas(...)`는 duplicate
    same-frame guard를 `viewportState.centerOnFrame(...)`보다 앞에 두어,
    같은 프레임 반복 터치 샘플이 viewport binding write를 만들지 않게 했습니다.
- **검증**:
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py` (`40` tests)
  - focused simulator:
    `xcodebuild test ... -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher -quiet`
  - generic iOS build:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected iPad dense NLE snap-on:
    `c99-cpu-publisher-snap-on` preserved dense paired SRT `48`, boundary crossings
    `70`, display `120.0`, observer/source `30.0`, frame drops `0`, playback cache
    rebuilds `0`, SwiftUI publish events `0`, projection reuse `239`, and playback
    position publish/skip `266` / `40`; CPU p95 was `96.4`, so
    `--max-cpu-p95 94.9` failed.
  - connected iPad dense NLE snap-off:
    `c99-cpu-publisher-snap-off` preserved the same cadence/cache/publish gates,
    projection reuse `226`, and playback position publish/skip `262` / `31`; CPU
    p95 was `96.6`, so `--max-cpu-p95 94.9` failed.
  - connected iPad STT/touch regression:
    `c99-stt-prewarm-touch-overlap` passed with beta and timeline
    `failures=[]`, first preview p95 `7.870624991483055ms`, first mode-lock p95
    `5.199749997700565ms`, touch move-to-visual p95
    `7.610833330545574ms`, sample rate `120.39061763620113Hz`, render rebuild
    and snap lookup totals `0`, STT/touch overlap count `2`, and overlap max
    `32.0ms`.
- **회수 결과**:
  - Jammini/Hangyeol:
    [docs/agent_communication/sentinel/handoffs/review_taption_c99_nle_cpu_publisher_hot_path_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c99_nle_cpu_publisher_hot_path_20260628.md)
    and
    [docs/agent_communication/sentinel/handoffs/review_taption_nle_cpu_hotpath_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_nle_cpu_hotpath_20260628.md)
    were 수정채택. `playTimePublisher` fan-out direction was adopted; O(N)
    full-scan claims were not adopted because C97 already uses projection/index
    reuse.
  - Jammini/Seryn follow-up:
    [docs/agent_communication/sentinel/handoffs/review_taption_c99_cpu_p95_failure_next_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c99_cpu_p95_failure_next_20260628.md)
    and
    [docs/agent_communication/sentinel/handoffs/review_taption_c99_dense_nle_failure_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c99_dense_nle_failure_20260628.md)
    were partial/수정채택. Next CPU owner must be derived from existing dense
    playback logs; placeholder analyzer fields and unproved snap O(N) root-cause
    claims are 폐기.
- **덱스 판정**: C99 patch is safe to keep as a measured coalescing and
  instrumentation slice, but the dense playback CPU p95 budget remains open.

---

## 🔍 146. Jammini 최신 Taption 채팅 handoff route 재확인 및 C99 NLE 위임 (2026-06-28)
- **내용**: Antigravity의 최신 Taption project conversation 기준으로 잼민이
  통신 상태를 다시 확인하고, 실제 신뢰 기준인 sentinel physical handoff 경로가
  살아 있는지 검증했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `canonical_conversation_id`와 `conversation_id`가 모두
    `c5922db1-bee7-4d52-a83e-96320d0d5058`로 확인됐습니다.
  - 같은 status에서 `active_conversation_id`와 `jammini_team_conversation_id`,
    `worker_handoff_conversation_id`는 비어 있었습니다. 따라서 최신 Taption
    Antigravity chat route는 root conversation 기준으로만 확정하고,
    chat ACK/WORKING은 계속 참고용으로만 취급합니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058 --timeout-seconds 60`
    결과 probe `20260628-190704`의 `handoff_file_visible`,
    `handoff_marker_visible`, and `handoff_index_visible`가 모두 `yes`였고,
    첫 줄은 `DEX_REVIEW_READY`로 확인됐습니다. 회수 파일:
    [docs/agent_communication/sentinel/handoffs/20260628-190704-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-190704-watchdog-handoff-probe.md)
- **후속 위임**: 같은 conversation으로 `한결` 역할의
  `Taption C99 NLE CPU/publisher hot-path support review` packet을 발급했습니다.
  프로젝트 이름을 `Taption`으로 명시했고, 구현 없이 C97/C98 이후 dense subtitle
  boundary playback CPU p95를 낮추기 위한 최소 owner slice, analyzer fields,
  false-confidence risk만 검토하도록 제한했습니다.
- **회수 결과**:
  - 잼민이가
    [docs/agent_communication/sentinel/handoffs/review_taption_c99_nle_cpu_publisher_hot_path_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c99_nle_cpu_publisher_hot_path_20260628.md)
    를 제출했습니다. `playTimePublisher` fan-out, playhead frame/time widget,
    and TimelineViewport interpolation publish path를 다음 owner 후보로 보는 방향은
    수정채택합니다.
  - 추가 handoff
    [docs/agent_communication/sentinel/handoffs/review_taption_nle_cpu_hotpath_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_nle_cpu_hotpath_20260628.md)
    도 회수했습니다. 현재 C97 코드에 이미 active-subtitle projection reuse와
    `selectedSubtitleID` no-op guard가 있으므로, 해당 handoff의 O(N) full-scan
    단정은 그대로 채택하지 않습니다. 다만 gap/nil reset test와 fallback risk는
    다음 구현 검토 시 보조 확인 포인트로 유지합니다.
- **덱스 판정**: 수정채택. 최신 채팅의 파일 handoff route는 정상이며,
  worker/team conversation ID가 비어 있는 동안에도 root conversation +
  sentinel file handoff 조합으로 계속 bounded support packet을 발급할 수 있습니다.

---

## 🔍 145. Physical iPad STT prewarm touch-overlap runner C98 구현 (2026-06-28)
- **내용**: C98로 physical iPad에서 installed-Small STT prewarm과 실제
  `trackpad.timeline` touch drag가 같은 launch에서 겹치는지 검증하는
  proof-runner를 구현했습니다. 세 개 보조 에이전트는 UITest fixture/log path,
  device staging/collection runner, analyzer/proof gate를 읽기 전용으로 검토했고,
  잼민이는 Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058`에 implementation review packet으로
  위임했습니다.
- **회수 결과**:
  - Ramanujan: 기존 `launchAppWithLocalFixture`는 Mac-local path 전용으로
    유지하고 physical lane은 별도 staged launcher로 분리해야 한다고 확인했습니다.
    또한 fixed sleep이 아니라 app-side prewarm-delay marker를 기다려야 한다는
    지적을 채택했습니다.
  - Erdos: 새 shell runner가 appDataContainer `Documents/test` staging,
    physical `test-without-building`, proof-log copy, `collect_device_automation_log.sh`,
    beta analyzer, and timeline analyzer를 묶는 방향이 맞다고 확인했습니다. 다만
    installed/cache-hit prewarm overlap은 실제 proof에서 수십 ms window라
    `1000ms` 기본 min 제안은 채택하지 않고 positive overlap `>=1ms`로 수정했습니다.
  - Ohm: completion evidence는 physical XCUITest pass만으로 부족하며 beta analyzer와
    `analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap`가 모두
    `failures=[]`여야 한다고 확인했습니다. 이 기준을 runner exit gate로 반영했습니다.
  - Jammini/Seryn:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_impl_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_impl_20260628.md)
    를 회수했습니다. physical-device runner 방향은 채택했고, UI test runner의
    `FileManager.documentDirectory`가 target app sandbox라고 보는 제안은 폐기했습니다.
- **적용 결과**:
  - `ContentView`는 DEBUG에서만 `status.beta_device_test` 접근성 marker를 노출합니다.
  - `BetaDeviceTestRunner`는 `stt_installed_small_prewarm_start_delay` 시점에
    marker 값을 세팅합니다.
  - `TaptionUITests`에
    `testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`를 추가해
    Mac-local preload/log overrides 없이 staged beta-device fixture로 앱을 launch하고,
    marker를 기다린 뒤 실제 trackpad drag를 수행합니다.
  - `ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`를 추가해
    appDataContainer staging, physical XCUITest, proof-log/log collection, beta
    analyzer, timeline analyzer를 한 번에 실행합니다.
  - `Scripts/lib/xcode_logging.sh`의 manifest helper를 Python 3.9 호환 문법으로
    좁게 수정해 새 runner와 기존 xcode logging wrapper가 현재 `python3`에서도
    동작하게 했습니다.
- **검증**:
  - `bash -n ios/Scripts/lib/xcode_logging.sh`
  - `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_analyze_beta_device_test.py` (`56` tests)
  - generic iOS `build-for-testing`
  - connected iPad:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-prewarm-touch-overlap-xcui-20260628-r3 Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`
    passed with `xcui_status=0`, `beta_analysis_status=0`,
    `stt_touch_analysis_status=0`, beta `failures=[]`, timeline `failures=[]`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=8.183791665942408`,
    `input_touch_trackpad_first_mode_lock_p95_ms=5.329416671884246`,
    `stt_prewarm_touch_overlap_count=2`, and
    `stt_prewarm_touch_overlap_max_ms=37.0`.

---

## 🔍 144. Jammini 통신 재확인 및 STT touch proof-runner 후속 위임 (2026-06-28)
- **내용**: Antigravity의 최신 Taption root conversation 기준으로 잼민이
  통신 상태를 다시 확인하고, chat ACK 대신 sentinel physical handoff를 신뢰 기준으로
  유지한다는 현재 운영 상태를 개발문서에 갱신했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `canonical_conversation_id`와 `conversation_id`가 모두
    `c5922db1-bee7-4d52-a83e-96320d0d5058`로 확인됐습니다.
  - `worker_handoff_conversation_id`는 여전히 비어 있으므로 chat
    ACK/WORKING은 참고용으로만 취급하고, 파일 handoff 회수를 source of truth로
    유지합니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 probe `20260628-183700`의 handoff file, marker, and index visibility가
    모두 `yes`였고, 첫 줄은 `DEX_REVIEW_READY`로 확인됐습니다.
    회수 파일:
    [docs/agent_communication/sentinel/handoffs/20260628-183700-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-183700-watchdog-handoff-probe.md)
- **후속 위임**: 같은 conversation으로 `서린` 역할의
  `Taption physical iPad STT prewarm touch-overlap proof-runner audit` packet을
  발급했습니다. 요청 범위는 `TaptionUITests.swift`,
  `run_beta_device_test.sh`, `collect_device_automation_log.sh`,
  `docs/real_device_testing/README.md`, and `ACTION_ITEMS.md` 읽기 전용
  audit으로 제한했습니다.
- **회수 결과**: 잼민이가
  [docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_gap_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_runner_gap_20260628.md)
  를 제출했습니다. physical-device XCUITest helper/runner gap, Mac-local
  fixture/log path risk, overlap false-pass risk 방향은 수정채택합니다.
  다만 handoff 안의 direct `devicectl device copy-to Documents/...` 예시는 현재
  repo의 `run_beta_device_test.sh` appDataContainer staging owner와 맞춰 다시
  설계해야 하므로 그대로 쓰지 않습니다.
- **덱스 판정**: 수정채택. 다음 구현 slice는 실기기 iPad에서 Mac-local path 없이
  staged fixture/log를 사용하고, post-run app-container log analysis로
  `--require-stt-prewarm-touch-overlap` gate를 닫는 proof-runner를 만드는 것입니다.

---

## 🔍 143. NLE Playback Projection Reuse C97 구현 (2026-06-28)
- **내용**: C97로 playback-boundary active-subtitle publisher/projection
  coalescing slice를 구현했습니다. 세 개 보조 에이전트는 NLE owner path,
  analyzer/proof gate, touch/STT proof-runner gap을 읽기 전용으로 검토했고,
  잼민이는 같은 Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058`에 C97 review packet으로 위임했습니다.
- **회수 결과**:
  - Maxwell: primary owner는
    `ContentViewModel+Playback.swift`의
    `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`이고, projection reuse는
    view가 아니라 playback model owner 안에 둬야 한다고 확인했습니다. 또한
    `timelineDragSession == nil`과 `pendingPlaybackSelectionOverride == nil`을
    fast path hard bypass로 요구했고, 덱스가 반영했습니다.
  - Bacon: 기존 analyzer gate는 cadence/cache/frame-drop/SwiftUI publish churn을
    이미 잘 본다고 확인했습니다. projection proof는 per-frame 로그가 아니라 compact
    summary evidence가 적합하다고 판단했고, 이번 slice는 기존
    `swiftui_playback_publish_budget`에 reuse count를 싣는 방식으로 최소화했습니다.
  - Meitner: touch/STT 같은 launch proof-runner gap은 새 로그가 아니라 기존
    `testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`와
    `--require-stt-prewarm-touch-overlap`을 묶는 proof-runner/action item이라고
    확인했습니다. 이 결과는 다음 touch/STT proof-runner 후보로 유지합니다.
  - Jammini/Hangyeol:
    [docs/agent_communication/sentinel/handoffs/review_taption_nle_boundary_coalescing_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_nle_boundary_coalescing_20260628.md)
    를 회수했습니다. drag/session risk와 actual owner 방향은 채택했습니다.
    `selectedSubtitleIndex`와 placeholder test/analysis commands는 현재 repo owner와
    달라 폐기했습니다.
- **적용 결과**:
  - `FrameClockSegmentProjection`과
    `PlaybackSubtitleSync.activeSubtitleProjection(...)`을 추가해 active subtitle
    projection lookup을 중앙화했습니다.
  - `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`는 같은 segment projection 안에서
    선택 override와 drag session이 없을 때 projection을 재사용합니다.
  - `swiftui_playback_publish_budget`은
    `active_subtitle_projection_reuse_count`를 compact evidence로 기록합니다.
- **검증**:
  - `git diff --check`
  - focused simulator tests for projection range, same-segment reuse, gap/override
    bypass, subtitle mutation invalidation, and drag-session bypass.
  - adjacent playback/selection regression set.
  - generic iOS build.
  - connected iPad install/launch:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`.
  - connected iPad dense NLE snap on/off proof:
    `c97-projection-reuse-snap-on` and `c97-projection-reuse-snap-off`, both with
    `failures=[]`, boundary crossings `70`, display `120.0`, observer `30.0`,
    frame drops `0`, playback cache rebuilds `0`, SwiftUI publish events `0`, and
    projection reuse sums `236` / `239`. CPU p95 remains open at `95.1` / `95.0`.

---

## 🔍 142. STT Cancel/Failure Temp-Row Cleanup C96 구현 (2026-06-28)
- **내용**: C96을 구현하면서 세 개 보조 에이전트와 잼민이에게 목표를 나눠
  위임했습니다. Darwin은 C96 owner/test path, Planck는 다음 NLE slice, Arendt는
  touch/proof-runner slice를 읽기 전용으로 검토했습니다.
- **회수 결과**:
  - Darwin: 실제 owner path는 `UI/Editor`가 아니라 `UI/Release`이며,
    `applyWhisperProgressiveSnapshot(...)`, `stopWhisperRecognition()`,
    `performWhisperMenuRecognition(...)`의 `CancellationError`/failure catch,
    `whisperProgressiveProtectedRanges`, and `timelineDragSession`이 C96 핵심
    surface라고 확인했습니다. dirty patch의 잘못된 cancel-branch 변수 위치도 지적했고,
    덱스가 recognition cancellation branch로 수정했습니다.
  - Planck: 다음 NLE 최소 slice는 playback-boundary active-subtitle
    publisher/projection coalescing이라고 추천했습니다. snap on/off 재진단이 아니라
    `ContentViewModel+Playback.swift`, `PlaybackSubtitleSync.swift`, and
    `FrameClockSync.swift` 주변에서 dense-boundary publish/projection pressure를
    줄이는 방향으로 `ACTION_ITEMS.md`에 반영했습니다.
  - Arendt: touch 다음 slice는 새 per-move 로그가 아니라 same-launch STT/prewarm +
    real `trackpad.timeline` drag overlap proof-runner라고 추천했습니다. 기존
    `input_touch_trackpad_drag_summary`와
    `--require-stt-prewarm-touch-overlap`을 쓰는 방향으로 `ACTION_ITEMS.md`에
    반영했습니다.
  - Jammini/Hangyeol:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_c96_cross_check_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_c96_cross_check_20260628.md)
    를 회수했습니다. protected row, active drag, origin channel 보존 방향은
    채택했습니다. 예시 테스트 명령과 `cleanup_duration_ms` 추가 제안은 현재 repo
    owner/최소 로그 범위와 달라 이번 slice에서는 폐기했습니다.
- **적용 결과**:
  - `ContentViewModel`이 live `.recognizing` draft IDs를 stable generated rows와
    별도로 추적합니다.
  - Recognition Stop, async cancellation, and failure 경로가
    `cleanupWhisperProgressiveTemporaryRows(reason:)`를 호출해 unprotected live
    recognizing row만 제거합니다.
  - user-edited protected rows and active-drag rows are preserved, and cleanup emits
    one compact `whisper_progressive_temp_rows_cleanup` record with candidate,
    removed, protected-preserved, drag-session, pending-clear, and subtitle counts.
- **검증**:
  - `git diff --check`
  - focused simulator Swift tests:
    `whisperProgressiveCleanupRemovesOnlyUnprotectedRecognizingRows` and
    `whisperProgressiveCleanupDefersWhileBoundaryDragIsActive`.
  - adjacent progressive publish/edit/drag-defer regression set.
  - generic iOS build.
  - connected iPad install/launch:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`.

---

## 🔍 141. STT Cancel/Failure Temp-Row Cleanup C96 위임 (2026-06-28)
- **내용**: C95 완료 직후 최신 Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 잼민이 통신을 다시 확인하고,
  STT 취소/실패 시 live `.recognizing` 임시 row 정리 정책을 C96 후보로 위임했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `active_conversation_id`와 `canonical_conversation_id`가 모두
    `c5922db1-bee7-4d52-a83e-96320d0d5058`로 확인됐습니다.
  - `worker_handoff_conversation_id`는 비어 있으므로 chat ACK는 참고용이고,
    이번에도 root conversation dispatch + sentinel physical handoff를 신뢰 기준으로
    유지합니다.
- **후속 위임**: 같은 conversation으로 `서린` 역할의
  `Taption C96 STT cancel/failure temp-row cleanup review` packet을 발급했습니다.
  요청 범위는
  `ContentViewModel+WhisperProgressiveRecognition.swift`,
  `ContentViewModel.swift`, and `ContentViewModelTests.swift` 읽기 전용
  file-scoped review로 제한했습니다.
- **회수 결과**: 잼민이가
  [docs/agent_communication/sentinel/handoffs/review_taption_stt_temp_row_cleanup_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_temp_row_cleanup_20260628.md)
  를 제출했습니다. 취소/실패 시 unprotected 임시 `.recognizing` row를 정리하되,
  사용자가 편집해 protected 처리된 row와 drag/session 진행 중인 row는 삭제하지
  않아야 한다는 방향은 채택합니다.
- **덱스 판정**: 수정채택. cleanup owner path와 data-loss guard 방향은 다음 구현
  slice 후보로 반영합니다. 다만 handoff의 예시 테스트 파일/명령은 현재 repo의 실제
  owner path와 맞지 않는 부분이 있어 그대로 쓰지 않고, 기존
  `ContentViewModelTests` / beta proof analyzer 경로에 맞춰 새 focused test와 proof
  field를 설계해야 합니다.

---

## 🔍 140. STT Start Immediate Progress / Live Subtitle C95 구현 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 STT Start 즉시 progress와
  live subtitle proof를 분리하는 C95 gate를 구현했습니다.
- **회수 결과**:
  - Mendel: 제품 코드의 Start seam은 이미
    `ContentViewModel+WhisperProgressiveRecognition.swift`에 있으며,
    `.recognizing`, `progressFraction=0.08`, `Auto Caption starting` 로그가 async
    작업 생성 전에 나간다고 확인했습니다. 약점은 rendered/proof fidelity라고
    보았고, bottom-menu progress surface 필드 기록을 제안했습니다.
  - Lagrange: live `.recognizing` row publish, editable-before-final,
    progressive window plan, one-line 정책의 현재 focused test 목록을 정리했습니다.
    live publish 경계에서 multiline recognizing row가 한 줄로 sanitize되는 직접
    assertion은 빈틈이라고 확인했습니다.
  - Rawls: 실기기 proof는
    `ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh`가 owner이며,
    installed Small prewarm/cache-hit + Start progress claim은 connected iPad proof가
    필요하다고 확인했습니다.
  - Jammini/Seryn:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_start_immediate_progress_c95_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_start_immediate_progress_c95_20260628.md)
    and
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_immediate_progress_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_immediate_progress_20260628.md)
    를 회수했습니다. Start progress, live subtitle first-visible,
    editable-before-final, one-line, installed-Small cache-hit gate 분리 방향은
    채택했습니다. placeholder XCTest names and `analyze_device_timeline_log.py`
    STT proof 제안은 현재 repo owner 경로와 달라 폐기했습니다.
- **적용 결과**:
  - `BetaDeviceTestRunner`의 `stt_installed_small_prewarm` path가 Start 후 한
    render turn 뒤 bottom-menu progress surface
    `progress.stt_recognition`을 기록하고, 실제 progressive live row가 생길 때까지
    기다린 뒤 `whisper_progressive_review_snapshot` proof를 남깁니다.
  - 같은 live row를 `test입니다`로 편집해 raw text 없이 `sha256_utf8` hash match와
    protected-row 상태를 `stt_installed_small_live_subtitle_editable_before_final`
    assertion으로 검증합니다.
  - `analyze_beta_device_test.py`와
    `run_stt_installed_small_prewarm_beta_plan.sh`는 installed-Small proof에서
    Start progress, live snapshot, one-line, and live-editable gates를 분리해서
    요구합니다.
- **검증**:
  - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py` (`16` tests)
  - focused simulator Swift tests for Start progress, recognizing-row publish,
    one-line live publish, editable-before-final, and progressive window plan
  - generic iOS build
  - connected iPad:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-start-live-c95-20260628 MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 Scripts/run_stt_installed_small_prewarm_beta_plan.sh`
    passed with `failures=[]`, `tap_to_progress_elapsed_sec=0.032`,
    `whisper_progressive_live_snapshot_elapsed_sec_min=0.517`,
    `whisper_progressive_one_line_violation_count_max=0`, and
    `matching_whisper_progressive_live_editable_record_count=1`.
- **남은 후속**: cancellation/failure 시 live generated row를 자동 제거할지 여부는
  draft 보존 UX 정책과 충돌 가능성이 있어 별도 decision item으로 둡니다.

---

## 🔍 139. Taption Antigravity 최신 통신 Probe 및 Post-C94 후속 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity의 `taption` 폴더 최신 채팅 기준으로
  잼민이 통신을 다시 확인하고, post-C94 다음 구현 후보를 좁히는 support packet을
  발급했습니다.
- **통신 확인**:
  - `git status --short --branch` 기준 워크트리는 `## main...origin/main`로
    clean이었습니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `resolution_reason=recent_root`로 확인됐습니다.
  - `active_conversation_id`, `jammini_team_conversation_id`, and
    `worker_handoff_conversation_id`는 비어 있었습니다. 따라서 이번에도 chat ACK는
    참고용이며, 신뢰 기준은 root conversation dispatch + sentinel physical handoff
    파일입니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    결과 `handoff_file_visible=yes`, `handoff_marker_visible=yes`,
    `handoff_index_visible=no`로 확인됐습니다.
  - 물리 산출물:
    [docs/agent_communication/sentinel/handoffs/20260628-173658-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-173658-watchdog-handoff-probe.md)
- **덱스 판정**: 수정채택. 최신 Taption root conversation으로 dispatch와 물리 파일
  handoff는 정상 동작했습니다. 다만 이번 probe는 `handoff.md` index prepend가 자동으로
  반영되지 않아 덱스가 sentinel index를 직접 보정했습니다.
- **후속 위임**: 같은 conversation으로 `한결` 역할의
  `Taption post-C94 next STT/NLE/touch proof slice` packet을 발급했습니다. 요청
  산출물은
  `docs/agent_communication/sentinel/handoffs/review_taption_post_c94_next_slice_20260628.md`입니다.
- **회수 결과**: 잼민이가 해당 handoff를 제출했고, post-C94 다음 후보로
  `STT Start 즉시 progress/live subtitle proof`를 추천했습니다. 추천 owner는
  `WhisperRecognitionSkeleton.swift`,
  `ContentViewModel+WhisperProgressiveRecognition.swift`, and
  `TaptionUITests.swift`입니다. 실패 가설은 WhisperKit window/stride 제약,
  prewarm 자원 점유로 인한 MainActor/터치 hitch, sandbox fixture 경로 오진입니다.
- **덱스 판정**: 수정채택. STT Start 즉시 progress/live subtitle proof를 다음
  가장 작은 slice 후보로 채택합니다. 다만 handoff의 예시 테스트명
  `testWhisperProgressiveWindowPlan`은 현재 repo에서 그대로 검색되지 않으므로,
  실제 검증은 기존
  `WhisperRecognitionSkeletonTests.progressivePlanSplitsWindowsAndKeepsEditorInteractive`,
  `adaptiveWindowPublishesFastFirstWindowForShortHighTierMedia`, and
  `ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh` 계열 proof로 다시
  고정해야 합니다.

---

## 🔍 138. Compact Touch Drag Summary Detail Gate 구현 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 워크트리와 잼민이 라우팅을
  재확인한 뒤, Procreate-class touch debugging을 위한 compact
  `input_touch_trackpad_drag_summary` detail gate를 구현했습니다. 목표는 per-move
  로그를 늘리지 않고 한 줄 summary로 touch intent-lock, move-to-visual, sample,
  model-commit, snap/render/publish fields를 검증하는 것입니다.
- **회수 결과**:
  - Pascal: producer owner는 `TimelineTrackpadTouchSurface.swift`의
    `TimelineTrackpadDragSummaryDiagnostic`이며, 가장 작은 추가 field는
    `gesture_intent_lock_ms`라고 확인했습니다. per-move I/O나 배열/정렬 추가는
    hot-path risk로 보류했습니다.
  - Einstein: analyzer는 이미 compact fields 대부분을 optional summary로 읽고
    있으며, 새 hard gate는 `--require-touch-drag-summary-evidence`에 섞지 말고
    opt-in flag로 둬야 한다고 확인했습니다.
  - Hume: focused simulator proof는
    `TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease` +
    analyzer paired logs이며, connected-iPad proof는 runtime responsiveness claim을
    할 때 별도로 필요하다고 확인했습니다.
  - Jammini/Seryn:
    [docs/agent_communication/sentinel/handoffs/review_taption_touch_drag_summary_c94_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_touch_drag_summary_c94_20260628.md)
    를 회수했습니다. Summary-once 방향과 hot-path I/O 금지 원칙은 채택했습니다.
    다만 제안 field 이름 `drag_duration_ms` / `move_count`는 현재 repo 계약의
    `touch_down_elapsed_ms` / `touch_move_event_count`와 달라 그대로 채택하지
    않았습니다.
- **적용 결과**:
  - `TimelineTrackpadTouchSurface.swift` summary producer가 first non-pending mode
    lock 시점에 `gesture_intent_lock_ms`를 scalar로 기록하고, drag end에 기존
    `input_touch_trackpad_drag_summary` 한 줄로 emit합니다.
  - `analyze_device_timeline_log.py`에 opt-in
    `--require-touch-drag-summary-detail-fields` /
    `--require-compact-touch-drag-summary-fields`를 추가했습니다. 이 gate는 old logs
    기본 호환은 유지하면서, 요청 시 compact summary detail fields 누락을 실패로
    만듭니다.
- **검증**:
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    (`40` tests passed)
  - focused Swift unit:
    `TaptionTests/TimelineTrackpadGesturePolicyTests/touchDragSummaryFieldsStayCompactAndSessionMarked`
  - focused simulator UITest:
    `TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease`
    (첫 시도는 simulator runner Busy preflight로 실패, 순차 재시도 통과)
  - paired-log analyzer:
    `--require-touch-latency-evidence --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --max-touch-first-preview-p95-ms 8.3 --max-touch-mode-lock-p95-ms 8.3`
    결과 `failures=[]`, required detail fields present,
    `gesture_intent_lock_p95_ms=4.701`,
    `touch_down_to_first_preview_p95_ms=5.663`, and
    `touch_move_to_visual_p95_ms=2.744`.
- **남은 후속**: 이 patch는 diagnostics/proof infrastructure입니다. connected-iPad
  runtime touch responsiveness, dense NLE CPU p95, and Procreate-class feel
  개선 claim은 별도 기기 proof가 필요합니다.

---

## 🔍 137. Timeline Navigation Selection Publish Guard 구현 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 워크트리와 잼민이 라우팅을
  재확인하고, touch/NLE publish-pressure의 다음 최소 slice로
  `syncTimelineNavigationSelection(...)` same-ID no-op guard를 구현했습니다.
- **회수 결과**:
  - Fermat: `timelineSubtitles`는 silence/gap row ID를 포함할 수 있으므로 gap은
    단순 `nil`이 아니라 row ID transition일 수 있고,
    `selectedSubtitleID.didSet`은 selected-subtitle loop playback active 상태에서
    loop range를 refresh하는 side effect가 있다고 확인했습니다.
  - Faraday: 테스트는 `ContentViewModelTests+Edit.swift`의 timeline navigation
    cluster 근처에 두고, `$selectedSubtitleID.dropFirst().sink` +
    `withExtendedLifetime` 패턴을 쓰는 것이 가장 좁다고 확인했습니다.
  - Mill: 이 slice는 connected-iPad install/launch가 필수인 runtime proof가 아니라
    focused unit/build proof로 충분하며, device proof는 touch latency 개선 claim을
    할 때 별도 수집해야 한다고 확인했습니다.
  - Jammini/Seryn:
    [docs/agent_communication/sentinel/handoffs/review_taption_selection_noop_guard_impl_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_selection_noop_guard_impl_20260628.md)
    를 회수했습니다. Optional same-ID guard의 transition safety는 채택했습니다. 다만
    `timelineDragSession == nil` guard가 "필수"라는 제안은 이번 slice에서 보류했고,
    existing drag/focus 계약을 바꾸지 않는 좁은 same-ID publish guard만 적용했습니다.
- **적용 결과**:
  - `ContentViewModel+Playback.swift`의
    `syncTimelineNavigationSelection(targetFrame:allowEdgeFallback:)`가 focused row ID를
    먼저 계산하고, 기존 `selectedSubtitleID`와 같으면 재할당하지 않습니다.
  - selected-subtitle loop playback이 active일 때는 같은 ID라도 기존 `didSet` side
    effect를 유지해 `selectedSubtitleLoopTimeRange`가 최신 segment timing으로
    refresh됩니다.
- **검증**:
  - focused simulator tests:
    `timelineNavigationSelectionDoesNotRepublishSameFocusedSubtitle`,
    `timelineNavigationSelectionPublishesOnceWhenFocusedSubtitleChanges`,
    `timelineNavigationSelectionRefreshesLoopRangeForSameFocusedSubtitle`,
    `playbackTickDoesNotRepublishUnchangedPlayheadSnapState`, and
    `timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`.
  - `git diff --check`
  - generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- **남은 후속**: 이 patch는 same-ID selection publish pressure 감소만 증명합니다.
  Procreate-class touch latency나 connected-iPad runtime 성능 개선 claim은 별도
  app-container/input-log proof가 필요합니다.

---

## 🔍 136. Connected-iPad XCUI Handoff 회수 및 통신 재확인 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity `taption` 최신 채팅/폴더 맥락을 기준으로
  active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 라우팅을 다시 확인했습니다.
  `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
  결과 `active_conversation_id`와 `canonical_conversation_id`가 모두 같은 root
  conversation으로 맞았고, `worker_handoff_conversation_id`는 여전히 비어
  있었습니다. 따라서 이번에도 chat ACK가 아니라
  `docs/agent_communication/sentinel/handoffs/*.md` 물리 handoff 파일을 source of
  truth로 사용합니다.
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_connected_ipad_xcui_stt_touch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_connected_ipad_xcui_stt_touch_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_connected_ipad_same_launch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_connected_ipad_same_launch_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_physical_xcui_fixture_staging_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_physical_xcui_fixture_staging_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_physical_ipad_fixture_staging_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_physical_ipad_fixture_staging_20260628.md)
- **덱스 판정**: 수정채택. physical iPad에서
  `AISS_PRELOAD_VIDEO_PATH` / `AISS_PRELOAD_SRT_PATH`가 Mac host 절대경로라 app
  sandbox에서 접근 불가하다는 지적과 `AISS_AUTOMATION_LOG_PATH` /
  `AISS_INTERACTION_LOG_PATH`도 Mac host 경로로 주입되어 physical iPad 앱 프로세스가
  직접 쓸 수 없다는 지적을 채택했습니다. real XCUI drag는
  `XCUIApplication().launch()` 안에서 수행해야 하므로 `devicectl` launch proof와
  섞으면 안 된다는 지적, 긴 press/drag와 event-specific wait로 overlap margin을
  확보해야 한다는 지적도 채택했습니다. 다만 handoff의
  `pull_device_diagnostics.py` / `pull_device_diagnostics.sh`, `copy-to`, direct
  `/var/mobile/Containers/...` 경로 예시는 현재 repo의 실제 명령/경로와 다르므로
  폐기합니다. 실제 수집/복사 기준은
  `ios/Scripts/collect_device_automation_log.sh`와
  `ios/Scripts/run_beta_device_test.sh`의 `xcrun devicectl device copy to/from
  --domain-type appDataContainer --domain-identifier com.taption.app` +
  `Documents/test` staging/copy path입니다.
- **Chronicle 보조 확인**: recorder는 실행 중이었고 최신 프레임에는 Antigravity
  프로젝트 목록의 Taption 계열 맥락이 보였습니다. 다만 프레임은 2026-06-28
  15:46 KST 화면으로 현재 확인 시각보다 낡아 live proof로 쓰지 않았습니다. 최종
  통신 판정은 repo-local watchdog status와 sentinel handoff 파일 기준입니다.
- **보조 에이전트 회수**:
  - Dalton: 현재 `testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`는 Mac-local
    fixture/log override 때문에 physical iPad compatible이 아니며, 별도
    `launchAppWithDeviceStagedFixture` 계열 helper와 post-run app-container log pull이
    필요하다고 확인했습니다.
  - Nash: 기존 connected-iPad XCUITest timeout 로그의 핵심은
    `Timed out while enabling automation mode`이며, physical retry는 build-for-testing
    / test-without-building로 한 번만 분리 재시도하고 또 runner timeout이면 중단해야
    한다고 확인했습니다.
  - Nietzsche: 다음 smallest P0 touch slice 후보로
    `syncTimelineNavigationSelection(...)` same-ID no-op guard를 제안했습니다.
    Dex는 이를 즉시 구현하지 않고 잼민이 review/support로 다시 위임했습니다.
  - Jammini/Hangyeol:
    [docs/agent_communication/sentinel/handoffs/review_taption_selection_noop_guard_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_selection_noop_guard_20260628.md)
    와
    [docs/agent_communication/sentinel/handoffs/review_taption_sync_timeline_selection_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_sync_timeline_selection_20260628.md)
    를 회수했습니다. same-ID `selectedSubtitleID` 재할당 no-op guard를 다음 최소
    touch publish-pressure slice 후보로 보는 방향은 채택했습니다. 다만
    voice-script/focus side effect가 "전혀 없다"는 단정, `average_latency_ms` 중심 proof
    wording, and `timelineDragSession == nil`/history-hash guard 제안은 그대로
    채택하지 않고, Dex가 실제 owner 코드와 테스트에서 side effect를 먼저 확인해야
    합니다.
- **후속 위임**: 같은 Taption root conversation에 `서린` 역할로
  `Taption physical iPad XCUI fixture staging proof` support slice를 발급했습니다.
  요청 산출물은
  `docs/agent_communication/sentinel/handoffs/review_taption_physical_xcui_fixture_staging_20260628.md`
  입니다. 범위는 UI Test target bundle resource 방식과 `Documents/test`
  devicectl staging 방식 중 현재 repo에서 최소 변경 경로를 고르고, 기존 simulator
  same-launch proof를 깨지 않는 false-confidence 없는 connected-iPad proof checklist를
  제안하는 것입니다.
- **추가 위임**: 같은 Taption root conversation에 `한결` 역할로
  `Taption next P0 touch publish-pressure slice review`를 발급했고 위 handoff로
  회수했습니다. 다음 Dex 구현 후보는
  `ContentViewModel+Playback.swift`의 `syncTimelineNavigationSelection(...)` 같은-ID
  assignment guard와 focused unit proof입니다.

---

## 🔍 135. Same-Launch STT Prewarm/Real-Touch XCUI Proof 구현 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 워크트리와 잼민이 라우팅을
  재확인하고, `TaptionUITests`에서 `stt_installed_small_prewarm` beta plan과
  real `trackpad.timeline` drag를 같은 `XCUIApplication` launch 안에서 수행하는
  proof path를 구현했습니다.
- **회수 결과**:
  - 보조 에이전트 Ohm/Pascal/Carver는 `TAPTION_BETA_DEVICE_TEST=1` 없이는 beta
    runner가 기동하지 않는 점, `latest.jsonl` event-specific waiter가 필요하다는
    점, focused simulator destination은
    `platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402`가 가장 안전하다는
    점을 확인했습니다.
  - 잼민이 handoff
    [docs/agent_communication/sentinel/handoffs/review_taption_same_launch_stt_touch_xcui_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_same_launch_stt_touch_xcui_20260628.md)
    는 same-launch XCUI 방향과 긴 press/drag로 overlap을 확보해야 한다는 지적은
    채택했습니다. 다만 `uptime`, `drag_duration_ms`, placeholder test name
    `testPrewarmTouchOverlapIntegrity`, and `devicectl` runner로 device real-touch를
    대체하는 제안은 현재 repo의 실제 필드/경로와 달라 폐기했습니다.
- **적용 결과**:
  - `BetaDeviceTestRunner.swift`에 opt-in
    `TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS`를 추가했습니다. 기본값은
    0이라 기존 device runner 동작은 변하지 않고, UITest에서만 prewarm 시작 직전
    짧은 delay marker를 만들어 실제 touch window가 prewarm window와 겹치게 합니다.
  - `TaptionUITests.swift`에 event-specific diagnostics waiter,
    current-session overlap calculator, and
    `testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`를 추가했습니다.
- **검증**:
  - focused simulator XCUITest:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet`
  - external analyzer:
    `python3 ios/Scripts/analyze_device_timeline_log.py --latest <latest.jsonl> --input <input.jsonl> --require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --require-stt-prewarm-touch-overlap --min-stt-prewarm-touch-overlap-ms 1`
  - result: `failures=[]`, `stt_prewarm_touch_overlap_count=2`,
    `stt_prewarm_touch_overlap_max_ms=17.0`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=6.917`, and
    `input_touch_trackpad_first_mode_lock_p95_ms=5.471`.
- **남은 후속**: connected-iPad XCUITest proof는 아직 열려 있습니다. 앱 설치/실행
  proof와 실제 iPad XCUI runner proof를 섞지 말고, runner startup timeout 이력을
  별도 리스크로 유지합니다.

---

## 🔍 134. STT Prewarm/Real-Touch Overlap Analyzer Gate 구현 및 3-agent 회수 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 워크트리와 잼민이 라우팅을
  재확인한 뒤, 3개 보조 에이전트에 분석기/UITest/실기기 proof 수집 경로를 분리해
  맡겼습니다. 잼민이에는 이미 발급한
  `Taption STT prewarm real-touch XCUI overlap proof` handoff를 유지했고,
  `review_taption_stt_prewarm_xcui_overlap_20260628.md`는 아직 회수 전입니다.
- **회수 결과**:
  - Descartes: `analyze_device_timeline_log.py`에 STT prewarm window와
    current-session drag summary window overlap gate를 추가하되, 실제 로그 필드인
    `whisper_menu_model_recognition_prepare_completed`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`,
    `recognition_prepare_wait_elapsed_sec`, `input_kind=touch`, and
    `touch_down_elapsed_ms`를 써야 한다고 확인했습니다.
  - Faraday: 기존 `TaptionUITests.swift`에는 `stt_installed_small_prewarm`과
    `trackpad.timeline` real drag를 같은 app launch에서 수행하는 테스트가 없고,
    `run_stt_installed_small_prewarm_beta_plan.sh`는 `devicectl` launch라 XCUI
    launch와 겹칠 수 없다고 확인했습니다.
  - Darwin: 기존 connected-device shell path와 collector 명령은 latest/input
    로그를 모을 수 있지만, real touch proof는 `TaptionUITests`의
    `press(forDuration:thenDragTo:)` 또는 수동 터치 뒤 collector가 필요하다고
    확인했습니다.
- **덱스 판정**: 채택/수정채택. analyzer에
  `--require-stt-prewarm-touch-overlap` /
  `--require-stt-prewarm-touch-drag-overlap` opt-in gate를 추가했습니다. 이 gate는
  lifecycle `whisper_menu_model_prewarm_started/completed`와 recognition prepare
  proof window를 모두 지원하고, current-session
  `input_touch_trackpad_drag_summary`의 `touch_down_elapsed_ms` window와 교집합을
  계산합니다. `input_kind`는 `touch`/`multi_touch`만 인정하므로 direct-prepare,
  non-touch/synthetic drag, stale/session-mismatched records가 proof로 섞이지
  않습니다.
- **검증**:
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
  - 결과: 39 tests passed.
- **남은 후속**: 실제 same-launch proof는 아직 열려 있습니다. 다음 구현은
  `TaptionUITests.swift`에서 `launchAppWithLocalFixture(extraEnvironment:)`에
  `TAPTION_BETA_DEVICE_TEST_PLAN=stt_installed_small_prewarm` 환경을 넣고,
  같은 `XCUIApplication` session에서 `trackpad.timeline`
  `press(forDuration:thenDragTo:)`를 수행한 뒤 새 analyzer gate로 paired
  latest/input logs를 검증하는 것입니다.

---

## 🔍 133. Taption Antigravity 통신 확인 및 Prewarm/Real-Touch 후속 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity `taption` 최신 채팅/폴더 맥락을 기준으로
  잼민이 통신을 다시 확인했습니다. watchdog status에서
  `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`가 유지됐고,
  `worker_handoff_conversation_id`는 비어 있었습니다. 따라서 현재 운영 기준은
  root conversation + `docs/agent_communication/sentinel/handoffs/*.md` 물리 파일
  handoff입니다.
- **통신 확인**:
  - Chronicle 화면 확인은 recorder가 살아 있었지만 최신 프레임이 2026-06-28
    15:46 KST 기준으로 약간 낡아 있어 현재 채팅 source of truth로 쓰지
    않았습니다. 화면에는 Antigravity/Codex 프로젝트 목록과 Taption 계열 작업
    맥락이 보였지만, 최종 판정은 repo-local handoff 파일 기준으로 했습니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058 --timeout-seconds 45`
    결과, probe 파일과 `DEX_REVIEW_READY` marker는 확인됐습니다. terminal 출력은
    index visibility가 늦게 잡혀 `handoff_index_visible=no`를 반환했지만, sentinel
    index는 이후 probe pointer를 포함하도록 정상화했습니다.
  - 물리 산출물:
    [docs/agent_communication/sentinel/handoffs/20260628-162053-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-162053-watchdog-handoff-probe.md)
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_drag_overlap_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_drag_overlap_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_combined_prewarm_touch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_combined_prewarm_touch_20260628.md)
- **덱스 판정**: 수정채택/부분폐기. `whisper_menu_model_prewarm_started`
  / `whisper_menu_model_prewarm_completed`와 current-session
  `input_touch_trackpad_drag_summary`의 시간 윈도우 overlap을 analyzer에서 수학적으로
  검증해야 한다는 false-confidence 지적은 채택했습니다. 다만 handoff의
  `TEST_PLAN=prewarm-with-drag`, 존재하지 않는
  `testWhisperModelPrewarmConcurrency`, 현재 필드가 아닌
  `average_latency_ms/max_latency_ms/drag_duration_ms` 제안은 폐기했습니다. 실제
  drag summary duration 근거는 `touch_down_elapsed_ms`이며, latency gate는 현재
  analyzer의 `--require-touch-drag-summary-evidence`,
  `--max-touch-first-preview-p95-ms`, `--max-touch-mode-lock-p95-ms` 계열을 기준으로
  이어가야 합니다.
- **추가 확인**: 보조 에이전트 Raman의 read-only owner path 확인 결과, 앱 내부
  beta runner가 `input_touch_trackpad_drag_summary`를 합성 emit하는 방식은 hit-testing,
  gesture arbitration, coalesced/predicted touches를 우회하므로 proof로 쓰지 않습니다.
  실제 터치 증거는 `TaptionUITests`의 `trackpad.timeline`
  `press(forDuration:thenDragTo:)` 또는 수동 터치 경로만 채택합니다.
- **후속 위임**: 같은 Taption root conversation에 `한결` 역할로
  `Taption STT prewarm real-touch XCUI overlap proof` support slice를 발급했습니다.
  요청 산출물은
  `docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_xcui_overlap_20260628.md`
  이며, 회수 대기 중입니다.

---

## 🔍 132. STT Prewarm Heartbeat Gate 및 Touch-Overlap 후속 분리 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 잼민이와 3개 보조
  에이전트에 STT prewarm 중 UI/touch responsiveness proof slice를 나눠
  위임했습니다. Copernicus는 accepted English STT fixture가 아직 없다고
  확인했고, Pauli/Chandrasekhar는 prewarm proof와 touch drag proof가 아직
  같은 run에서 겹치지 않는다고 정리했습니다.
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_touch_latency_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_touch_latency_20260628.md)
- **덱스 판정**: 수정채택/부분폐기. prewarm lifecycle와 touch responsiveness를
  같은 증거면으로 묶어야 한다는 방향, MainActor stall 계량 필요성, English
  fixture 부재 판정은 채택했습니다. handoff 안의 `TEST_PLAN=prewarm-with-drag`,
  `testWhisperModelPrewarmConcurrency`, `average_latency_ms/max_latency_ms` 같은
  현재 repo에 없는 명령/필드 제안은 폐기하고, 실제 owner인
  `stt_installed_small_prewarm` beta plan과 `analyze_beta_device_test.py`에
  먼저 lightweight heartbeat gate를 추가했습니다.
- **적용 결과**:
  - `BetaDeviceTestRunner.swift`가 prewarm task가 살아 있는 동안
    `stt_installed_small_prewarm_ui_responsiveness` assertion을 기록합니다.
  - `analyze_beta_device_test.py`가
    `--require-whisper-menu-prewarm-ui-responsiveness`,
    `--max-whisper-menu-prewarm-heartbeat-p95-ms`, and
    `--max-whisper-menu-prewarm-heartbeat-max-ms`를 지원합니다.
  - `run_stt_installed_small_prewarm_beta_plan.sh`와 fallback
    `run_beta_device_test.sh`의 기본 gate가 heartbeat p95/max 증거를 요구합니다.
- **검증**:
  - `python3 -m unittest Scripts/test_analyze_beta_device_test.py`
  - generic iOS build
  - connected iPad proof
    `ios/Reports/BetaDeviceTest/stt-prewarm-heartbeat-current-20260628T1609Z/`:
    analyzer `failures=[]`, `assertion_count=7`,
    `matching_whisper_menu_prewarm_ui_responsiveness_record_count=1`,
    `main_actor_heartbeat_p95_ms_max=17.308`,
    `main_actor_heartbeat_max_ms_max=17.352`.
- **남은 후속**: final touch-performance gate는 아직 닫지 않았습니다. 다음
  slice는 prewarm lifecycle과 current-session `input_touch_trackpad_drag_summary`
  를 같은 report에서 겹치게 만드는 combined runner/plan입니다.

---

## 🔍 131. STT First-Visible Latency Handoff 및 통신 Probe 확인 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity `taption` 최신 채팅 기준으로 잼민이
  통신을 다시 확인했습니다. watchdog status에서
  `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`가 유지됐고,
  `worker_handoff_conversation_id`는 비어 있었습니다. 따라서 이번에도 chat
  ACK가 아니라 `docs/agent_communication/sentinel/handoffs/*.md` 물리 파일을
  source of truth로 채택했습니다.
- **통신 확인**:
  - watchdog status: `resolution_reason=recent_root`,
    `conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`.
  - handoff probe:
    [docs/agent_communication/sentinel/handoffs/20260628-154910-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-154910-watchdog-handoff-probe.md)
    reported `STATUS=OK`, `PROBE_ID=20260628-154910`,
    `handoff_file_visible=yes`, `handoff_marker_visible=yes`, and
    `handoff_index_visible=yes`.
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_first_visible_latency_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_first_visible_latency_20260628.md)
- **덱스 판정**: 수정채택. 첫 visible draft가 느리다는 문제 제기와 window
  duration audit는 참고했지만, 최신 iPad proof 기준 주된 cold-start 지연은
  adaptive window 자체가 아니라 model download/prepare 구간이 timer 안에
  들어온 영향으로 판정했습니다. analyzer target도 handoff의
  `analyze_device_timeline_log.py`가 아니라
  `ios/Scripts/analyze_whisper_progressive_proof.py`로 바로잡았습니다.
- **적용 결과**: progressive proof runner는 기본적으로 model prepare를 timer
  밖에서 끝낸 뒤 첫 visible draft latency를 측정하고,
  `PREWARM_BEFORE_TIMER=0`으로 cold latency도 따로 재현할 수 있게 했습니다.
  analyzer는 `first_visible_draft_latency_sec`와
  `recognition_first_visible_draft_latency_sec`의 최대값을 hard-gate합니다.
- **검증**:
  - analyzer unit test 통과:
    `python3 -m unittest Scripts/test_analyze_whisper_progressive_proof.py`
  - generic iOS build 통과.
  - old Korean cold proof는 새 gate에서 `first_visible_draft_latency_sec=30.06`
    때문에 의도대로 실패했습니다.
  - connected iPad warm proof
    `stt-first-visible-warm-ko-20260628T064313Z`는
    `first_visible_draft_latency_sec=0.350`,
    `recognition_first_visible_draft_latency_sec=0.350`,
    `progressive_update_count=2`, `one_line_violation_count=0`로 통과했습니다.
  - connected iPad menu prewarm/start proof
    `stt-menu-prewarm-start-current-20260628T064442Z`는 Start 직후
    `progress_fraction=0.08`, `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`로 통과했습니다.
- **후속 위임 및 회수**: 같은 Taption conversation에 `서린` 역할로 English STT
  fixture/proof readiness, cold-prewarm UX wording, and release-gate
  false-confidence audit를 추가 발급했고 두 handoff가 회수됐습니다.
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_english_fixture_prewarm_gate_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_english_fixture_prewarm_gate_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_readiness_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_prewarm_readiness_20260628.md)
- **후속 덱스 판정**: 수정채택/부분폐기. 영어 Taption-owned fixture 부재,
  cold latency와 warm latency를 분리해 표기해야 한다는 리스크, prewarm 중
  touch/frame latency를 별도 계량해야 한다는 지적은 채택했습니다. 이미 존재하는
  warm iPad proof를 누락으로 본 주장, `analyze_device_timeline_log.py`에
  first-visible gate를 넣으라는 제안, 존재 여부가 확인되지 않은 simulator test나
  `run_beta_device_test.sh TEST_PLAN=prewarm-stt` 명령은 이번 closeout 기준에서
  폐기하고 실제 owner는 `run_whisper_progressive_device_proof.sh`와
  `analyze_whisper_progressive_proof.py`로 고정했습니다.

---

## 🔍 130. L-Handle Topmost Hit-Test Guard 및 잼민이 후속 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity `taption` 최신 채팅 기준으로 잼민이
  통신을 재확인했습니다. `canonical_conversation_id`와
  `active_conversation_id`가 모두 `c5922db1-bee7-4d52-a83e-96320d0d5058`로
  일치했고, chat worker ACK는 비어 있었지만 물리 handoff 파일이 갱신되어
  파일 handoff를 source of truth로 채택했습니다.
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_video_l_handle_touch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_video_l_handle_touch_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_l_handle_hit_test_guard_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_l_handle_hit_test_guard_20260628.md)
- **덱스 판정**: 수정채택. 첫 handoff의 `FrontmostLHandleHitView` /
  window-level pan 구조 감사와 popup/modal hijack 위험 지적은 채택했고,
  edit-mode window pan 시작 전에 `window.hitTest` 소유권을 확인하는 guard로
  반영했습니다. 두 번째 handoff의 guard 방향 검토는 채택했지만,
  placeholder proof command와 일부 부정확한 proof wording은 폐기하고 실제
  Taption 검증 명령/산출물 기준으로 문서화했습니다.
- **적용 결과**: `handle.video.bottom_left_resize` window pan은 같은 좌표가
  L-handle hit view 또는 그 하위 view의 소유일 때만 시작합니다. 팝업/모달이
  같은 좌표를 덮으면 gesture가 시작되지 않고
  `editor_layout_l_handle_window_gesture_rejected`로 최소 로그를 남길 수 있게
  했습니다.
- **검증**:
  - `git diff --check`
  - `python3 -m unittest discover ios/Scripts -p 'test_run_changed_feature_device_validation.py'`
  - focused simulator layout tests:
    `TaptionTests/EditorFrameLayoutTests`,
    `TaptionTests/EditorWidgetLayoutTests`
  - focused simulator UI tests:
    `testLHandleNormalActualDragAndNoStealProof`,
    `testLHandleLandscapeEditingActualDragAndNoStealProof`
  - generic iOS build
  - connected iPad changed-feature run
    `current-l-handle-hit-test-guard-device-20260628T062623Z`:
    `basic_features` and `editor_workflow` both completed with
    `assertion_failure_count=0`.
- **후속 위임**: 같은 Taption conversation에 `서린` 역할로 hit-test guard
  follow-up review를 발급했습니다. 앞으로도 route/plan, beta model assertion,
  literal coordinate topmost drag proof를 분리해서 회수합니다.

---

## 🔍 129. C11 Full-Replacement STT Drag Guard 구현 및 Handoff 판정 (2026-06-28)
- **내용**: `applySpeechAutoCaptionSegments(_:sourceLabel:)` full-replacement
  STT path가 active drag edit을 덮을 수 있는지 서브에이전트 3명과 잼민이에게
  나누어 확인시켰고, C11 guard를 구현했습니다.
- **회수 결과**:
  - Gauss는 `applySpeechAutoCaptionSegments(_:sourceLabel:)`가
    `timelineDragSession`을 확인하지 않고 `subtitles`를 full-replace한다고
    확인했습니다.
  - Carver는 C10 progressive guard tests 옆에 full-replacement defer/finish/cancel
    tests를 추가하는 것이 최소 proof라고 판정했습니다.
  - Hypatia는 first code closeout에는 focused `ContentViewModelTests`와 generic
    iOS build가 충분하며, plain connected-iPad install/log는 이 race를 직접
    증명하지 않는다고 정리했습니다.
  - 잼민이 handoff:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_c11_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_c11_20260628.md)
- **덱스 판정**: 수정채택. guard 방향은 채택했고, 존재하지 않는
  `testFullReplacementSTTDeferredDuringDrag`, `dense-nle-snap` device proof,
  `/tmp/taption-automation-logs/latest.jsonl`, placeholder analyzer flag 제안은
  현재 repo owner 명령이 아니므로 폐기했습니다.
- **적용 결과**: `pendingSpeechAutoCaptionReplacement` latest-only defer를
  추가했습니다. Drag finish는 just-committed edit을 보호한 뒤 pending replacement
  rows를 적용하고, drag cancel은 committed edit이 없으므로 latest replacement를
  적용합니다. Focused simulator tests와 generic iOS build가 통과했습니다.

---

## 🔍 128. C10/C92 후속 Handoff 회수 및 Full-Replacement STT Guard 후보 (2026-06-28)
- **내용**: C92 proof 완료 후 같은 root conversation에 `한결` 역할로
  `applySpeechAutoCaptionSegments(...)` full-replacement STT overwrite risk와
  C92 connected-iPad real-touch proof 수합 경로를 읽기 전용으로 재위임했습니다.
- **회수 결과**:
  - [docs/agent_communication/sentinel/handoffs/review_taption_c10_c92_stt_touch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c10_c92_stt_touch_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_followup_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_followup_20260628.md)
- **덱스 판정**:
  - `review_taption_c10_c92_stt_touch_20260628.md`는 보류/부분 폐기입니다.
    `incomingASRQueue`와 정적 `/latest.jsonl` 직접 생성 설명은 현재 Dex 구현과
    다르고, placeholder analyzer flag도 폐기했습니다.
  - `review_taption_stt_drag_guard_followup_20260628.md`는 수정채택입니다.
    `applySpeechAutoCaptionSegments(_:sourceLabel:)`가 `timelineDragSession`을
    확인하지 않는다는 위험 지적은 다음 STT guard slice로 채택했습니다.
- **남은 후속**: 다음 구현 후보는 full-replacement STT path가 active drag edit을
  덮지 않도록 progressive snapshot guard와 같은 latest-only defer/flush 정책을
  좁게 적용하는 것입니다. 실제 iPad C92 proof는
  `collect_device_automation_log.sh`와 실제 analyzer flags 기준으로만 수집합니다.

---

## 🔍 127. C92 Touch Drag Summary Proof 및 잼민이 Handoff 판정 (2026-06-28)
- **내용**: active Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058` 기준으로 잼민이 통신을 다시 확인한
  뒤, C92 touch drag-summary proof logging support task를 `서린` 역할로
  추가 발급했습니다.
- **통신 확인**:
  - watchdog status는 `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `resolution_reason=recent_root`였습니다.
  - `worker_handoff_conversation_id`는 비어 있어 이번에도 chat ACK가 아니라
    `docs/agent_communication/sentinel/handoffs/*.md` 물리 파일을 source of
    truth로 회수했습니다.
- **회수 결과**:
  - 새 handoff:
    [docs/agent_communication/sentinel/handoffs/review_taption_c92_drag_summary_proof_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c92_drag_summary_proof_20260628.md)
  - 잼민이는 UI-test diagnostics가 동적 UUID 하위 경로에 있어 proof 회수가
    불안정하다는 false-confidence risk를 지적했습니다.
  - 같은 handoff 안의 `--require-drag-summary-proof`,
    `--max-touch-latency-ms`, `--assert-no-per-move-logs` 제안은 현재 repo
    analyzer flag가 아니므로 폐기했습니다.
- **덱스 판정**: 수정채택. 로그 회수 false-confidence 지적은 채택했고, 실제
  analyzer owner는 `--require-touch-latency-evidence`,
  `--require-touch-drag-summary-evidence`,
  `--max-touch-first-preview-p95-ms`, `--max-touch-mode-lock-p95-ms`로 고정했습니다.
- **적용 결과**: UI-test diagnostics fallback을 repo-local
  `ios/Reports/Automation/UITests/...`로 바꾸고, forced playhead-movement
  lock이 첫 move까지 기다리지 않고 touch begin에서 playhead drag로 승격되게
  수정했습니다. Focused simulator UI test와 8.3ms analyzer gate가 통과했습니다.

---

## 🔍 126. STT Drag Guard 및 C92 Touch Proof 후보 분리 (2026-06-28)
- **내용**: active goal을 이어서 STT drag conflict guard, touch drag-summary
  proof command, NLE/touch next slice로 나누고 서브에이전트 3명을 새로
  발급했습니다. 잼민이에도 Taption 프로젝트명을 명시해 같은 범위의
  support audit을 보냈습니다.
- **회수 결과**:
  - STT explorer는 `applyWhisperProgressiveSnapshot(...)`가
    `timelineDragSession != nil` 중에도 `subtitles = merged`를 실행할 수
    있다고 확인했습니다.
  - Touch explorer는 실제 analyzer flag가
    `--require-touch-latency-evidence`,
    `--require-touch-drag-summary-evidence`,
    `--max-touch-first-preview-p95-ms`,
    `--max-touch-mode-lock-p95-ms`임을 확인했고, placeholder flag
    `--require-drag-summary-proof`, `--max-touch-latency-ms`,
    `--assert-no-per-move-logs`는 폐기해야 한다고 판정했습니다.
  - NLE/touch explorer는 C91 이후 다음 가장 작은 slice가 C92
    current-session touch-drag proof gate라고 판정했습니다.
  - 잼민이 handoff:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_next_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_drag_guard_next_20260628.md)
- **덱스 판정**: 수정채택. 잼민이의 queue 설계는 unbounded
  `incomingASRQueue` 대신 latest snapshot only로 줄였고, C92 touch latency
  proof는 이번 STT guard 커밋과 분리했습니다.
- **적용 결과**: C10 drag guard를 구현했습니다.
  `applyWhisperProgressiveSnapshot(...)`은 active drag 중 자막을 즉시
  교체하지 않고 최신 packet만 보류하며, boundary/segment/selection drag 종료
  뒤 flush합니다. Focused simulator tests가 defer/finish/cancel 경로를
  통과했습니다.
- **남은 후속**: C92는 touch drag-summary current-session proof gate입니다.
  실제 flag는 `--require-touch-drag-summary-evidence`입니다.

---

## 🔍 125. Taption 최신 Antigravity 통신 확인 및 NLE C91 Proof 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity의 `taption` 폴더 최신 채팅 기준으로
  잼민이 통신 상태를 다시 확인하고, NLE C91 boundary recomputation summary
  patch proof checklist를 새 support task로 위임했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    기준 `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `resolution_reason=recent_root`입니다.
  - `worker_handoff_conversation_id`는 계속 비어 있습니다. 따라서 이번에도
    root conversation chat ACK가 아니라
    `docs/agent_communication/sentinel/handoffs/*.md` 물리 handoff 파일을
    source of truth로 사용했습니다.
- **회수 결과**:
  - 14:00 latest handoff 두 건을 회수했습니다:
    [docs/agent_communication/sentinel/handoffs/review_taption_nle_adjustment_summary_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_nle_adjustment_summary_20260628.md),
    [docs/agent_communication/sentinel/handoffs/review_nle_boundary_recomputation_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_nle_boundary_recomputation_20260628.md)
  - 새 support task 결과로
    [docs/agent_communication/sentinel/handoffs/review_taption_nle_recomputation_summary_patch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_nle_recomputation_summary_patch_20260628.md)
    가 도착했습니다.
  - 후속 touch/STT conflict audit handoff도 도착했습니다:
    [docs/agent_communication/sentinel/handoffs/review_taption_touch_stt_drag_conflict_next_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_touch_stt_drag_conflict_next_20260628.md)
- **덱스 판정**: 수정채택. 잼민이가 제안한 일부 placeholder 명령
  (`dense-nle-snap`, `--require-boundary-recomputation-proof`)은 현재 repo
  스크립트와 이름이 맞지 않아 그대로 채택하지 않았고, 실제 owner 경로인
  `TEST_PLAN=editor_workflow`, `--require-boundary-recomputation-summary-evidence`,
  `--max-boundary-recomputation-ms`로 변환했습니다.
- **적용 결과**: C91은 connected iPad
  `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/`
  proof에서 `nle_boundary_recomputation_summary_record_count=1`,
  `boundary_recomputation_max_ms=0.08570833597332239`, beta analyzer
  `failures=[]`, timeline analyzer `failures=[]`로 통과했습니다.
- **후속 위임**: 같은 root conversation에 `서린` 역할로
  `Taption touch real-drag proof and STT boundary-drag conflict audit`를 추가
  발급했고, handoff file delivery까지 회수했습니다. 해당 handoff의
  `--require-drag-summary-proof`, `--assert-no-per-move-logs` 같은 placeholder
  analyzer 이름은 그대로 채택하지 않고, 다음 덱스 검토에서 실제
  `analyze_device_timeline_log.py` 인자인
  `--require-touch-drag-summary-evidence` 기준으로 변환해야 합니다.

---

## 🔍 124. STT Exact Edit Hash Proof 및 NLE/Touch 후속 분할 (2026-06-28)
- **내용**: active goal을 다시 STT exact edit hash, NLE adjustment recomputation
  measurement, Touch drag-summary proof로 나누고, 서브에이전트 3명과 잼민이에게
  read-only support slice를 발급했습니다.
- **통신 확인**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    기준 `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `resolution_reason=recent_root`입니다.
  - `worker_handoff_conversation_id`는 비어 있으므로 이번에도 root conversation +
    물리 handoff 파일을 신뢰 기준으로 사용했습니다.
- **회수 결과**:
  - STT subagent는 raw text를 로그에 남기지 말고 edit 시점의 UTF-8 SHA-256 hash와
    이후 snapshot/completion의 current hash를 analyzer가 직접 비교해야 한다고 판정했습니다.
  - NLE subagent는 C90 이후 다음 최소 slice가 live cache patch가 아니라
    per-boundary-drag recomputation summary 계측이라고 판정했습니다.
  - Touch subagent는 production logging 추가보다 기존 XCUI/real-touch drag proof를
    `--require-touch-drag-summary-evidence`로 묶는 것이 다음 최소 proof라고 판정했습니다.
  - 잼민이 handoff:
    [docs/agent_communication/sentinel/handoffs/review_taption_stt_hash_nle_touch_followup_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_hash_nle_touch_followup_20260628.md)
- **덱스 판정**: 수정채택. 잼민이가 제안한 raw edited text logging은 privacy/log-minimization
  원칙상 채택하지 않고, `sha256_utf8` hash-only proof로 구현했습니다. Analyzer는 앱이
  기록한 boolean만 믿지 않고 `edited_segment_id`, `edited_text_hash`,
  `current_edited_text_hash`를 직접 비교합니다.
- **적용 결과**: 연결된 iPad에서
  `ios/Reports/WhisperProgressiveProof/stt-progressive-edit-hash-gate-20260628/`
  proof가 integrated analyzer `failures=[]`로 통과했습니다.
  `later_edited_text_hash_match_count=3`,
  `final_snapshot_edited_text_hash_matched=true`,
  `completed_edited_text_hash_matched=true`입니다.
- **남은 후속**: 다음 NLE slice는 boundary drag adjustment recomputation summary이고,
  다음 Touch proof는 current-session drag-summary evidence gate가 붙은 real-touch/XCUI
  proof입니다.

---

## 🔍 123. Taption 최신 Antigravity 통신 확인 및 다음 Proof Queue 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity의 `taption` 폴더 최신 채팅 기준으로 잼민이 통신을 다시 확인했습니다.
- **확인 결과**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    기준 `active_conversation_id`와 `canonical_conversation_id`가 모두
    `c5922db1-bee7-4d52-a83e-96320d0d5058`입니다.
  - `resolution_reason=active_root`이며, `worker_handoff_conversation_id`는 비어
    있습니다. 현재 운영 기준은 여전히 chat ACK가 아니라 root conversation + 물리
    handoff 파일입니다.
  - 최신 index는
    [docs/agent_communication/sentinel/handoffs/review_stt_progressive_edit_protection_gate_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_stt_progressive_edit_protection_gate_20260628.md)
    를 가리키며, 파일 첫 줄은 `DEX_REVIEW_READY`입니다.
- **회수 결과**: 잼민이는 Taption STT progressive edit-protection analyzer gate를 검토했고,
  `protected_row_count` 유지, active stream 중 edit event, later snapshot, final completion
  gate를 요구했습니다. 단, 현재 JSONL은 protected-row persistence는 증명하지만 정확한
  edited text 보존은 아직 직접 증명하지 못하므로 `edited_text_hash` 같은 후속 proof field가
  필요하다고 판정했습니다.
- **덱스 판정**: 수정채택. 현재 배치에서는 count/timing 기반 hard analyzer gate를 먼저
  적용하고, exact edited-text/hash proof는 다음 STT proof hardening slice로 유지합니다.
- **후속 위임**: 같은 conversation으로 `한결` 역할의
  `Taption STT/NLE/Touch next proof queue` packet을 새로 발급했습니다. 요청 산출물은
  `docs/agent_communication/sentinel/handoffs/review_taption_next_proof_queue_20260628.md`이며,
  범위는 read-only support packet으로 제한했습니다.
- **추가 회수 결과**: 잼민이가
  [docs/agent_communication/sentinel/handoffs/review_taption_next_proof_queue_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_next_proof_queue_20260628.md)
  를 제출했고, sentinel index도 해당 파일을 latest로 갱신했습니다. STT exact edited-text/hash
  proof, NLE adjustment-frame recomputation measurement, touch drag summary analyzer gate를
  다음 proof queue로 제안했습니다.
- **덱스 후속 판정**: 수정채택. 존재하지 않는 placeholder 명령명은 그대로 쓰지 않고, 현재
  실제 owner 스크립트인 `analyze_whisper_progressive_proof.py`,
  `analyze_device_timeline_log.py`, 그리고 NLE dense playback proof 경로 기준으로 다시
  연결합니다.
- **적용 결과**: STT progressive proof analyzer와 touch drag-summary evidence gate를
  실제 스크립트/테스트에 연결했고, 연결된 iPad에서
  `ios/Reports/WhisperProgressiveProof/stt-progressive-edit-protection-gate-20260628/`
  proof가 integrated analyzer `failures=[]`로 통과했습니다.

---

## 🔍 122. Taption STT/NLE/Touch 목표 분할 및 C90 SnapCandidateCache 구현 검토 (2026-06-28)
- **내용**: active goal을 STT, NLE, Touch로 나눠 서브에이전트 3명과 잼민이에게
  bounded support를 발급했습니다. 잼민이 route는
  `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
  `resolution_reason=recent_root`로 유지되며, 물리 handoff 파일을 신뢰 기준으로
  사용했습니다.
- **회수 결과**:
  - STT 검토는 progressive Recognition 중 사용자 편집 보호 proof를 analyzer gate로
    강제하는 것을 다음 최소 slice로 제안했습니다.
  - NLE 검토는 `SnapCandidateCache` 첫 구현 slice가 publisher/coalescing보다 작고
    안전하다고 판정했고, total-frame mismatch fallback과 focused tests를 요구했습니다.
  - Touch 검토는 이미 들어간 compact drag summary에 대해 connected-iPad current-session
    analyzer gate가 다음 최소 proof slice라고 판정했습니다.
  - 잼민이 handoff:
    [docs/agent_communication/sentinel/handoffs/review_next_goal_split_stt_nle_touch_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_next_goal_split_stt_nle_touch_20260628.md)
  - 추가 proof-gap handoff:
    [docs/agent_communication/sentinel/handoffs/review_next_goal_split_proof_gaps_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_next_goal_split_proof_gaps_20260628.md)
- **덱스 판정**: 수정채택. 이번 배치에서는 NLE C90
  `SubtitleBoundarySnapCandidateCache`를 구현하고, total-frame guard, magnet-off
  skip, paired-boundary reject 이후 lazy construction, focused tests를 반영했습니다.
  연결된 iPad에서 `basic_features`와 dense NLE snap on/off proof가 통과했습니다.

---

## 🔍 121. Taption 최신 Antigravity route probe 및 STT proof stall 후속 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity의 Taption 최신 채팅 기준으로 잼민이 통신을 다시 확인하고, 같은 root conversation으로 후속 support packet을 발급했습니다.
- **확인 결과**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    및 `docs/agent_communication/scripts/jammini_watchdog.sh --status` 기준
    `canonical_conversation_id=c5922db1-bee7-4d52-a83e-96320d0d5058`,
    `resolution_reason=recent_root`입니다.
  - `jammini_team_conversation_id`와 `worker_handoff_conversation_id`는 여전히 비어 있으므로
    현재 운영 기준은 chat ACK가 아니라 root conversation + 물리 파일 handoff입니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058 --timeout-seconds 45`
    결과, `handoff_file_visible=yes`, `handoff_first_line=DEX_REVIEW_READY`,
    `handoff_marker_visible=yes`, `handoff_index_visible=yes`로 확인했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/20260628-130334-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-130334-watchdog-handoff-probe.md)
- **덱스 판정**: 채택. 최신 Taption route는 정상이며, worker/team chat id가 비어 있는 동안에도
  physical handoff contract가 통과하면 잼민이 support delivery로 인정합니다.
- **후속 위임**: 같은 conversation으로 `한결` 역할의
  `Taption STT installed Small proof stall: model URL resolution only` packet을 발급했습니다.
  요청 산출물은
  `docs/agent_communication/sentinel/handoffs/review_stt_model_url_resolution_20260628.md`입니다.
  범위는 `ContentViewModel+WhisperProgressiveRecognition.swift`,
  `BetaDeviceTestRunner.swift`, `run_stt_installed_small_prewarm_beta_plan.sh`,
  `analyze_beta_device_test.py` 읽기 전용 검토로 제한했습니다.
- **회수 결과**: 잼민이는 실제 source of truth가 `whisperMenuModelURLsByID[modelID]` /
  `installedWhisperMenuModelURL(for:)`이며, beta runner가 hard-coded expected URL만
  폴링하면 다운로드 완료 후 stall이 생길 수 있다고 판정했습니다.
- **덱스 판정**: 수정채택. runner가 앱이 기록한 installed URL과 menu installed state를
  우선 해제한 뒤 prewarm/start proof로 다시 검증하도록 패치했습니다. 연결된 iPad에서
  `ios/Reports/BetaDeviceTest/20260628T-stt-installed-small-prewarm-url-resolution/`
  proof가 `assertion_failure_count=0`, `record_count=12`,
  `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`, `progress_fraction=0.08`로 통과했습니다.

---

## 🔍 120. STT 이후 NLE/Touch 다음 구현 슬라이스 검토 (2026-06-28)
- **내용**: `d0a91a4f` 이후 다음 구현 슬라이스를 Taption 목표 기준으로 재검토했습니다.
- **회수 결과**:
  - 잼민이(한결)는 `SnapCandidateCache`를 다음 1커밋 후보로 추천했고,
    STT 쪽은 WhisperKit prewarm scheduler/cancellation을 별도 후보로 분리했습니다.
  - 보조 에이전트 Pasteur는 `stt_installed_small_prewarm` 전용 beta proof plan을
    다음 STT slice로 제안했습니다.
  - 보조 에이전트 Euler는 touch 반응성 쪽에서 per-move 로그가 아니라 compact
    per-drag hot-path summary trace를 다음 slice로 제안했습니다.
- **덱스 판정**: 수정채택. 이번 커밋에서는 dense-boundary playback hot path의
  `selected_subtitle_change` input diagnostic per-boundary flush를 배치 flush로 낮추고,
  analyzer가 flush policy/count를 요약하게 했습니다. SnapCandidateCache,
  `stt_installed_small_prewarm`, per-drag touch summary는 다음 live queue로 유지합니다.
- 물리 산출물:
  - [docs/agent_communication/sentinel/handoffs/review_next_slice_after_stt_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_next_slice_after_stt_20260628.md)
  - [docs/agent_communication/sentinel/handoffs/review_next_implementation_slice_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_next_implementation_slice_20260628.md)

---

## 🔍 119. Taption Antigravity 통신 route 재확인 및 STT/NLE 후속 위임 (2026-06-28)
- **내용**: 사용자가 지정한 Antigravity의 Taption 최신 채팅 기준으로 잼민이 통신 경로를 재확인했습니다.
- **확인 결과**:
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058`
    기준 `active_conversation_id`와 `canonical_conversation_id`가 모두
    `c5922db1-bee7-4d52-a83e-96320d0d5058`입니다.
  - `jammini_team_conversation_id`와 `worker_handoff_conversation_id`는 비어
    있으므로 현재 운영 기준은 root conversation + 물리 파일 handoff입니다.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe --conversation-id c5922db1-bee7-4d52-a83e-96320d0d5058 --timeout-seconds 45`
    결과, `handoff_file_visible=yes`, `handoff_marker_visible=yes`,
    `handoff_index_visible=yes`로 확인됐습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/20260628-120518-watchdog-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260628-120518-watchdog-handoff-probe.md)
- **덱스 판정**: 채택. chat ACK는 참고용으로 두고, 최신 Taption root conversation
  `c5922db1-bee7-4d52-a83e-96320d0d5058`에 bounded support packet을 계속 발급합니다.
- **후속 위임**: 같은 conversation으로 `서린` 역할의
  `Taption STT proof + NLE/touch next-action false-confidence audit` packet을
  발급했습니다. 요청 산출물은
  `docs/agent_communication/sentinel/handoffs/review_stt_nle_touch_next_20260628.md`입니다.
- **회수 결과**: 잼민이가 해당 handoff를 제출했습니다. Medium force-delete와
  Start 즉시 progress proof는 채택하되, marker-model 기반 proof와 실제 installed Small
  prewarm/cache-hit proof를 분리해야 한다는 리스크를 반영했습니다.
- **덱스 판정**: 수정채택. NLE/터치 다음 후보인 snap-candidate cache,
  playhead publisher throttling/coalescing, touch gesture deferring interceptor와
  최소 trace 필드를 `ACTION_ITEMS.md`에 반영했습니다.

---

## 🔍 118. Whisper C07 speaker recognition UI mapping QA slice 검토 (2026-06-27)
- **내용**: Recognition local speaker id를 기존 icon/avatar/emoji/prefix/color presentation에 매핑할 때의 speaker override 유실, fallback layout, late-binding identity split 위험을 `유진` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) progressive recognition 중 사용자가 수정한 speaker 정보가 후속 window snapshot으로 덮이지 않도록 speaker 변경 보호가 필요합니다. (2) `speaker == nil`인 세그먼트는 깨진 아이콘 없이 fallback layout을 유지해야 합니다. (3) 단순 `segment.speaker` 값 테스트만으로는 실제 avatar/prefix/color UI 경로 proof가 부족합니다.
  - **덱스 판정**: 수정채택. Local speaker id를 기존 `SpeakerPresentation` slot으로 연결하는 bridge와 split row 보존은 C07에 반영했고, 자동 색상 대비 보정, 화자명 편집 팝업 포커스 gesture test, 실제 diarization model integration은 후속으로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c07_speaker_recognition_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c07_speaker_recognition_20260627.md)

---

## 🔍 117. Whisper C06 model expansion QA slice 검토 (2026-06-27)
- **내용**: Medium/Large 모델 확장 전 manifest/checksum/download proof, local cache 오진, partial download corruption, ANE/CPU fallback false-confidence 위험을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 개발 머신/시뮬레이터의 사전 다운로드 캐시가 manifest/checksum 실패를 우회할 수 있습니다. (2) Medium/Large는 실기기에서 ANE 할당 실패 후 CPU fallback으로 조용히 느려질 수 있으므로 acceleration 로그 proof가 필요합니다. (3) partial download는 directory exists 체크만으로 통과시키면 런타임 크래시로 이어질 수 있어 checksum과 byte count proof가 필요합니다.
  - **덱스 판정**: 수정채택. Medium manifest/checksum/download proof fields, `downloadsExecutableCode == false`, retry/duration/local path proof, Large Small-proof gate는 C06에 반영했고, dynamic manifest CDN, offline recovery, 실제 Medium/Large acceleration proof, CPU fallback hard-failure assertion은 후속으로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c06_model_expansion_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c06_model_expansion_20260627.md)

---

## 🔍 116. Whisper C05 high-tier ensemble QA slice 검토 (2026-06-27)
- **내용**: `STT1 + STT2 + VAD` 고사양 앙상블 모드의 메모리/Jetsam, 배터리/발열 스로틀링, VAD/STT 싱크 지터 false-confidence 위험과 최소 proof fields를 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) dual-model 동시 적재는 실제 iPad/iPhone에서 peak memory/Jetsam 위험이 있으므로 staggered execution proof가 필요합니다. (2) battery 30% 이하, Low Power Mode, serious/critical thermal state는 STT2를 막거나 안전 취소해야 합니다. (3) `STT1.srt`, `STT2.srt`, `VAD.json`, `final_assembled.srt`, `ensemble_manifest.json` artifact 유실 여부를 3분 HeyDealer clip 기준으로 검증해야 합니다.
  - **덱스 판정**: 수정채택. internal/beta, high-tier device, low power, thermal, battery, memory, benchmark, model gate와 local `Recognition/` artifact writer, subtitle-side compact STT1/STT2/VAD status는 C05에 반영했고, 실제 dual-model runtime execution, VAD/STT timestamp sync correction, real-device peak-memory logging은 후속으로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c05_high_tier_ensemble_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c05_high_tier_ensemble_20260627.md)

---

## 🔍 115. Whisper C04 backend alternatives micro-spike 검토 (2026-06-27)
- **내용**: WhisperKit, Apple SpeechAnalyzer/SFSpeechRecognizer, whisper.cpp, sherpa, Vosk, Speech Swift, Picovoice 후보의 iOS/mobile micro-spike 가능성, release/App Review/privacy risk, same-clip proof blocker를 `한결` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) WhisperKit만 현재 빌드에서 실기기 baseline proof가 있는 release-candidate eligible backend로 유지해야 합니다. (2) SFSpeech는 on-device locale proof와 timestamp gap 검증이 필요합니다. (3) SpeechAnalyzer는 iOS 26 device/API proof가 필요합니다. (4) whisper.cpp/sherpa/Vosk/Speech Swift/Picovoice는 integration, binary size, license/commercial approval, Korean subtitle-grade proof가 필요합니다.
  - **덱스 판정**: 수정채택. same-clip backend proof fields와 release/App Review/privacy blocker 기록은 C04에 반영했고, Apple SpeechAnalyzer native API spike, memory peak logging, 실제 third-party package integration은 후속으로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c04_backend_alternatives_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c04_backend_alternatives_20260627.md)

---

## 🔍 114. Whisper C03 window strategy 관련 분석 및 검토 (2026-06-27)
- **내용**: `whole_file`, `window_180s`, `window_600s`, `adaptive_window` 전략의 모바일 false-confidence 위험, 실기기 증거 요건, 3분 실제 영상 검증 로그 필드를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `whole_file`은 짧은 영상에서는 빠르지만 긴 영상에서 memory/Jetsam 및 진행률 정체 위험이 있어 기기 tier와 duration으로 제한해야 한다고 판단했습니다. (2) `window_180s`와 `window_600s`는 경계 절단/context loss 및 low/medium 기기 메모리 위험이 있어 전략 로그와 실기기 proof가 필요합니다. (3) `adaptive_window`는 strategy, planned window count, effective window size, stable publish interval을 로그로 증명해야 합니다.
  - **덱스 판정**: 수정채택. strategy log fields, 3분 실제 영상 실기기 proof, idle-timer guard, stale proof-log filename fix는 C03에 반영했고, memory peak logging 및 VAD overlap/context-cache windowing은 후속 최적화로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c03_window_strategy_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c03_window_strategy_20260627.md)

---

## 🔍 113. Whisper C02 audio preprocessing 관련 분석 및 검토 (2026-06-27)
- **내용**: Whisper C02 audio preprocessing 관련 임시 오디오 전처리 모드, RMS/peak/gain 메트릭 로깅, progressive snapshot 메트릭 전파 시의 false confidence, source/playback mutation risk 및 test gap을 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **오디오 전처리**: `denoisePlusClearVoice` 분기 시 target RMS(-21 DBFS) 및 max gain(9dB), peak ceiling(-1 DBFS) 설정에 따른 gain 보정이 linear PCM samples 루프 방식으로 CPU에서 직접 돌고 있어, 120Hz ProMotion 환경 하에서의 CPU 점유 방지를 위한 vDSP/Accelerate 가속 필요성을 분석했습니다. (2) **False Confidence 및 metrics 전파**: 음수 DBFS 로그 수집 시 무음 대역 등에서 무한 음수 수렴 위험 및 UI statusMessage의 fraction 유실 방지 방안을 기획했습니다. (3) **Source/Playback Mutation & Cleanup**: 원본 재생 소스와 분리된 임시 오디오 CAF를 활용하므로 mutation risk는 낮으나 디스크 용량 관리(explicit GC) seam의 부재 위험을 식별했습니다. (4) **Test Gaps**: 합성 소스 테스트 외에 실제 interactive proof를 위한 metrics assert와 live data pipeline focused test 확보 필요성을 정의했습니다.
  - **최적화 대책**: CPU raw loop 최적화를 위한 Accelerate vDSP integration, in-memory pcm direct feeding, lifecycle-bound files cleanup seam을 제안했습니다.
  - **덱스 판정**: 수정채택. 임시 raw/processed CAF cleanup seam은 C02에 반영했고, vDSP vectorization / in-memory PCM feeding / 추가 silent-media metric guard는 후속 최적화로 보류.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_c02_audio_preprocessing_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c02_audio_preprocessing_20260627.md)

---

> [!NOTE]
> #112 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일에 이관 보존되어 있습니다.
