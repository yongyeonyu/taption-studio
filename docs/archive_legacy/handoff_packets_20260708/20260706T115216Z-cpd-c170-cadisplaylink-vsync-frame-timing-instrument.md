DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T115216Z-cpd
TIMESTAMP=2026-07-06T11:55:25Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T115216Z-cpd.json

SOURCE=크피디 Claude Code (bounded support delegate — Read/Grep/Glob only, 파일 미수정)
역할: 크피디 (KPD)
범위: C170 CADisplayLink/vsync frame timing instrumentation — post-C165 clean main; 요청 = 실측 vsync frame timing을 넣을 가장 좁고 안전한 지점 제안 (구현/수정 없음)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift` (480–824 = render clock + CADisplayLink tick + `timeline_playback_tick_coalescing_budget` emit/reset; 860–949 = renderClock 소유/renderFrame 소비)
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift` (1568–1760 = `swiftui_playback_publish_budget` emit + `appendInteractionFrameBudgetFields` proxy frame-time 필드)
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift` (전체 — `dropped_video_frames`/`frame_drop_counter_source` 예약 필드)
- `ios/Taption/UI/Release/VideoTimelinePanels.swift` (1772–1866 = `TimelineDragPreviewClock` CADisplayLink, drag 전용)
- `ios/Scripts/analyze_nle_perceived_delay.py` (154–160, 566–580, 716–735 = `interaction_frame_budget` alias + `--max-interaction-frame-p95-ms` gate)
- 직전 handoff `20260706T104618Z-cpd` / `20260706T110245Z-cpd` (proxy frame-time 설계, vsync 실측 defer 지점)

---

결론:
- 실측 CADisplayLink vsync timing을 얻을 수 있는 **유일한** 지점은 `TimelinePlaybackRenderClock.displayLinkDidTick(_ displayLink:)` (`TimelineViewportCanvas.swift:661`)다. 여기만 `displayLink.timestamp`/`targetTimestamp`(실 vsync 스케줄 시각)를 받는다. 모델측(`PlaybackPerformanceMonitor`, `ContentViewModel+Playback`)에는 vsync가 **없다** — 현재 `frame_time_p95_ms`는 `playback_time_observer_callback_interval` **proxy**일 뿐이다(`ContentViewModel+Playback.swift:1635–1636`).
- **가장 좁고 안전한 배치(권장)**: `displayLinkDidTick(_:)` 최상단에서 tick 간 vsync interval(`targetTimestamp` 델타)을 `TimelinePlaybackRenderClock` 내부 bounded ring buffer에 기록하고, **신규 이벤트 없이** 이미 존재하는 `timeline_playback_tick_coalescing_budget`(`:770`, 1s cadence flush + `:817–819` reset)에 **additive 필드만** 얹는다. 신규 `@Published` 없음, ContentViewModel/VideoPlaybackUXController 미수정, 새 CADisplayLink 없음 — 한 메서드 + 한 이벤트 범위.
- **단, crux 결정**: `TimelineViewportCanvas.swift`는 AGENTS.md "특히 건드리지 말아야 할 영역"(타임라인/터치위젯)에 명시된 protected 파일이다. 직전 두 handoff가 vsync를 defer한 이유가 바로 이것이다. 실측 vsync는 정의상 이 파일을 건드려야 하므로, 이 slice는 **덱스의 명시적 protected-file 편집 승인**이 선행 조건이다. 승인 불가면 vsync는 계속 defer하고 proxy 라벨 유지가 정답이다.

---

findings:

1. **owner 지점 (실측 vsync, 단 protected)** — `TimelineViewportCanvas.swift:661 displayLinkDidTick(_:)`. 여기서 `let dt = displayLink.targetTimestamp - previousTargetTimestamp`를 계산해 ring buffer(cap ~240)에 push. p95/max/jitter/dropped 계산은 순수 함수로 분리 권장(아래 test 참고). 기록은 **`guard hasAnchor` / threshold coalescing 로직보다 위**에서 해야 한다 — 그래야 실 display cadence를 재고, coalesced publish rate를 재측정(=proxy 재발)하지 않는다.

2. **emit 지점 (신규 이벤트 금지)** — `recordPlaybackTickCoalescingBudgetIfNeeded`(`:721`)가 이미 1s throttle + tick 카운터 reset을 갖고 있다. 여기 fields dict(`:772–815`)에 vsync 필드를 additive로 넣고 `:817–819` reset 블록에서 ring buffer도 함께 clear. `preferredDisplayFPS`(`:504`, 30–120 가변)가 같은 스코프에 있어 expected interval 계산 가능.

3. **모델측 vsync 부재 확인** — `PlaybackPerformanceMonitor`의 `dropped_video_frames`는 하드코딩 `.int(0)` + `frame_drop_counter_source="playback_performance_baseline"`(`PlaybackPerformanceMonitor.swift:32–33`). `appendInteractionFrameBudgetFields`의 frame time은 observer-callback 델타 proxy. 둘 다 vsync 실측 아님 → 모델측만으로 C170을 닫으면 false confidence.

4. **두 번째 CADisplayLink는 부적합** — `TimelineDragPreviewClock.displayLinkDidTick()`(`VideoTimelinePanels.swift:1859`)는 CADisplayLink 파라미터를 **안 받고** boundary range flush + `stopIfIdle`만 한다. drag-interaction vsync를 여기서 뽑으려면 proxy signature 변경 필요 → 별도 slice, defer.

5. **analyzer 결합 위험 지점** — `interaction_frame_budget` alias(`analyze_nle_perceived_delay.py:155`)가 `swiftui_playback_publish_budget`의 proxy `frame_time_p95_ms`를 그대로 "frame time p95"로 gate(`:567–580`)한다. vsync 필드를 여기에 섞으면 proxy/실측이 한 게이트에서 뭉개진다.

---

권장 log event fields (additive, `timeline_playback_tick_coalescing_budget` 위):
- `vsync_frame_interval_p95_ms` (double) — proxy `frame_time_p95_ms`와 **다른 이름 필수**(혼동 방지)
- `vsync_frame_interval_max_ms` (double)
- `vsync_frame_interval_jitter_ms` (double = max − expected)
- `vsync_expected_interval_ms` (double = 1000 / `preferredDisplayFPS`) — 30/60/120Hz 런타임 값 기반
- `vsync_frame_sample_count` (int) — p95 신뢰 분모; 0이면 idle
- `vsync_dropped_frame_count` (int) — interval ≥ ~1.5× expected인 tick 수, **추론값**
- `vsync_frame_interval_source` (string = `"cadisplaylink_target_timestamp"`)
- `vsync_dropped_frame_counter_source` (string = `"inferred_from_tick_interval"`) — 실 CoreAnimation drop 카운터 아님을 라벨

---

false-confidence risks:
1. **proxy↔vsync 혼동**: 기존 `frame_time_p95_ms`(observer proxy)와 신규 vsync 필드가 서로 다른 이벤트에 공존. 독자/analyzer가 proxy를 vsync로 오독하면, 실 vsync stutter가 있어도 gate가 green이 되거나 반대가 된다. → 필드명·source 라벨 분리 유지, vsync를 기존 `interaction_frame_budget` alias에 **몰래 배선하지 말 것**.
2. **재생 중에만 표본 존재**: render clock은 `isPlaying && hasAnchor`일 때만 tick(`:636`, `:651`). paused/idle/coalesced-stop 구간엔 vsync 샘플 0 → "dropped=0"은 매끄러움 증거가 아니라 미측정이다. `vsync_frame_sample_count`와 재생 여부로 반드시 조건화.
3. **targetTimestamp는 예정 present 시각**: 실제 화면 표출 시각이 아니다. main-thread hitch는 다음 tick의 큰 interval로 나타나지만 CADisplayLink 콜백 자체가 coalesce/skip될 수 있어 dropped는 GPU 카운터가 아닌 **추론**이다. 라벨로 명시. 진짜 CoreAnimation/Metal dropped 카운터는 CADisplayLink 미노출 → 더 큰 slice, defer.
4. **coalescing 경로에서 측정하면 proxy 재발**: 반드시 `displayLinkDidTick` 최상단(threshold dispatch/skip 판정 이전)에서 interval 기록. `updateInterpolatedTime`의 dispatch 경로에서 재면 publish cadence를 다시 재는 꼴.
5. **ProMotion 가변 refresh**: expected interval을 하드코딩 60이 아니라 런타임 `preferredDisplayFPS`로 계산해야 120Hz iPad Pro에서 거짓 stutter, 30Hz throttle에서 거짓 smoothness가 안 난다(`:504`, `:560`, `frameRateRange :669`).

---

focused tests (덱스 구현 시):
1. **순수 stats 헬퍼 추출 권장**: `TimelinePlaybackRenderClock`은 `private`라 직접 unit 불가. interval buffer → p95/max/jitter/dropped(expected interval 인자) 계산을 작은 non-UI `Sendable` 타입(예: `VsyncFrameIntervalStats`, 또는 `TimelinePlaybackRenderClockPublishPolicy`에 static)으로 뽑으면 `TaptionTests`에서 합성 timestamp 배열로 검증 가능 — 이게 정직한 test surface.
2. 신규 unit: 1/60 등간격 → p95≈16.67ms, dropped=0; 50ms gap 주입 → max≈50, jitter↑, dropped≥1; 1/120 간격 → expected 8.33ms 경로; 빈 buffer → 전부 0 + sample_count=0(거짓 0-drop 방지).
3. 기존 C165 UITest `testNLEPlaybackPublishLogsBudgetForcedFixture` 계열 / `timeline_playback_tick_coalescing_budget` 캡처 지점에 신규 `vsync_*` 필드 존재·비음수 assert 추가.
4. Python: **첫 실기기 표본 전에는 hard gate 걸지 말 것**. 필요 시 기존 `interaction_frame_budget` 재사용 금지, 신규 alias(예: `vsync_frame_budget`, event=`timeline_playback_tick_coalescing_budget`) + `--max-vsync-frame-interval-p95-ms` 기본 `None`으로 추가. 기존 23 test green 유지 확인.
5. Build: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`; iPad 미연결 → simulator emit 관찰만.

defer:
- protected `TimelineViewportCanvas.swift` 편집 승인 없으면 vsync 전체 defer, proxy 라벨 유지.
- drag-interaction vsync (`TimelineDragPreviewClock`, VideoTimelinePanels.swift:1859) — proxy signature 변경 필요, 별도 slice.
- 실 CoreAnimation/Metal dropped-frame 카운터 — CADisplayLink 미노출, 더 큰 아키텍처 slice.
- ProMotion 120Hz connected-iPad vsync 실측 proof — iPad 미연결.
- retained CALayer/Metal timeline surface, proxy-frame scrub — 이 첫 vsync 측정치가 병목 지목한 뒤.

덱스 확인 포인트:
1. **선행 결정**: protected `TimelineViewportCanvas.swift`(타임라인 do-not-touch)를 실측 vsync 위해 additive-only로 편집 승인할지, 아니면 proxy 유지하고 vsync 계속 defer할지. 이 승인 없이는 C170의 "실측" 요구를 정직하게 못 닫는다.
2. 신규 이벤트 대신 **기존 `timeline_playback_tick_coalescing_budget` 확장** + 신규 필드명 분리(proxy와 비혼동) 채택 여부.
3. stats 계산을 `private` render clock 밖 순수 헬퍼로 **추출**해 unit test 가능하게 할지(권장) vs UITest-only.
4. analyzer는 이번 배치에서 **gate 미배선**(관찰만) 유지하고, 실기기 vsync 표본 확보 후 별도 턴에서 threshold 결정할지.
5. 이 handoff는 Read/Grep/Glob only advisory(파일 미수정). 실제 구현/검증/커밋은 덱스가 채택/수정채택/보류/폐기로 판정.
