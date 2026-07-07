# NLE Reactive Body Re-eval Cost Audit (2026-07-07)

**작성:** 크직원 (병렬 세션, 크PD 배정)
**성격:** 읽기전용 정량 조사. 제품 소스 미수정.
**동기:** retained-tile 접근이 device proof로 폐기됨(CPU 오히려 악화 + CJK/large parity FAIL). 확정된 학습 = CPU 병목은 최종 래스터화가 아니라 **매 틱/스크롤마다 재평가되는 reactive SwiftUI body + fan-out + Cxxx signature 빌드**. 본 문서는 그 비용을 파일:줄 근거로 정량화하고, 격리 우선순위를 제시한다.

> 근거 규약: 모든 주장에 `파일:줄` 인용. 분류 (A) = 매 body eval마다 signature/key 구조체·딕셔너리·배열을 빌드(캐시 히트 여부와 무관하게 비용 지불 → 히트 시 낭비), (B) = 히트 시 저렴하거나 입력 변화 시에만 재빌드.

---

## Q1 — SubtitleFrameTrackView: 매 eval마다 signature를 새로 빌드하는 캐시

소유 선언 전부 `ios/Taption/UI/Release/SubtitleFrameTrackView.swift:690–707`. 소유 `@State`/`@StateObject` 18개 + `@Environment`(editorInterfaceSettings/displayScale) 2개 = 문제의 "~19개".

### Group (A) — 매 eval마다 빌드 (히트 시 낭비 확정)

| # | 캐시 | 호출부 | 구현 | 빌드 대상 | 비용 위치 |
|---|------|--------|------|-----------|-----------|
| 11 | `blockCollectionCache` | `:756` | `:241–282` | `SubtitleFrameTrackBlockCollectionSignature` **구조체**(`:252`), `displaySubtitles:[SubtitleSegment]` **전체 배열 값복사**(`:253`) + `frameRangeSignature` map+sort(`:288–301`) | 히트 체크 `:264` **이전** |
| 12 | `visibleLayoutCache` | `:879` | `:332–410` | `...VisibleLayoutCacheKey` 구조체(`:346`, `Set` 2개 값복사) + `candidateVisibleBlocks` 인덱스 스캔(`:357–369`) + `[...VisibleLayoutBlockSignature]` **배열**(`:370`) | 게이트 `:372` **이전** — **최악** |
| 13 | `textLayoutPassCache` | `:1172`→`:2404` | `SubtitleFrameTrackTextLayoutPassCache.swift:49–105` | `...TextLayoutPassSignature` 구조체(`:60`), `.blockLayouts`는 visible block마다 **map** 서명(`:61–79`) + `criticalSegmentIDs.sorted()`(`:81`) | 히트 체크 `:87` **이전** |
| 16 | `staticTextRasterCache` | `:1321` | `SegmentTimelineChromeStyleResolver.swift:1885–1956` | **outer 게이트 없음**. primitive마다 `CacheKey`(`:1910`) + `textColorSignature: rgbaDiagnosticsSignature`(**String**, `:1984`) + `UIColor` 해석(`:1904`) | 딕셔너리 lookup `:1919` **이전**, 매 타일 무조건 |
| 17 | `staticTextSurfaceCache` | `:1329` | `...ChromeStyleResolver.swift:2089–` | **outer 게이트 없음**. `Dictionary(grouping:)`(`:2113`) + page별 sort(`:2127`) + page `CacheKey`(`:2134`) | lookup `:2143` 이전, 무조건 |
| 18 | `staticFillSurfaceCache` | `:1342` | `...ChromeStyleResolver.swift:2370–` | `ResolutionSignature`(`:2392`), 전체 primitive `fillColorSignature` 해시(`:2622–2634`) | 게이트 `:2396` **이전** (per-page CacheKey `:2441`은 miss시만 → 게이트됨) |
| 6 | `lastStaticRenderSignature` (`SegmentTimelineStaticRenderSignature.make`) | `:1181` | `...ChromeStyleResolver.swift:50–72` | `renderBlocks`→`[Block]` **배열** map(`:59–65`) **무조건** | 소비처 `recordStaticRenderSurfaceRebuildIfNeeded`(`:2433`)는 `usesSubtitleStaticRenderDiagnosticsLogging` off면 early-return(`:2439`) → **평소 통째로 버려지는 순수 낭비** |

### Group (B) — 저렴/게이트됨
- `#10 retainedRenderWindowCache`(`:699`, 구현 `:11–56`): 히트 체크가 `ClosedRange` 경계 비교(`:32–34`), 빌드 없음.
- `#14 staticTextSourceWindowCache`(`:703`, `:58–93`): `minX/maxX` 스칼라 비교(`:75–77`).
- `#15 displayLineCache`(`:704`, `:106–139`): 키 빌드가 `textLayoutPass` **내부**(`:2580,:2586,:2597`) → `textLayoutPassCache` build 클로저(`:2425`) 안, 즉 #13 **miss 시에만** 실행 → 입력 게이트됨.
- `#1 gestureManager`(`:690`): `ObservableObject`, `@Published` 변화로만 redraw, per-eval 키 빌드 없음.
- `#2–#5, #7–#9`: 순수 값 `@State`(clock/Bool/anchor/counter/timestamp), per-eval 할당 없음.

**결론:** 7개(`blockCollectionCache`, `visibleLayoutCache`, `textLayoutPassCache`, `staticTextRasterCache`, `staticTextSurfaceCache`, `staticFillSurfaceCache`, diagnostics 전용 `StaticRenderSignature.make`)가 히트 여부와 무관하게 할당 무거운 키/서명을 매 eval 빌드. 히트 시 가장 비싼 것은 **#12 visibleLayoutCache**(키 구조체 + 전체 visible-block 재계산 + 서명 배열이 전부 게이트 이전)와 **#11 blockCollectionCache**(전체 `[SubtitleSegment]` 배열 값복사). raster/surface 캐시 #16/#17은 **outer 게이트가 아예 없어** per-item 키 빌드(문자열 `rgbaDiagnosticsSignature` 포함)가 매 eval 무조건.

---

## Q2 — playTimePublisher 7-way fan-out & per-tick Task 할당

**정의:** `ios/Taption/UI/Release/ContentViewModel.swift:214`
`let playTimePublisher = PassthroughSubject<(currentTime, currentFrame), Never>()`
**발행:** `ContentViewModel+Playback.swift:696` `publishLivePlaybackPosition(...)`.

### per-tick `Task { @MainActor }` 할당의 근원 (핵심 CPU 비용)
`ContentViewModel+MediaOpen.swift:530–536` — `onTimeUpdate` 클로저:
```swift
onTimeUpdate: { [weak self] currentTime, _ in
    Task { @MainActor in
        guard let self else { return }
        self.syncPlaybackState(currentTime: currentTime)
        self.setPlaybackActive(self.playbackController.isPlaying)
    }
}
```
이 클로저는 **백그라운드 `timeObserverQueue`** 의 `AVPlayer` periodic observer(`VideoPlaybackUXController.swift:304–308`)에서 호출됨. 큐가 백그라운드라 매 틱 main-actor hop을 위해 **새 `Task { @MainActor }`(heap job + 캡처 클로저)** 를 할당. **발행 측 유일한 per-tick Task 할당.** (다른 `Task{@MainActor}` — MediaOpen:538,543; Playback:1475 — 은 진단/종료/one-shot, per-tick 아님.)

### Subscriber (6개 production, 전부 SwiftUI `.onReceive`, per-tick Task 할당 없음)

| # | 위치 | per-tick 작업 | 무게 |
|---|------|--------------|------|
| 1 | `TimelinePlayheadOverlayComponents.swift:263` | same-frame 가드 후 `livePlaybackPosition=`; frame 변화 시 O(subtitle count) slice-target 스캔 | **무거움** |
| 2 | `WaveformPanelView.swift:168` | frame clamp; 불변이면 revision 카운터, 아니면 `PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame` 참조해 clip 경계에서만 write | 게이트됨 |
| 3 | `SubtitleGlobalCanvasView.swift:87` | `globalCanvasMarkerBucket`(device-pixel) 계산, 마커 ≥1px 이동 시만 write | 게이트됨 |
| 4 | `SubtitleFrameTrackView.swift:2259` | `recordTimelineRenderPacketSampleIfNeeded(reason:"playback_tick", …)` ~25 진단 인자 매 틱 조립 | **무거움(진단)** |
| 5 | `TimelineViewportCanvas.swift:1142` | `localPlayheadFrame` 갱신 + `videoState` 복사 + `spineRenderClock.updateSnapshot/updateViewport` + `configurePlaybackRenderClock` + `playbackRenderClock.sync` 매 틱 | **최중량** |
| 6 | `VideoPlayerPanelOverlays.swift:733` | `livePlaybackPosition=` 단일 대입 (badge 텍스트) | 사소 |

(나머지 `.onReceive`/`.sink` 매치는 `ios/TaptionTests/...` 테스트, production 아님.)

**핵심:** 유일한 per-tick heap/클로저 할당은 **`ContentViewModel+MediaOpen.swift:531`의 main-actor hop**, 6개 subscriber 모두의 상류. subscriber 자체는 Task 미할당이나 #5(render-clock sync)/#1(slice 스캔)/#4(진단 패킷)가 per-tick 중량.

---

## Q3 — TimelineInteractionStateStore reader fence의 재렌더 blast radius

**Store:** `ios/Taption/UX/Release/TimelineInteractionState.swift:17` — `ObservableObject`, `@Published zoomState/viewportState`. 매 pan/pinch 틱마다 mutate → `objectWillChange`.
**Fence:** `TimelineInteractionState.swift:85–92` — `TimelineInteractionReader<Content>`, `@ObservedObject var store` + `@ViewBuilder content`. **fence 자체는 `Content` 제네릭이라 AnyView 아님.** 의도(`:82–84`): "이 reader content만 재평가, per-gesture-tick invalidation을 editor root body 밖으로."
**소유:** `EditorCanvasView.swift:212` — `@State var timelineInteraction`(‼️ `@ObservedObject` 아님). root body는 store 의존 없음(`:214–219` non-reactive get/set). 오직 4개 `TimelineInteractionReader`만 `@ObservedObject`로 구독.

### AnyView 감싸기 (fence blast radius의 실제 원인)
`EditorCanvasView.swift` 내 유일한 AnyView는 두 번째 fence content 내부 — `:667–682`:
```swift
TimelineInteractionReader(store: timelineInteraction) {
    EditorWidgetHostView(specs: widgetSpecs) { spec in
        AnyView( widgetView(for: spec.kind, editorUIMode:…, containerHeight: proxy.size.height) )
    }
}
```
AnyView가 `widgetView(for:)`(`EditorCanvasView+Widgets.swift:331–339`)가 반환하는 이질적 widget 서브트리(`SubtitleEditorPanelView` `:350`, waveform, video player, subtitle-segments, bottom-menu, keyboard-edit-bar)를 erase. 강제 원인: `EditorWidgetHostView`(`EditorWidgetHostView.swift:3–26`)가 단일 `Content` 제네릭인데 `ForEach(specs){content(spec)}`로 **이질 kind**를 렌더 → 공통 타입 붕괴 위해 AnyView 필수.
나머지 3개 fence는 concrete(`:653` landscapeEditingFrameSurface, `:700` editorWidgetOverlay, `:725` popupOverlays) → AnyView 없음.

### Blast radius
- **store 변화 시:** 4개 reader의 `content()` 전부 재호출(`:86,:90`). root body는 **미실행**(store가 `@State`) — 의도된 fence 승리.
- **concrete fence 3개:** content 재평가되나 반환 타입이 concrete → SwiftUI 구조 diffing 유지, 입력 불변 subview는 skip.
- **AnyView fence(`:667`):** 매 store publish마다 `EditorWidgetHostView.body`의 `ForEach(specs)`(`EditorWidgetHostView.swift:17`)가 재실행, spec마다 **새 AnyView**(`:669`) 생성. AnyView는 타입 박스라 SwiftUI가 내부 view의 identity/타입을 비교 불가 → **서브트리 불변 증명 실패** → 6개 widget body(subtitle editor, waveform, video player, subtitle segments, bottom menu, keyboard-edit-bar) 전부 매 gesture 틱 재평가. `zoomState.scale`만 움직여도 발생.
- **심각도 caveat:** 재평가는 각 widget의 *body*(struct rebuild) 수준이며 leaf concrete view의 render output은 여전히 diff됨. 그러나 AnyView가 "widget 경계에서 박스 통째로 skip" 최적화를 막아 fence 활성 중 6개 widget body가 매 틱 재실행.

---

## Q4 — 격리(끊기) 우선순위 Top 3

> 기준: per-eval/tick 비용 절감 크기 × 격리 난이도(리스크). retained-tile 폐기 후 스파인 lane이 열릴 때 곧바로 쓸 순서.

### 🥇 #1 — AnyView widget-host fence 경계 (Q3, `EditorCanvasView.swift:667–682`)
**왜 최우선:** 단일 지점 하나가 매 gesture 틱마다 **6개 최상위 widget body 전부**를 재평가시킴(subtitle editor·waveform·video player·segments·bottom menu·keyboard bar). blast radius가 압도적으로 넓고, 원인이 `EditorWidgetHostView`의 이질-kind AnyView 붕괴 **단 한 곳**에 국소화됨.
**끊는 법(방향):** `EditorWidgetHostView`를 단일 제네릭 `Content` 대신 kind별 concrete view를 직접 배치하도록 재구성 → AnyView 제거로 SwiftUI가 widget 경계에서 unchanged 박스를 skip. 또는 각 widget을 자체 `Equatable`/`@State`-owned 서브뷰로 승격해 fence content가 concrete가 되게. **비용 대비 효과 최대, 리스크는 hot zone(`VideoTimelinePanels` 등) 인접 주의.**

### 🥈 #2 — per-tick main-actor hop `Task { @MainActor }` (Q2, `ContentViewModel+MediaOpen.swift:530–536`)
**왜:** 재생 중 **매 observer 틱마다 heap Task + 캡처 클로저 할당**. 6개 subscriber 상류의 유일 할당원이며, 격리 범위가 클로저 하나로 매우 좁음.
**끊는 법(방향):** periodic time observer의 큐를 main으로 지정(`addPeriodicTimeObserver`의 `queue:`)해 hop 자체를 제거하거나, main-hop을 Task 할당 없는 방식(직접 main-actor 큐 dispatch / `MainActor.assumeIsolated` 경로 재설계)으로 대체. **좁은 격리, 명확한 per-tick 절감.**

### 🥉 #3 — visibleLayoutCache + blockCollectionCache의 pre-gate 서명 빌드 (Q1, `SubtitleFrameTrackView.swift:879`/`:756`)
**왜:** 스크롤/재생 시 body 재평가마다 게이트 **이전에** #12(키 구조체 + 전체 visible-block 재계산 + 서명 배열)와 #11(전체 `[SubtitleSegment]` 값복사)이 히트여도 무조건 실행 — SubtitleFrameTrackView에서 히트 시 최대 낭비.
**끊는 법(방향):** 히트 체크를 값비싼 서명 빌드 **앞**에 저렴한 입력 세대(generation) 토큰/버전 카운터 비교로 선치. 입력 미변경이면 서명 자체를 빌드하지 않음. 부수: `SegmentTimelineStaticRenderSignature.make`(`:1181`)는 진단 logging off일 때 통째로 버려지므로 소비처 플래그로 빌드를 가드하면 무비용 회수.

**추가 관찰(Top3 외, 저비용 후속):** raster/surface 캐시 #16/#17(`SegmentTimelineChromeStyleResolver.swift:1885/2089`)은 **outer 게이트가 아예 없어** per-item 키(문자열 `rgbaDiagnosticsSignature` 포함) 빌드가 매 eval 무조건 — outer 세대 게이트 하나 추가로 회수 가능.

---

## 가드레일 준수 확인
- 제품 소스: **읽기전용만**. 쓰기: 본 문서 1개(`docs/nle_engine/NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707.md`).
- 크PD 문서(handoff/ACTION_ITEMS/dev checkpoint)·Dex hot zone(TimelineRenderClock/TrackHostView/Snapshot, Scripts, ContentViewModel+MediaOpen/+Waveform/+WhisperProgressive/+NLEMulticlip, SubtitleBoundarySnapping, VideoCutBoundaryBackgroundDetector, NLEClipTrimStagedInteractionPolicy, VideoTimelinePanels) **미접촉**(읽기만).
- 별도 git worktree 불요(소스 수정 없음).
