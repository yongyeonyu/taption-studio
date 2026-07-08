DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T133534Z-cpd
TIMESTAMP=2026-07-06T13:39:15Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T133534Z-cpd.json

역할: 크피디 (KPD)
범위: NLE retained-engine slice-1 structure audit after main 50f709f53 (read-only; Read/Grep/Glob only, no edits)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift
- ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift
- ios/Taption/UX/Release/PlaybackTickLeafIsolationPolicy.swift
- ios/Taption/UX/Release/WaveformRetainedRenderWindowPolicy.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift (render-clock class 486–698, body/consumer 860–969)
- ios/Taption/UI/Release/TimelinePlayheadView.swift (full)
- Grep sweeps: cache classes, C14x/C15x markers, render-clock/displayLink owners, flag freeze sites

---

## 결론

Slice-0a(launch flag freeze)는 실제로 착지했다. 확인된 3개 hot-path flag가 `static let` once-init로 동결됨: `PlaybackTickLeafIsolationPolicy.isEnabled`, `WaveformRetainedRenderWindowPolicy.isEnabled`, `TimelineRenderPerformanceTuning` 계열. Slice-1 "retained-engine"의 실제 owner-surface는 이미 좁게 특정된다. **단일 render clock owner는 하나뿐**이고(`TimelinePlaybackRenderClock`), 그 `@Published interpolatedTime` → `renderFrame` → `TimelineViewportLayout.make` → `GeometryReader` 전체 body 재평가가 display-rate hot path다. Retained 대상 1순위는 **playhead line/marker surface** — 현재 순수 SwiftUI `Rectangle`/`RoundedRectangle`를 매 tick `.position(x:)`로 재배치하는 구조라 retained CALayer host로 bridge할 최소 지점이 명확하다.

**중요 false-confidence 정정:** 코드에는 `C149`–`C155` 리터럴 마커가 **존재하지 않는다**. `C1[45][0-9]` grep은 테스트 1건(`NLEClipStripTimelineLayoutTests.swift:559`의 `...UsesC154BlockCollectionCache...`)만 hit. 즉 packet이 말하는 "C149-C155 SwiftUI cache/memoization lane"은 리터럴 심볼이 아니라 아래 cache 클래스 집합을 가리키는 개념적 lane이다. 슬라이스 계획에서 "C149-C155를 지운다"는 심볼 검색으로는 닫히지 않으므로 surface 단위로 지정해야 한다.

---

## 소유 파일 지도 (slice-1)

**단일 render clock owner (1개뿐):**
- `TimelineViewportCanvas.swift:499` `TimelinePlaybackRenderClock` (ObservableObject, CADisplayLink 구동, `@Published interpolatedTime`)
  - display link: `:679 start()`, `:662 displayLinkDidTick`, tick→`updateInterpolatedTime(source:.displayLink)`
  - consumer: `:868 @StateObject playbackRenderClock`, `:938 renderFrame(...)` → `:955 TimelineViewportLayout.make`
  - publish policy: `TimelinePlaybackRenderClockPublishPolicy.swift` (pixel-coalesce, high-zoom 24Hz ceiling, tick-skip)

**TimelineSnapshot/FrameInput 등가물:** 전용 struct는 없음. 등가 입력은 `VideoPresentationState` + `TimelineViewportLayout.make(...)`가 매 body에서 합성. Slice-1에서 "FrameInput"을 명시하려면 여기가 seam이다(신규 struct는 slice-1 범위 밖 권장).

**Playhead retained CALayer host 후보 (retained 대상 1순위):**
- `TimelinePlayheadView.swift` — `TimelineViewportPlayheadView`(:685, 라인/마커 `Rectangle`+`.position`), `PlayheadInteractiveSliceOverlay`(:763), `PlayheadUnifiedOverlayView`(:423). 현재 100% SwiftUI, retained layer 아님.

**Surface 별 owner:**
- timeline viewport/playhead: `TimelineViewportCanvas.swift`, `TimelinePlayheadView.swift`, `TimelinePlayheadOverlayComponents.swift`
- waveform: `WaveformPanelView.swift`(retained window 소비 :227/:309), `DetailedWaveformView.swift`
- subtitle frame track: `SubtitleFrameTrackView.swift`
- global-canvas mini-map: `SubtitleGlobalCanvasView.swift`(leaf isolation 소비 :93/:99)
- panels 조립: `VideoTimelinePanels.swift:218 playTimePublisher`

**Cache/memoization lane (packet의 "C149-C155" 실체 = 이 집합):**
- `TimelineRulerRenderDataCache.swift`, `WaveformColumnRenderCache.swift`, `WaveformSpeechOverlayMergeCache.swift` (UX/Release)
- `SubtitleFrameTrackTextLayoutPassCache.swift`, `TimelineFrameXCoordinateCacheOwner`(`TimelineViewportCanvas.swift:869`)
- `WaveformLowResolutionCache.swift` (Core/Release/Media, 이미 slice-0a launch-frozen — :141 주석)
- 테스트가 pin하는 static cache: `TimelineRenderSurfaceStaticCacheTests`, `TimelineRulerRenderDataCacheTests`, `NLEClipStripTimelineLayoutTests`(C154 block cache)

---

## 권장 slice 순서 (Dex 직접 커밋용, 좁게)

1. **Slice-1a (이번 첫 커밋 권장, device-proof 이전 안전):** 신규 `PlayheadRetainedSurfacePolicy` (기존 `PlaybackTickLeafIsolationPolicy`와 동일한 `static let isEnabled` once-init 패턴, **default=false=legacy**) 추가. `TimelineViewportPlayheadView`의 라인/마커를 flag=true일 때만 retained CALayer host(UIViewRepresentable) 경로로 분기, `interpolatedTime`을 layer `position.x`에 직접 반영. flag default가 legacy이므로 **shipping 동작 변화 0**, legacy SwiftUI 경로 그대로 유지.
2. **Slice-1b (device proof 이후):** 실기기 120Hz/CPU proof가 확보되면 flag default 전환 검토(= release 결정, 사용자/Dex 승인 영역).
3. **후순위(별도 slice):** cache lane 삭제/bridge는 slice-1에서 **하지 않는다**. 테스트 pin 때문에 아키텍처 충돌 발생 — retained playhead가 실증된 뒤 별도 slice.

---

## 비충돌 경계 (보조1/2/3와 non-overlap)

- **보조1 (cache-freeze audit script):** 위 *RenderCache/*RenderDataCache 클래스와 audit 스크립트를 만진다. → slice-1a는 **cache 클래스 무수정**, playhead render-clock seam만 건드려 파일 교집합 0.
- **보조2 (read-only map):** 이 handoff는 advisory map일 뿐, map 문서 편집 안 함. 두 map이 경합하면 보조2가 문서 owner.
- **보조3 (report hygiene audit):** `docs/`·`Reports/` 문서 미접촉. slice-1a는 코드(`TimelinePlayheadView.swift` + 신규 policy)만.
- 공통: slice-1a는 `ios/Taption/UI/Release/TimelinePlayheadView.swift` + 신규 `ios/Taption/UX/Release/PlayheadRetainedSurfacePolicy.swift` 2파일로 한정 가능 → 세 보조와 파일 충돌 없음.

---

## 검증 게이트 (cheapest-first)

1. diff/static: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
2. focused unit (render-clock/publish pin이 안 깨지는지): `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
3. simulator analyzer gate(참고): `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` — **AGENTS.md:81 명시대로 simulator 게이트, device proof 아님**
4. device proof(필수, 별도): 연결 iPad ProMotion 120Hz frame-progress + CPU headroom 캡처 → `ios/Reports/BetaDeviceTest/…`. flag on/off 비교는 freeze 때문에 **재실행(relaunch) 2회** 필요.

---

## Proof boundary

- unit/build/simulator analyzer = **necessary, not sufficient**. Retained-surface의 실이득(120Hz smoothness, CPU 절감)은 simulator에서 증명 불가.
- flag default는 **legacy 유지**, 연결 iPad ProMotion proof 전까지 retained 경로 dormant.
- TestFlight VALID / iPad install-launch(50f709f53) = 배포·실행 증거일 뿐 behavior proof 아님(AGENTS.md:82).

## findings

- F1 (구조): 단일 render clock owner 확정 = `TimelinePlaybackRenderClock`(`TimelineViewportCanvas.swift:499`); slice-1 bridge seam = `:938 renderFrame`→`:955 layout.make`→playhead body.
- F2 (retained 후보): playhead line/marker는 순수 SwiftUI `.position(x:)`(`TimelinePlayheadView.swift:731–755`) — retained CALayer host로 가는 최소·최적 지점.
- F3 (false-confidence): `C149-C155` 리터럴 마커 부재. cache lane은 심볼이 아니라 6개 *Cache 클래스 집합. "C149-C155 삭제"를 심볼 검색으로 닫으면 오판.
- F4 (false-confidence): 시각 cache 테스트(`TimelineRenderSurfaceStaticCacheTests`, `TimelineRulerRenderDataCacheTests`, `NLEClipStrip…C154`)는 **legacy 아키텍처를 pin**. retained playhead slice가 이 테스트를 통과해도 playhead 경로는 미증명(테스트가 waveform/ruler/frame surface만 검증). 반대로 cache를 지우면 이 테스트가 깨져 slice-1이 광범위해짐 → slice-1에서 cache 미접촉이 옳음.
- F5 (freeze 한계): slice-0a `static let` once-init 동결로 신규 retained flag도 **런타임 토글 불가**, A/B는 relaunch 필요. 동결은 legacy cache 경로를 wired 상태로 남겨둠 — flag만으로 lane 삭제 안 됨.
- F6 (parity): CADisplayLink `preferredFrameRateRange`가 ProMotion 120Hz 타깃(`:671 frameRateRange`)인데 simulator는 120Hz/CPU cost 재현 불가 → 실기기 캡처 필수.

## defer (slice-1 범위 밖)

- cache lane(*RenderCache) 삭제/bridge → retained playhead 실증 후 별도 slice.
- `TimelineSnapshot/FrameInput` 명시적 struct 도입 → 지금은 `VideoPresentationState`+`layout.make`로 충분, 신규 타입은 범위 확대.
- waveform/global-canvas retained 확장 → 이미 slice-1/2 policy 존재하나 별도 트랙.
- flag default 전환·release 판단 → 사용자/Dex 승인 영역, KPD 판단 안 함.

## 덱스 확인 포인트

1. slice-1a를 `TimelinePlayheadView.swift` + 신규 `PlayheadRetainedSurfacePolicy.swift` 2파일·flag default=false로 좁히는 데 동의하는지 (보조1/2/3 파일 충돌 0 확인).
2. `C149-C155`가 리터럴 마커가 아니라 6개 *Cache 클래스 lane이라는 재정의를 packet 기준으로 채택할지.
3. retained playhead flag default 전환은 연결 iPad ProMotion 120Hz proof 게이트 뒤로 미루는 proof boundary에 동의하는지.
4. cache lane은 slice-1에서 미접촉(테스트 pin 충돌 회피) 방침 확인.
5. KPD는 read-only만 수행, dirty worktree 없음(현재 clean). 파일 저장은 Dex wrapper가 handoff로 회수.
