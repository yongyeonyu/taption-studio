# Performance Technique Research — OSS + Commercial NLEs → Taption (2026-07-08)

**작성:** 크피디 (웹 리서치 3-lane 병렬 조사 종합)
**성격:** 읽기전용 리서치 → ACTION_ITEMS 후보 백로그. 제품 소스 미수정.
**동기:** LumaFusion-급 성능 목표. 확정 병목(참조: `NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707.md`)
= 매 틱/스크롤 reactive SwiftUI body 재평가 + fan-out + 서명/캐시키 재빌드 + per-tick `Task{@MainActor}` 할당.

> 조사 범위: 상용(LumaFusion/CapCut/Procreate/FCP-iPad/Final Cut, Apple WWDC/docs, Zed Metal 엔진) +
> SwiftUI/UIKit/Metal 기법(Airbnb Eng, fatbobman, avanderlee, PointFree, HackingWithSwift) +
> 오픈소스 NLE(Blender VSE, Kdenlive/Shotcut=MLT, Olive, GES/GStreamer, Remotion, OpenCut).

## 매핑 범례
`[reeval]` reactive body 재평가 감소 · `[clock]` 디스플레이 클록/off-main · `[retained]` retained CALayer/Metal 렌더 ·
`[touch]` 터치 지연 · `[media]` proxy/썸네일/파형/프레임 캐시 · `[model]` 타임라인 데이터모델/무효화 · `[measure]` 계측.

---

## 0. 세 가지 반복 원칙 (모든 성숙 에디터 공통, iOS-native 친화)

1. **프레임 드롭하는 렌더/디코드 스레드 분리** — UI 메인 런루프를 막지 말고, 부하 시 프레임을 버려 실시간 유지.
   근거: MLT `real_time`(async+frame-drop 기본), Blender prefetch, `CADisplayLink`. `[clock][model]`
2. **다층 캐시로 decoded 프레임과 composited 출력 분리** — 자막/오버레이 편집이 재디코드를 유발하지 않게.
   근거: Blender VSE(Raw/Preprocessed/Composite/Final 단계별 캐시), Olive(노드 range 캐시). `[media]`
3. **time-range 범위 무효화** — 편집은 "무효화된 시간범위"를 만들고, 그 범위 프레임/청크만 재계산.
   근거: Kdenlive(1초 청크 dirty flag), Olive(dependency time-range). `[model][media]`

---

## A. reactive body 재평가 감소 (SwiftUI) — 저비용·최고 ROI, Metal 이전에 먼저

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| A1 | **서명/캐시키 계산을 `body` 밖 모델로 hoist** | `body`는 매 틱 실행되어 내부 struct를 히트 무관 재빌드. 데이터 mutation 시 1회 계산해 모델에 캐시, `body`는 읽기만. **본 감사 병목의 가장 직접적 해법.** | `[reeval]` | Med/Low-Med | WWDC23 10160, fatbobman |
| A2 | **`ObservableObject` → `@Observable`** | push(모든 관찰자 무효화) → pull(읽은 프로퍼티만 무효화). 플레이헤드 time을 `@Observable`로 두면 `currentTime` 읽는 뷰만 무효화. | `[reeval]` | Med/Low-Med (모델 `@MainActor` 격리 필수) | avanderlee, WWDC23 10160 |
| A3 | **서브뷰를 별도 `View` struct로 추출** | computed prop/함수는 부모 body에 inline되어 한 단위로 diff. 별도 struct는 독립 diff 노드 → 입력 불변 시 재평가 skip. | `[reeval]` | Low/Low | Airbnb Eng, fatbobman |
| A4 | **`Equatable`/`.equatable()` + 커스텀 `==` (무거운 서명은 skip)** | Equatable 뷰는 커스텀 `==`로 short-circuit. 무거운 서명/클로저를 `==`에서 제외. Airbnb `@Equatable`/`@SkipEquatable` 매크로로 스크롤 히치 ~15% 감소 보고. | `[reeval]` | Low-Med/Med (load-bearing prop 누락 시 stale UI) | Airbnb Eng |
| A5 | **뷰당 최소 입력 전달 + 스토어 캡처 회피** | 전체 모델 대신 필요한 필드만; 탭 핸들러는 클로저(스토어 캡처) 대신 메서드 참조. 자막 행엔 그 세그먼트만. | `[reeval]` | Low/Low | fatbobman |
| A6 | **미사용 `DynamicProperty` 제거 + `onReceive`/`onChange`를 leaf로 격리** | 선언만 해도 구독됨. Combine `onReceive`를 최소 leaf로 내려 publisher 틱의 무효화 반경 축소. **"Combine fan-out" 직접 해결.** | `[reeval]` | Low/Low | fatbobman |
| A7 | **`AnyView` 타입소거 회피 + `ForEach` 평탄화 + 안정 ID** | AnyView는 구조적 정체성 무력화. 구체 뷰 타입 + 안정 세그먼트 ID(빠른 ID 생성=빠른 업데이트). | `[reeval]` | Low/Low | WWDC23 10160 |

## B. 디스플레이 클록 통합 / off-main / per-tick 할당 제거

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| B1 | **per-tick `Task{@MainActor}` → CADisplayLink + 사전할당 mailbox** | 매 vsync Task는 heap 할당 + executor hop(관측: global→main). 지속 display-link 콜백이 단일슬롯 mailbox에서 최신값 읽어 적용 → per-frame 할당 0. **감사의 per-tick Task 병목 직접 제거.** | `[clock]` | Med/Med (lock-free 단일슬롯 핸드오프) | rensbr, augmentedcode |
| B2 | **플레이헤드를 `CADisplayLink.targetTimestamp`로 보간, AVPlayer periodic observer는 coarse+background** | periodic observer는 ~16ms runloop 타이머 해상도·지터. vsync 타임스탬프로 보간(프레임 정확), coarse observer는 보정용만. | `[clock]` | Low-Med | AVPlayer docs, dmtopolog |
| B3 | **단일 `CADisplayLink` vsync 클록 + `preferredFrameRateRange`(120)** | 하나의 클록이 "now"를 모든 핫패스 소비자(플레이헤드 레이어/파형 canvas/비디오 pull)에 fan. iPhone은 Info.plist `CADisableMinimumFrameDurationOnPhone` 필요, iPad Pro 불필요. | `[clock]` | Med/Low-Med | preferredFrameRateRange docs, WWDC21 10147 |
| B4 | **ProMotion 유지: 매 프레임 drawable present + 입력 후 ~1s 유지** | 프레임 skip 즉시 패널 down-clock. 스크롤/스크럽 중 매 vsync present(반복 프레임이라도). | `[clock]` | Med | Zed 120fps blog |
| B5 | **무거운 layout/서명은 off-main(`Task.detached`/`nonisolated`) → `@MainActor` 1-hop** | body는 main 격리. 무거운 계산을 백그라운드로, 완성 결과만 1회 hop. `@Observable` 모델은 명시적 `@MainActor` 주석(off-main 업데이트 누수 방지). | `[clock]` | Med-High/Med | PointFree perception #112 |
| B6 | **SwiftUI 런루프 배칭 활용** | 무효화는 `beforeWaiting`에서 배치(같은 루프 2회 무효화=1회 평가). 여러 per-tick write를 한 루프 턴에 몰아 1프레임 coalesce. `onChange` 이중평가 감사. | `[clock][reeval]` | Low/Low | rensbr |

## C. retained / GPU 렌더 (CALayer / Canvas / Metal) — 중~고비용, 핫패스 소유

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| C1 | **`Canvas`(immediate-mode) + `TimelineView`(cadence cap)** | 뷰-당-엘리먼트 없이 즉시 드로잉. TimelineView 클록이 redraw rate cap. 파형/틱/플레이헤드를 단일 canvas로 → 틱당 N 서브뷰 재평가 대신 canvas 1회. | `[retained][clock]` | Med/Low-Med | Apple Canvas/TimelineView |
| C2 | **`drawingGroup()`로 서브트리를 단일 Metal 오프스크린 텍스처** | 무거운 정적 오버레이(파형+그리드+틱)를 1 텍스처로 합성. 단 단순 뷰엔 오프스크린 오버헤드로 악화 — 측정 후 적용. | `[retained]` | Low-Med/Med | HackingWithSwift |
| C3 | **`UIViewRepresentable` + retained `CALayer` 트리를 transform/position으로 이동** | 레이어 트리는 SwiftUI 의존그래프 밖. `position`/`transform`만 세팅 → SwiftUI body 재평가·layout 무효화 0. `CATransaction`(actions off)로 암묵 애니메이션 방지. **감사가 지향한 "핫패스 소유" 정석.** | `[retained][reeval]` | High/Med (SwiftUI↔UIKit 브리징) | CADisplayLink docs, rensbr |
| C4 | **`shouldRasterize`+`rasterizationScale`(정적 복합 서브레이어)** | 비트맵 캐시(≈2.5×화면, ~100ms 미사용 시 evict). 스크롤 중 정적 룰러 rasterize, 내용 변경(zoom/edit) 시 off. **매 프레임 변하는 것엔 금지(오히려 느림).** | `[retained]` | Low/Med (오용 시 악화) | iOS perf cheatsheet |
| C5 | **`CATiledLayer`(대형 파형/타임라인, 다중 LOD)** | 가시 타일만 비동기 드로우+캐시, 다중 zoom LOD. 총 길이 무관 메모리 ≈일정. 타일 드로우는 백그라운드(빠른 zoom 시 lag). | `[retained][media]` | High/Med | CATiledLayer docs, WWDC21 10252 |
| C6 | **Metal `MTKView`/`CAMetalLayer`(실시간 비디오+파형 합성)** | `CADisplayLink→AVPlayerItemVideoOutput→CIImage→drawable`. 비디오 프리뷰 표면이 최강 후보; 타임라인/플레이헤드는 CALayer/Canvas 유지 가능. | `[retained][clock]` | High/High (비디오 canvas만) | img.ly, MTKView docs |
| C7 | **triple buffering / 인스턴스버퍼 풀링(Metal 채택 시)** | 프레임 시작 시 풀에서 버퍼 취득, 비동기 반환 → CPU N+1 빌드 중 GPU N 렌더, per-frame 할당 churn 제거. | `[retained][clock]` | High | Zed 120fps blog |

## D. 미디어 캐시 (proxy / 파형·썸네일 / 프레임 / decoder)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| D1 | **proxy 미디어(저해상 편집 대체, export 시 원본 relink)** | 소스를 경량 proxy로 트랜스코드해 스크럽/재생, export만 원본. Flowblade는 경로 스왑만(모델 proxy-agnostic), Kdenlive는 소스-키 전역 proxy 폴더 공유. 고비트레이트 4K/HEVC엔 **어떤 UI 튜닝보다 큰 레버**. | `[media]` | Med | Kdenlive/Flowblade/FCP proxy |
| D2 | **파형 mipmap: zoom LOD별 min/max(+RMS) peak 피라미드** | zoom마다 raw PCM 대신 사전축소 버킷에서 드로우. 터치 자막 편집기의 잦은 zoom에 이상적. 버킷 경계 반올림 정확히(Olive drift 버그 주의). | `[media]` | Low | Olive #1664, JUCE |
| D3 | **백그라운드 썸네일/파형 생성 + 영속 파일 캐시** | 다중 백그라운드 스레드 생성, 파일로 영속(재오픈 즉시 로드). 키=(source, param hash). Shotcut/Kdenlive `ProjectClip`. | `[media]` | Low-Med | Shotcut, Kdenlive |
| D4 | **비동기 썸네일 + 넓은 time tolerance + 배치 `images(for:)`** | `AVAssetImageGenerator.image(at:) async`, `requestedTimeToleranceBefore/After` 넓게(≈3s) → 최근접 키프레임, 훨씬 빠름. | `[media]` | Low-Med | WWDC22 110379 |
| D5 | **다층 프레임 캐시(decoded↔composited 분리) + RAM+disk spill** | Blender: Raw/Composite/Final 단계별 캐시(자막 편집=late-stage만 무효화, decode 재사용). 단일 공유 ImBuf 참조 + RAM 한계 초과 시 디스크 spill. iOS: `NSCache`/`CVPixelBufferPool` + 디스크 tier. | `[media][model]` | Med-High | Blender VSE cache |
| D6 | **decoder/producer 세션 풀링(동시 디코드 컨텍스트 상한)** | MLT `mlt_cache`(producer 기본 4, 멀티트랙=tracks+1). iOS의 비싼·제한된 `AVAssetReader`/VideoToolbox 세션을 트랙당 풀·재사용 + 최근 프레임 ring. "too many decoders" 스톨 방지. | `[media]` | Low-Med | MLT mlt_cache |
| D7 | **GPU-resident 프레임 + GPU 합성(CPU 픽셀복사 제로)** | VideoToolbox→`CVMetalTextureCache`→Metal 셰이더 합성(자막 오버레이/변형)→present, CPU 복사 0. WebCodecs/Movit 미러. 터치 에디터 최고 payoff GPU 패턴. | `[retained][media]` | Med-High | WebCodecs NLE, MLT/Movit |

## E. 터치 지연 (Procreate-급 입력)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| E1 | **predicted touches(손가락보다 앞서 그림)** | `UIEvent.predictedTouches(for:)`로 예측 좌표 렌더(다음 실측 시 폐기) → ~1프레임(~16ms) 체감지연 제거. 스크럽/드래그가 손끝 아래. | `[touch]` | Med | Apple predictedTouches |
| E2 | **coalesced touches(120Hz+ 전체 입력 스트림)** | `coalescedTouches(for:)`로 프레임당 1샘플로 decimate되기 전 고빈도 샘플 확보 → 빠른 스크럽 매끄러움. iOS9 결과 ~1.5프레임 지연(4→). | `[touch][clock]` | Med | WWDC15 233 |

## F. 타임라인 데이터모델 + 백그라운드 prefetch/청크

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| F1 | **뷰토킷과 분리된 순수 타임라인 데이터모델(엔진 래핑)** | Kdenlive `TimelineItemModel`/Shotcut `MultitrackModel`: 엔진 객체를 모델로 래핑, UI는 얇은 뷰. Swift 값/모델 레이어(트랙/클립/효과) + SwiftUI는 순수 뷰 → prefetcher용 스냅샷 가능. | `[model]` | Low (구조 원칙) | Kdenlive/Shotcut |
| F2 | **플레이헤드 앞 백그라운드 prefetch(분리된 클록·불변 스냅샷)** | 백그라운드 워커가 플레이헤드 앞 N프레임을 **모델 불변 복사본**(라이브 SwiftUI 상태 아님)에서 디코드해 캐시 채움. UI와 레이스 방지. | `[model][media]` | Med | Blender prefetch |
| F3 | **고정 청크(예: 1초) 사전렌더 + 디스크 캐시 + 부분 무효화** | 비싼 구간을 1초 청크로 백그라운드 사전합성, 청크별 red→yellow→green + dirty flag. 자막 burn-in/효과 구간에 고레버리지. | `[model][media]` | Med | Kdenlive timeline preview |
| F4 | **결정론적 frame-number 렌더 클록(wall-clock 분리)** | 모든 비주얼 = 정수 frame index의 순수 함수(Remotion `useCurrentFrame`). 임의 프레임 독립·병렬·재현 렌더 → prefetch(F2)/청크(F3)/export 병렬 가능. | `[model][clock]` | Low-Med (설계) | Remotion |
| F5 | **분할 저장: 바이너리 미디어 vs 구조 메타데이터 + LRU 프레임 캐시 + surface 풀링** | OpenCut: 미디어 blob은 파일 컨테이너, 프로젝트/타임라인은 경량 스토어(SQLite/CoreData); decoded 프레임 LRU cap; CALayer/Metal draw surface 풀링; `CADisplayLink`(RAF의 iOS 대응)로 재생 클록. | `[media][retained][clock]` | Low-Med | OpenCut |

## G. 계측 (선행·검증)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| G1 | **Instruments SwiftUI 템플릿 + cause-and-effect + `Self._printChanges()` + Time Profiler/Allocations** | Update Groups/Long View Body Updates/Long Representable Updates 레인 + 인터랙션→상태→어느 body 업데이트 그래프("1탭이 전 행 무효화" 노출). `let _ = Self._printChanges()`로 재실행 이유. **#A~#F 효과를 증명: 틱이 무관 body를 안 깨우는지, body가 프레임예산 내인지, per-tick 할당 감소했는지.** | `[measure]` | Low | WWDC25 306, WWDC23 10160 |

주: 벤치 게이트 `ios/Scripts/analyze_reactive_body_reeval_cost.py`가 위 효과를 flag-off/on paired device로 fail-closed 검증(계측 삽입은 Dex 렌더-코어).

---

## Taption 적용 ROI 순서 (권장)

1. **G1 계측 baseline** — "cause of view update" + per-tick 할당 측정.
2. **저비용 reeval 클러스터** — A1(서명 hoist, 최고 직접타) → A2(`@Observable`) → A3–A7, A4.
3. **클록 통합** — B1(per-tick Task 제거+mailbox) + B2/B3(display-link 플레이헤드 120Hz) + B5/B6(off-main·배칭). Combine fan-out과 per-tick 할당 붕괴.
4. **retained 핫패스** — C1(Canvas/TimelineView) 또는 C3(CALayer 플레이헤드/타임라인), 필요 시 C2/C4/C5.
5. **미디어 캐시** — D2/D3(파형 mipmap+영속 캐시, 저위험 고체감) → D6(decoder 풀링) → D5(다층 프레임 캐시) → D1(proxy, 고비트레이트 최대 레버).
6. **터치 느낌** — E1/E2(predicted+coalesced).
7. **구조** — F1(순수 모델) → F4(frame-number 클록) → F2/F3(prefetch/청크).
8. **Metal(C6/C7/D7)** — 비디오 프리뷰 표면 한정, CALayer/Canvas가 120Hz 못 낼 때만.

**경계:** 대부분 대상이 Dex 렌더-코어 파일(SubtitleFrameTrackView/+MediaOpen/타임라인 표면)이라 **적용은 Dex + device proof**. 본 문서는 후보 백로그. A1/A6/B1은 감사가 지목한 병목의 최소·직접 수정.
