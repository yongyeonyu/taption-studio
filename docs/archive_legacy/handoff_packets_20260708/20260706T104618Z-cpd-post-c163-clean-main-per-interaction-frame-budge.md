DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T104618Z-cpd
TIMESTAMP=2026-07-06T10:52:09Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T104618Z-cpd.json

SOURCE=크피디 Claude Code (bounded support delegate — Read/Grep/Glob only, 파일 미수정)
역할: 크피디 (KPD)
범위: post-C163 clean main; ACTION_ITEMS.md item #1 `touch-latency-procreate-class-input-pipeline` Remaining actions #6 — per-interaction frame budget instrumentation slice 설계 좁히기

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Scripts/analyze_nle_perceived_delay.py` (전체)
- `ios/Scripts/test_analyze_nle_perceived_delay.py` (glob 확인)
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift` (540–615, 1560–1690 = 틱 경로 + `swiftui_playback_publish_budget` emit/reset)
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift` (전체, 1–168)
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift` (700–824 = render-clock 틱 예산 `timeline_playback_tick_coalescing_budget`)
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift:78,237` (AVPlayerItem 생성)
- `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift:2404–2435` (`nle_multisource_composition_rebuild_completed`)
- 직전 handoff `20260706T103902Z-cpd-post-c162...` (이번 설계의 상위본)

---

결론:
직전 post-C162 handoff의 "계측 우선" 방향은 유지하되, **신규 이벤트 없이 이미 존재하는 per-interaction 예산 이벤트 `swiftui_playback_publish_budget`에 4개 결측 필드만 additive로 얹고, 프레임 타이밍은 이미 모델 측에 있는 `PlaybackPerformanceMonitor`(비-protected)에서 뽑는다**가 최소·최저리스크 설계다. 핵심 발견: 프레임 cadence source가 protected `TimelineViewportCanvas`에만 있는 게 아니라, 모델 틱 경로(`ContentViewModel+Playback.swift:543 samplePlaybackPerformanceIfNeeded` → `PlaybackPerformanceMonitor.sampleIfNeeded(now: ProcessInfo…systemUptime)`)가 **틱마다 systemUptime을 이미 받고 있고**, 그 이벤트(`playback_performance_sample`)에는 이미 `dropped_video_frames`(현재 하드코딩 0) + `frame_drop_counter_source` 필드명이 예약돼 있다. 따라서 **TimelineViewportCanvas를 전혀 건드리지 않고** p95 frame time / dropped frames를 얻을 수 있다.

또한 요청한 5개 metric 중 다수는 이미 기존 포맷에 존재한다:
- publish count → `swiftui_playback_publish_budget`의 `swiftui_publish_event_count` / `playback_position_publish_count` (있음)
- drag interaction의 p95 frame time → `timeline_drag` alias의 `touch_move_to_visual_p95_ms` (있음), publish → `swiftui_publish_count_per_drag`, rebuild → `render_packet_rebuild_count` (있음)
- 실제 **결측은 playback interaction의 4개**: frame_time p95, dropped frames, layout count, AVPlayer item rebuild count.

---

findings:

**(1) 이벤트명/필드명 — 기존 analyzer 입력 포맷과 가장 맞는 선택**
- 신규 이벤트 만들지 말 것. 이미 per-interaction 예산 이벤트가 event별로 분리돼 있음: playback = `swiftui_playback_publish_budget`, drag = `input_touch_trackpad_drag_summary`, 주기 render-clock = `timeline_playback_tick_coalescing_budget`.
- **결측 4필드를 `swiftui_playback_publish_budget`(playback_publish alias 대상 이벤트)에 additive**로 추가:
  - `frame_time_p95_ms` (double) — 규약 `*_p95_ms` (cf. `touch_move_to_visual_p95_ms`)
  - `frame_time_max_ms` (double)
  - `frame_sample_count` (int) — p95 신뢰용 분모, 규약 `*_sample_count`
  - `dropped_video_frames` (int) — **기존 예약 필드명 재사용**(신규 `dropped_frame_count` 만들지 말 것) + `frame_drop_counter_source` 라벨을 `playback_performance_baseline`→`tick_interval_proxy`로
  - `layout_count` (int) + `layout_count_source` (string) — 진짜 `layoutSubviews` 카운터는 여러 protected view 파일을 건드려야 하므로 v1은 **SwiftUI body/publish pass proxy**(`playbackSwiftUIPublishEventCount` 유래)로 두고 `layout_count_source="swiftui_publish_pass_proxy"`로 명시
  - `avplayer_item_rebuild_count` (int) + `avplayer_item_rebuild_count_source` (string) — 규약 `render_packet_rebuild_count` 스타일
  - publish_count는 신규 필드 불필요(기존 필드 재사용).
- `playback_performance_sample`에도 같은 `frame_time_p95_ms`/`frame_time_max_ms`/`frame_sample_count` + 실측 `dropped_video_frames`를 채우면 주기 샘플 근거도 확보(선택).

**(2) 최소 touched files (Dex 구현용, 전부 비-protected)**
1. `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift` — 틱 inter-arrival 인터벌 bounded ring buffer + p95/max/dropped 계산 추가, 위 필드 emit. (`sampleIfNeeded`의 2s throttle **앞에서** 매 틱 delta를 기록하는 경량 관찰 경로 추가; throttle/샘플 정책 자체는 변경 금지)
2. `ios/Taption/UI/Release/ContentViewModel+Playback.swift` (protected는 `ContentViewModel.swift`뿐, 이 +Playback extension은 대상 아님) — (a) 매 틱 `now`를 monitor 관찰에 전달, (b) `avplayerItemRebuildCount` + layout proxy 소유, (c) ~1600 `swiftui_playback_publish_budget` fields dict에 5개 롤업 추가 + ~1682 flush 후 reset.
3. AVPlayer rebuild 카운터: **모델 측 단독** 권장 — `ContentViewModel+NLEMulticlip.swift:2404 nle_multisource_composition_rebuild_completed` emit 지점 + 최초 로드에서 증가. 이러면 `VideoPlaybackUXController.swift` **미수정으로 파일 1개 절약**. (per-player-item 단위 granularity가 꼭 필요하면 그때만 UX controller에 콜백 추가 — v1 defer)
4. `ios/Scripts/analyze_nle_perceived_delay.py` — 신규 alias 1개.
5. `ios/Scripts/test_analyze_nle_perceived_delay.py` — 신규 alias focused test.
→ 합계 Swift 2~3 + Python 2. **protected 0.**

**(3) TimelineViewportCanvas(protected) 회피/최소 hook**
- **완전 회피 가능.** frame cadence를 모델 측 playback 틱(`PlaybackPerformanceMonitor`)에서 뽑으므로 canvas 편집 불필요.
- 정직성 caveat(문서화 필수): 이 p95는 **AVPlayer playback-position 틱 cadence(체감 프레임 전달)의 proxy이지 CADisplayLink vsync 실측이 아님.** `frame_drop_counter_source`/`layout_count_source`에 proxy임을 라벨. 진짜 vsync p95가 나중에 필요하면 그때만 canvas/CADisplayLink hook(별도 slice, defer). canvas의 `timeline_playback_tick_coalescing_budget`(700–820)는 이미 sampleDuration/tick count를 갖고 있어, 굳이 canvas에서 뽑아야 할 경우 **additive 3필드(1회 emit)만** Dex 직접 처리하는 fallback도 있으나 이번 v1은 불필요.

**(4) focused tests**
- Python: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
- Swift 단위: `PlaybackPerformanceMonitor` 인터벌 buffer→p95/max/dropped 합성 timestamp 테스트 신규 + 기존 budget 테스트(`ContentViewModelTests+Edit.swift:1643/1690/1776/1842`, `+PlaybackSelection.swift:159/398`가 이미 `swiftui_playback_publish_budget` 캡처)에 신규 필드 존재/비음수 assert 확장.
- 대상 지정: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/... -quiet`
- Build: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- iPad 미연결 → simulator로 이벤트 emit 관찰(`Scripts/build_simulator.sh`).

**(5) test_analyze_nle_perceived_delay.py 하위호환 전략**
- `REQUIRED_EVENTS`에 **신규 키 `interaction_frame_budget` (event=`swiftui_playback_publish_budget`)** 추가만. analyzer는 `--require-event`로 넘어온 alias만 처리하므로 기존 23 test(대부분 `playback_start` 등 요청)는 전혀 안 건드림.
- **기존 `playback_publish` RequiredEvent 수정 금지** — required_values/numeric_fields 그대로. 같은 이벤트에 필드 추가돼도 `playback_publish`는 여전히 통과.
- 신규 CLI flag(`--max-frame-time-p95-ms`, `--max-dropped-video-frames`, `--max-avplayer-item-rebuild-count` 등) 기본 `None` → 미전달 시 미강제 → 기존 호출 불변. 신규 threshold dict/branch는 신규 alias 분기에서만.
- `--require-event` choices는 `sorted(REQUIRED_EVENTS)`라 키 추가 = 허용값 추가일 뿐. Dex는 test에 choices 집합 하드코딩 assert가 없음을 grep로 1회 확인 후 23-test 그대로 green 재확인.

**(6) 이번 배치에서 item 제거 가능 여부 — 불가**
- item #1은 **닫지 않는다.** 유일 잔여 blocker는 physical same-direction two-finger UITouch proof(iPad 미연결). 이 계측 slice는 Remaining action #6이 요구한 fresh frame-budget 증거를 생성할 뿐 physical-touch gate를 닫지 않음.
- 단, Remaining action #6 내부 "per-interaction frame budget log 추가" 하위절은 landed 표기 가능. 잔여 actionable은 "이 첫 예산 측정치 기준으로 retained CALayer/Metal vs proxy-frame scrub 택일"로 축소. C132–C161 landed 산문은 `complete_action_item.md`로 이관 + 한 줄 포인터(docs 압축, 이번 배치 or 별도 docs-only 턴 — 덱스 판단).

defer:
- 진짜 CADisplayLink vsync 기반 frame time / 진짜 `layoutSubviews` 카운터 — protected view/canvas 다수 편집 유발, proxy로 v1 대체 후 근거 나오면 착수.
- per-AVPlayerItem granularity rebuild 카운트(VideoPlaybackUXController 콜백) — 모델측 composition-rebuild 카운터로 충분할 때까지 defer.
- retained CALayer/Metal timeline surface, proxy-frame scrub 실제 구현 — 이 예산 첫 측정치가 병목 지목한 뒤.
- physical two-finger UITouch / connected-iPad VAD 시각 proof — iPad 미연결.

덱스 확인 포인트:
1. 신규 이벤트 `nle_interaction_frame_budget` 대신 **기존 `swiftui_playback_publish_budget` 확장 + 신규 alias `interaction_frame_budget`** 채택 승인 여부(KPD 권장: 확장. 단 scrub/clip-edit interaction까지 frame budget이 필요하면 그건 신규 이벤트 = 범위 확장이므로 별도 결정).
2. frame time/dropped를 **모델측 `PlaybackPerformanceMonitor` 틱 proxy**로 뽑아 TimelineViewportCanvas를 완전 회피하는 배치 승인(및 proxy≠vsync 라벨 문서화 승인).
3. AVPlayer rebuild 카운터를 **모델측 단독**(NLE composition-rebuild-completed 지점)으로 두어 VideoPlaybackUXController 미수정하는 안 승인.
4. C132–C161 landed 산문 `complete_action_item.md` 이관을 이번 배치에 포함할지 별도 docs-only 턴으로 뺄지.
