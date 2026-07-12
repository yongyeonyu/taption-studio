# Taption 런타임 성능 최적화 — 리서치 & 적용 가이드 (`optimize.md`)

> 목적: Taption(iOS SwiftUI + AVFoundation NLE·자막 편집기)의 런타임 성능을 최대로 끌어올리기 위한
> **일반 iOS/SwiftUI/AVFoundation 베스트프랙티스**를 근거·측정도구·트레이드오프와 함께 정리하고,
> 각 기법을 Taption 실제 구조에 매핑한다.
>
> - 생성일: 2026-07-11
> - 방법: deep-research 하네스(5개 검색 각도 → 25개 소스 fetch → 108개 클레임 추출 → 상위 25개 **3표 적대적 검증** → **23 confirmed / 2 refuted / 0 unverified** → 종합 13개 finding).
> - 범위: 일반 베스트프랙티스(특정 앱 비종속). 마지막 "Taption 적용 매핑" 절만 본 레포 지식 기반 파생 가이드(웹 출처 아님).
> - 신뢰도 표기: `high`(Apple 1차 출처 다수) / `medium`(블로그·벤더 벤치 등 약한 근거). `vote`는 검증 표결(찬성-반대).

---

## Executive Summary

SwiftUI/AVFoundation NLE·자막 앱의 성능은 **서로 맞물린 4개 규율**로 요약된다.

1. **렌더링/타임라인 부드러움** — 고빈도 스크럽·시간 동기는 AVPlayer periodic observer(시스템이 콜백을
   합쳐 버림)가 아니라 **CADisplayLink**로 구동한다. 120Hz ProMotion은 "dummy" CADisplayLink +
   `preferredFrameRateRange`로 **명시적 opt-in**(시스템이 최대 주사율의 약수 중 하나로 고정). 프레임 예산은
   120Hz에서 **8.3ms/프레임(실사용 ~5ms)**. SwiftUI **body 재평가**를 공격적으로 줄인다(body 평가는 렌더링과
   별개이며 배치됨; 컬렉션 전체를 `@Observable` 의존하면 원소 하나 변경에 전 뷰 재실행 → per-item 뷰모델로 분리;
   큰 리스트는 `LazyVStack`보다 `List`).
2. **실행/메모리** — 첫 프레임을 **~400ms**(시스템 ~100ms + 앱 ~300ms) 안에 그린다. **dyld3/4 웜런치 캐시**를
   지키려면 의존성 hard-link, 미사용 프레임워크 제거, 런타임 `dlopen` 회피.
3. **연산 처리량** — 인·디코드는 **VideoToolbox** 하드웨어 경로, export는 **AVAssetReader/Writer를 트랙별
   직렬 큐 + 단일 dispatch group**으로 병렬화, on-device STT는 **WhisperKit(ANE+Metal)** 로 수십 배 실시간.
4. **전력·발열** — **GCD QoS**를 올바로 배정(export/transcode/STT는 Utility/Background로 낮춤 → 효율 코어),
   **`ProcessInfo.thermalState`**를 감시해 Serious 단계부터 프레임레이트·transcode·필터를 선제적으로 줄인다.

측정은 Apple의 **hitch-ratio 기준**(`<5ms/s` 양호, `≥10ms/s` 즉시조치, 활성 중 `<45FPS`=결함)과
**Instruments 26 SwiftUI instrument**, **`XCTOSSignpostMetric`** 회귀 자동화로 건다.

> 근거 강도: 축1(부드러움)·축4(전력/발열)는 Apple 1차 출처(WWDC·프레임워크 문서·에너지/발열 가이드) 중심으로
> 강함. 단 **~5ms 실사용 예산**은 블로그 휴리스틱, **STT 42x/72x**는 벤더(Argmax) 기기특정 벤치, **메모리
> 풋프린트**는 확증 근거가 가장 얇은 축이다(아래 "한계" 참조).

---

## 축 1 — 렌더링 / 재생 / 타임라인 부드러움

### 1.1 스크럽·플레이헤드 시간 동기는 CADisplayLink로 (AVPlayer periodic observer ❌) — `high` (3-0)
- **요지**: `addPeriodicTimeObserver`는 매우 짧은 간격을 요청하면 시스템이 콜백을 **요청보다 덜** 호출한다("현재
  시간 표시" 갱신용으로만 충분). p95-민감한 스크럽/타임라인 플레이헤드는 **CADisplayLink에 동기**해 매 프레임
  `AVPlayer.itemTime(forHostTime:)`로 시간을 뽑아야 한다.
- **트레이드오프/주의**: CADisplayLink는 표시 주사율에 묶이므로 콜백 내부 작업을 프레임 예산 안에 유지해야 함.
- 출처: [addPeriodicTimeObserver (Apple)](https://developer.apple.com/documentation/avfoundation/avplayer/1385829-addperiodictimeobserver), [QA1820 (Apple)](https://developer.apple.com/library/archive/qa/qa1820)

### 1.2 120Hz ProMotion는 명시적 opt-in — `high` (3-0 메커니즘 / 2-1 기본캡 프레이밍)
- **요지**: 서드파티 CoreAnimation 렌더링은 (특히 ProMotion iPhone 도입기) 기본 60FPS로 캡될 수 있다. 120Hz를
  얻으려면 **"dummy" CADisplayLink + `preferredFrameRateRange`(CAFrameRateRange)** 를 쓰고 iPhone은
  Info.plist `CADisableMinimumFrameDurationOnPhone=YES`를 켠다. 시스템은 **최대 주사율의 약수**(120→120/60/40/30/24)
  중 일관된 값을 고른다.
- **트레이드오프/주의**: `preferredFrameRateRange`는 **보장이 아니라 힌트**. **저전력 모드는 60Hz로 캡**. iOS 15.4
  이후 일부 맥락에서 120Hz가 더 자동화됨(버전 의존).
- 출처: [CADisplayLink.preferredFrameRateRange (Apple)](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange), [Optimizing ProMotion (Apple)](https://developer.apple.com/documentation/quartzcore/optimizing-promotion-refresh-rates-for-iphone-13-pro-and-ipad-pro), [FrameRateRequest (GitHub)](https://github.com/duraidabdul/FrameRateRequest)

### 1.3 120Hz 프레임 예산 = 8.3ms(실사용 ~5ms) — `medium` (3-0)
- **요지**: 120Hz는 프레임당 `1000/120 = 8.333ms`(60Hz는 16.67ms). 시스템 오버헤드를 빼면 메인스레드가 실제로
  쓸 수 있는 건 **약 5ms**라는 게 실무 휴리스틱. 메인스레드는 레이아웃/뷰업데이트/commit을 소유(GPU 합성은
  렌더서버에서 별도 스레드).
- **주의**: 5ms는 측정 상수가 아니라 규칙 of thumb. "모든 렌더링이 메인스레드"는 단순화.
- 출처: [Jacob's Tech Tavern — SwiftUI 120FPS](https://blog.jacobstechtavern.com/p/swiftui-scroll-performance-the-120fps)

### 1.4 SwiftUI body 재평가 최소화(컬렉션 전체 @Observable 의존 회피) — `high` (3-0)
- **요지**: body 평가는 **렌더링과 별개**이고 런루프 끝에 **배치**된다(한 사이클에 두 번 무효화돼도 1회 평가).
  `@Observable` **컬렉션의 속성을 읽으면** 원소 하나만 바뀌어도 그걸 읽는 **모든 뷰의 body가 재실행**된다. 해법은
  **per-item `@Observable` 뷰모델**로 쪼개 각 뷰가 자기 상태에만 의존하게 하는 것.
- **트레이드오프/주의**: iOS 17+ Observation 프레임워크 특성. 타임라인처럼 대량 아이템이 매 프레임 갱신되는
  화면에서 효과가 큼.
- 출처: [WWDC25 s306 — Optimize SwiftUI with Instruments](https://developer.apple.com/videos/play/wwdc2025/306/), [SwiftUI render loop (rensbr.eu)](https://rensbr.eu/blog/swiftui-render-loop/)

### 1.5 큰 스크롤 컬렉션은 `List` > `LazyVStack`/`VStack` — `high` (3-0)
- **요지**: `List`는 UITableView/UICollectionView **셀 재사용**을 쓰고, `LazyVStack`은 오프스크린 뷰를 **지연 생성은
  하되 해제하지 않는다**. STRV 벤치(1,000개): `List` 5.53s / ~4.6 hang, `LazyVStack` 52.3s / ~78 hang + 메모리 급증.
- **트레이드오프/주의**: `List`도 초고속 스크롤에서 1~2프레임 hitch는 있음("hitch-free"는 다소 과장). 커스텀
  스크롤 이펙트·정밀 배치가 필요하면 `LazyVStack`을 의도적으로 선택.
- 출처: [Jacob's Tech Tavern — SwiftUI 120FPS](https://blog.jacobstechtavern.com/p/swiftui-scroll-performance-the-120fps)

> (참고) `drawingGroup()`(Metal 오프스크린 합성)은 복잡한 벡터/블렌딩이 많은 서브트리에서 렌더링을 가속하지만,
> 단순 뷰엔 오버헤드가 될 수 있어 프로파일 후 선택 적용한다. — [Hacking with Swift](https://www.hackingwithswift.com/books/ios-swiftui/enabling-high-performance-metal-rendering-with-drawinggroup)

---

## 축 2 — 앱 실행 속도 / 메모리

### 2.1 첫 프레임 ~400ms 목표(앱 몫 ~300ms) — `high` (3-0)
- **요지**: 런치 애니메이션 길이에 맞춰 **첫 프레임을 400ms 안에** 그리는 게 목표. 시스템 초기화 ~100ms,
  앱(뷰 생성·초기 콘텐츠 로드·첫 프레임)이 쓸 수 있는 예산 ~300ms. NLE 앱은 뷰 구성 + 초기 콘텐츠 로드를 이 안에
  넣어야 한다.
- 출처: [WWDC19 s423 — Optimizing App Launch](https://developer.apple.com/videos/play/wwdc2019/423/), [Reducing launch time (Apple)](https://developer.apple.com/documentation/xcode/reducing-your-app-s-launch-time)

### 2.2 dyld3/4 웜런치 캐시 보존 — `high` (3-0)
- **요지**: iOS 13부터 서드파티도 런치 클로저를 캐시(웜런치). 이를 지키려면 **의존성 hard-link**,
  **미사용 프레임워크 링크 금지**, **런타임 `dlopen`/`NSBundleLoad` 회피**(캐시 이득을 포기하게 됨).
- **주의**: 2022년 dyld3→dyld4로 바뀌었지만 권고는 그대로 유효.
- 출처: [WWDC19 s423 (Apple)](https://developer.apple.com/videos/play/wwdc2019/423/)

### 2.3 메모리 — (본 리서치에서 가장 얇은 축, 확증 부족)
- 확증된 정량 finding 없음. 다만 검증 전 수집 소스에 **미검증 제보**가 있어 조사 리드로만 남긴다:
  - AVAssetReader로 큰 프레임(예: 2048×2048 RGBA) 리드 시 **"Other Processes" 범주로 수백 MB** 소모(프로파일
    난이도 높음). — [Apple Forums #129888](https://developer.apple.com/forums/thread/129888)
  - 다수 미디어 루프에서 `AVAsset.metadata` 접근이 **지속적으로 증가하는 메모리**를 유발. — [Apple Forums #132683](https://developer.apple.com/forums/thread/132683)
  - → 대용량 AV1/HEVC 로드 시 **오토릴리즈 풀 배수(drain)**, 피크 메모리 상한, 콜드/웜 메모리 거동은 아래
    "열린 질문"으로 별도 실측 필요.

---

## 축 3 — 연산 처리량 (인·디코드 / STT / export)

### 3.1 VideoToolbox 하드웨어 인·디코드 — `high` (3-0)
- **요지**: VideoToolbox는 **하드웨어 인코더/디코더 직접 접근**을 주는 저수준 프레임워크(HEVC/AV1 디코드,
  transcode, export 가속의 토대). AVFoundation보다 세밀한 제어가 필요할 때(VTCompression/DecompressionSession).
- **주의**: 오류 시 AVFoundation/VideoToolbox가 **소프트웨어 디코드로 투명 폴백**할 수 있음(문서는 "의도된 HW
  능력"을 기술, 배타성 아님).
- 출처: [VideoToolbox (Apple)](https://developer.apple.com/documentation/videotoolbox)

### 3.2 export 파이프라인 병렬화(트랙별 직렬 큐 + 단일 dispatch group) — `high` (3-0)
- **요지**: 재인코딩 시 **오디오·비디오 트랙을 각자의 직렬 큐에서 비동기 처리**해 전체 처리량을 올리되, 두 큐를
  **하나의 dispatch group**에 넣어 완료를 감지한다. AVAssetReader/Writer·CIFilter export에 유효(비폐기).
- 출처: [AVFoundation PG — Export (Apple)](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/AVFoundationPG/Articles/05_Export.html)

### 3.3 on-device STT는 WhisperKit(ANE+Metal) — `medium` (3-0)
- **요지**: WhisperKit `large-v3-turbo`가 ANE 단독 **~42x 실시간**, GPU(Metal)+ANE 조합 **~72x 실시간**(M2 Ultra).
  방향성: on-device Whisper가 자막 생성에 **수십 배 실시간 여유**.
- **주의**: 벤더(Argmax) 자체 벤치, 기기 특정(M2 Ultra), 72x는 "as fast as" 피크값(독립 재현 아님). A-시리즈 iPad에서의
  수치는 별도 실측 필요.
- 출처: [Argmax discussion #243 (GitHub)](https://github.com/argmaxinc/argmax-oss-swift/discussions/243), [whipscribe — WhisperKit](https://whipscribe.com/tools/whisperkit)

> ⚠️ **반증됨**: "CoreML(M3 Max)로 Whisper 디코더 지연을 8.4→4.6 ms/token(45%↓)" 주장은 **0-3 반증**. 토큰당
> STT 지연 수치는 신뢰하지 말 것(아래 "반증" 참조).

---

## 축 4 — 전력 / 발열 / QoS

### 4.1 GCD QoS 올바른 배정 — `high` (3-0)
- **요지**: 시스템은 QoS로 스케줄 우선순위·CPU/I-O 처리량·타이머 지연을 조정한다. 높은 QoS는 빠르지만 에너지↑.
  **비대화형 작업(export·transcode·STT)은 Utility/Background로 낮춘다.** 사용자 활동이 없을 땐 Utility 이하로
  90%+ 시간을 유지 권고. **Background**는 분/시간 단위 배치(인덱싱·동기·백업)용으로 **에너지 효율에 최적화**되며,
  Apple Silicon에서 저QoS는 **효율(E) 코어**로 라우팅.
- 출처: [Energy Guide — Prioritize Work with QoS (Apple)](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/PrioritizeWorkWithQoS.html)

### 4.2 `ProcessInfo.thermalState` 선제 대응 — `high` (3-0)
- **요지**: thermalState는 nominal/fair/serious/critical 4단계. Apple 처방(Table 18-1)은 **Serious부터** 앱이
  스스로 **CPU/GPU/I-O·프레임레이트를 낮추고 저품질 시각효과 사용**(=transcode/export 지연, 비필수 필터 off),
  Critical에선 최소로 줄이고 주변장치(카메라) 중단. `thermalStateDidChangeNotification`로 감시.
- **주의**: 스로틀링은 Critical이 아니라 **Serious에서 이미 시작**될 수 있으니 그 전에 반응.
- 출처: [ProcessInfo.ThermalState (Apple)](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum), [Energy Guide (Apple)](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/PrioritizeWorkWithQoS.html)

> ⚠️ **반증됨**: "중급 기기에서 지속 CPU >~50%면 수 분 내 스로틀링" 주장은 **0-3 반증**. **고정 CPU-% 스로틀링
> 임계값은 없다** — thermalState로 반응할 것.

---

## 축 5 — 측정 / 프로파일링 (관통)

### 5.1 Apple의 정량 부드러움 기준 + 도구 — `high` (3-0)
- **hitch ratio**: `<5 ms/s` 양호, `5–10` 조사, `≥10` 즉시조치. 활성 사용 중 **지속 `<45 FPS` = 결함**(45–54 조사,
  `≥55` 수용). 이상값 0 ms/s.
- **도구**:
  - **Instruments 26 SwiftUI instrument**(Xcode 26 + 프로파일 기기 최신 OS 필요): Update Groups / Long View Body
    Updates / Long Representable Updates / Other Long Updates 레인, hitch·hang 가능성별 주황/빨강 색코딩.
  - **`XCTOSSignpostMetric`** + `animationBegin` os_signpost 구간 → hitch 수/시간/비율·프레임레이트·프레임수 자동
    리포트로 **회귀 테스트 자동화**.
  - Time Profiler / os_signpost / MetricKit(필드 지표).
- 출처: [WWDC20 s10077](https://developer.apple.com/videos/play/wwdc2020/10077/), [WWDC25 s306](https://developer.apple.com/videos/play/wwdc2025/306/), [InfoQ — metrics-driven iOS perf](https://www.infoq.com/articles/metrics-driven-approach-ios-performance/), [Time Profiler (polpiella.dev)](https://www.polpiella.dev/time-profiler-instruments/), [MetricKit+os_signpost (Medium)](https://medium.com/@wesleymatlock/%EF%B8%8F-beyond-firebase-using-metrickit-os-signpost-and-instruments-in-a-modern-swiftui-app-f6dfdfb8d1e1)

---

## 반증된 주장 (기록 — 따르지 말 것)

| 주장 | 표결 | 출처 |
| :-- | :-- | :-- |
| CoreML(M3 Max)로 Whisper 디코더 4.6 ms/token(45%↓) | **0-3** | whipscribe |
| 지속 CPU >~50% → 수 분 내 스로틀링(고정 임계값) | **0-3** | InfoQ |

---

## 한계 / 주의 (caveats)

- **소스 강도 편차**: 축1·축4는 Apple 1차 출처로 강함. 단 두 핵심 수치는 약함 — **~5ms 실사용 예산**(블로그
  휴리스틱), **`<45 FPS` 결함선**(InfoQ 운영기준; hitch-ratio 계층 자체는 Apple).
- **축3 STT 처리량(42x/72x)**: 벤더(Argmax)·기기특정(M2 Ultra). 72x는 피크값, 독립 재현 아님.
- **버전 게이팅**: Instruments 26 = Xcode 26 + 기기 최신 OS 필요. `@Observable` diffing = iOS 17+ Observation.
  ProMotion opt-in 거동은 iOS 버전 따라 변함(15.4 자동화↑). dyld3→dyld4(2022, 권고 불변).
  `preferredFrameRateRange`는 힌트, 저전력모드 60Hz 캡.
- **메모리 축이 가장 얇음**: 대용량 비디오 로드 시 피크 메모리·오토릴리즈 스파이크·콜드/웜 거동을 정량화한 확증
  근거 없음(열린 질문).

---

## 열린 질문 (후속 실측 필요)

1. 타임라인 스크럽 전용 **touch-to-photon p95** 현실 목표치와 계측법(제스처→프레임 os_signpost 구간).
2. 대용량 비디오 로드의 **메모리 상한·오토릴리즈 배수 전략**, 큰 AV1/HEVC 디코드 시 스파이크 회피.
3. 현재 iPhone/iPad 라인업의 **하드웨어 AV1 디코더 유무**와 AV1→HEVC transcode 실측 처리량(HW vs SW 폴백).
4. A-시리즈/M-시리즈에서 **독립(비벤더) on-device Whisper 지연·처리량** 벤치(반증된 토큰 지연 수치 대체).

---

## Taption 적용 매핑 (파생 가이드 — 본 레포 지식 기반, 웹 출처 아님)

> 컴포넌트명 기준(라인 번호는 main 진행으로 이동하므로 생략). 실제 파일은 `docs/project_reference/CODEMAP.md`·
> `term_mapping.md`로 확인.

| # | 리서치 기법 | Taption 적용 포인트 | 우선순위 |
| :-- | :-- | :-- | :-- |
| 1.1 | 스크럽 동기 = CADisplayLink | `PlaybackRefreshClock`/timeline visual clock·`PlayheadVisualState`·`TimelinePlayheadView`. term_mapping이 이미 "120Hz는 AVPlayer observer가 아니라 timeline visual clock 담당"으로 명시 → **원칙 부합**. periodic observer는 coarse 표시로만 쓰는지 감사. | 유지·감사 |
| 1.2/1.3 | 120Hz opt-in + 8.3ms 예산 | iPad Pro 120Hz 경로 확인, iPhone 로드맵에선 Info.plist `CADisableMinimumFrameDurationOnPhone`. 타임라인 드래그 hot-path를 5ms 예산으로 프로파일. | 중 |
| 1.4 | body 재평가↓ / per-item @Observable | `ContentViewModel` 관찰의존이 세그먼트 컬렉션 전체를 트리거하는지 점검 → per-segment 뷰모델. 기존 `C114 dense subtitle primitive reducer`를 playback뿐 아니라 idle/fit-zoom drag에도 확장(AGENTS 후속 후보와 일치). `VideoTimelinePanels`·`TimelineSubtitleSegmentVisuals`. | **높음** |
| 1.5 | 큰 리스트 List>LazyVStack | 자막 에디터 행/타임라인 대량 세그먼트 렌더가 LazyVStack이면 List(셀 재사용) 검토. `SubtitleEditorPanelView`. | 중 |
| 2.1/2.2 | 400ms 런치 / dyld 캐시 | `TaptionApp` 런치 경로 지연초기화, 미사용 프레임워크·`dlopen` 감사. 첫 프레임 예산 측정. | 중 |
| 2.3 | 대용량 비디오 메모리 | AV1 transcode·`PhotoLibraryVideoPlaybackPipeline`·AVAssetReader 경로 피크 메모리 실측, `AVAsset.metadata` 반복 접근 회피. (13GB 저장 이슈 KPD-053과 인접) | **높음** |
| 3.1 | VideoToolbox HW 경로 | `AV1HEVCTranscodingService` 계열이 HW 디코드/인코드 경로인지, SW 폴백 빈도 로깅. | 중 |
| 3.2 | export 트랙 병렬화 | `SubtitleVideoExportRenderer`/`BurnedSubtitleVideoExportRenderer`를 오디오·비디오 트랙별 직렬 큐 + 단일 dispatch group으로. (KPD 자막영상 export 성능 트랙과 연계) | 중 |
| 3.3 | WhisperKit ANE+Metal | 현 STT가 ANE/Metal 구성을 최대로 쓰는지, A-시리즈 iPad 실측 처리량 확보. | 중 |
| 4.1 | QoS 낮춤 | transcode/STT/export dispatch 큐 QoS를 Utility/Background로(효율코어). | **높음(저비용)** |
| 4.2 | thermalState 선제대응 | `ProcessInfo.thermalState` 감시 훅 추가 → Serious부터 transcode/export/필터/프레임레이트 스케일다운. | 중 |
| 5.x | hitch-ratio 게이트 | 기존 `PerfSignpost`(os_signpost)에 `XCTOSSignpostMetric` 회귀 게이트(`<5ms/s`, `<45FPS` 결함) 추가. | 중 |

### Taption 우선순위 제안 (연구 → 실행)
1. **저비용·고효과 먼저**: (4.1) export/transcode/STT **QoS 낮춤**, (5.x) hitch-ratio **회귀 게이트** 수립.
2. **부드러움 핵심**: (1.4) `ContentViewModel` 관찰의존 **per-segment 분리** + dense reducer 확장.
3. **메모리·저장 인접**: (2.3) 대용량 비디오 로드 **피크 메모리 실측**(진행 중 13GB/KPD-053과 함께).
4. **발열 방어**: (4.2) `thermalState` 훅으로 장시간 편집 스로틀 회피.

---

## 출처 목록

| 출처 | 품질 | 각도 |
| :-- | :-- | :-- |
| [addPeriodicTimeObserver](https://developer.apple.com/documentation/avfoundation/avplayer/1385829-addperiodictimeobserver) | primary | 렌더링/타임라인 |
| [QA1820 — CADisplayLink 시간동기](https://developer.apple.com/library/archive/qa/qa1820) | primary | 렌더링/타임라인 |
| [CADisplayLink.preferredFrameRateRange](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange) | primary | 렌더링·전력 |
| [Optimizing ProMotion refresh rates](https://developer.apple.com/documentation/quartzcore/optimizing-promotion-refresh-rates-for-iphone-13-pro-and-ipad-pro) | primary | 렌더링/타임라인 |
| [FrameRateRequest (GitHub)](https://github.com/duraidabdul/FrameRateRequest) | secondary | 렌더링/타임라인 |
| [SwiftUI 120FPS (Jacob's Tech Tavern)](https://blog.jacobstechtavern.com/p/swiftui-scroll-performance-the-120fps) | blog | 렌더링/타임라인 |
| [SwiftUI render loop (rensbr.eu)](https://rensbr.eu/blog/swiftui-render-loop/) | blog | 렌더링/타임라인 |
| [drawingGroup (Hacking with Swift)](https://www.hackingwithswift.com/books/ios-swiftui/enabling-high-performance-metal-rendering-with-drawinggroup) | blog | 렌더링/타임라인 |
| [WWDC19 s423 — App Launch](https://developer.apple.com/videos/play/wwdc2019/423/) | primary | 실행/메모리 |
| [Reducing launch time (Apple)](https://developer.apple.com/documentation/xcode/reducing-your-app-s-launch-time) | primary | 실행/메모리 |
| [Apple Forums #129888 (AVAssetReader 메모리)](https://developer.apple.com/forums/thread/129888) | forum | 실행/메모리 |
| [Apple Forums #132683 (AVAsset.metadata 메모리)](https://developer.apple.com/forums/thread/132683) | forum | 실행/메모리 |
| [VideoToolbox (Apple)](https://developer.apple.com/documentation/videotoolbox) | primary | 처리량 |
| [AVFoundation PG — Export](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/AVFoundationPG/Articles/05_Export.html) | primary | 처리량 |
| [Argmax discussion #243 (GitHub)](https://github.com/argmaxinc/argmax-oss-swift/discussions/243) | secondary | 처리량(STT) |
| [whipscribe — WhisperKit](https://whipscribe.com/tools/whisperkit) | secondary | 처리량(STT) |
| [Energy Guide — QoS (Apple)](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/PrioritizeWorkWithQoS.html) | primary | 전력/발열 |
| [ProcessInfo.ThermalState (Apple)](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum) | primary | 전력/발열 |
| [Thermal States on iOS (wesleydegroot.nl)](https://wesleydegroot.nl/blog/Thermal-States-on-iOS) | blog | 전력/발열 |
| [WWDC20 s10077 — hitch 기준](https://developer.apple.com/videos/play/wwdc2020/10077/) | primary | 측정 |
| [WWDC25 s306 — SwiftUI + Instruments](https://developer.apple.com/videos/play/wwdc2025/306/) | primary | 측정 |
| [Time Profiler (polpiella.dev)](https://www.polpiella.dev/time-profiler-instruments/) | blog | 측정 |
| [InfoQ — metrics-driven iOS perf](https://www.infoq.com/articles/metrics-driven-approach-ios-performance/) | secondary | 측정 |
| [MetricKit + os_signpost (Medium)](https://medium.com/@wesleymatlock/%EF%B8%8F-beyond-firebase-using-metrickit-os-signpost-and-instruments-in-a-modern-swiftui-app-f6dfdfb8d1e1) | blog | 측정 |

<sub>통계: 5각도 · 25소스 fetch · 108클레임 → 25검증(23 confirmed / 2 refuted / 0 unverified) · 종합 13 finding · 107 agent calls.</sub>

---
---

# 부록 A — 자동화 테스트: "권한 한 번 허용 → 전 동작 자동" 실전 가이드 (리서치)

> 목적: Taption 자동화 UI 테스트를 더 정확·다양·빠르게, 그리고 "권한 한 번 허용하면 모든 동작 자동 실행"에
> 가장 가까운 현실 경로를 조사. **특히 "실기기 실터치를 Mac 없이 앱에서"가 iOS 보안모델상 가능한지 1차 출처로 정직 검증.**
>
> - 생성일: 2026-07-11
> - 방법: deep-research(5각도 → 23소스 → 102클레임 → 상위 25개 **3표 적대적 검증** → **22 confirmed / 3 refuted / 0 unverified** → 8 finding).
> - 범위: 네이티브 XCUITest/XCTest + Maestro/Appium/스냅샷 등 대안.

## 핵심 결론 (정직하게)

- ⛔ **"실기기(iPad) 실터치 자동화를 Mac/xcodebuild 없이 앱 단독으로"는 불가능** — `high` (3-0, 7클레임 병합).
  XCUITest·Appium·Maestro **전부** macOS+Xcode 호스트가 **별도 러너 프로세스**(XCUITest `-Runner` /
  `WebDriverAgent-Runner`)를 빌드·설치하고, 그 러너가 기기 내 HTTP 서버(USB 포트포워딩)로 대상 앱을 구동한다.
  **테스트 대상 앱은 자기 UI에 터치를 주입하지 않는다.** Maestro는 실기기 iOS 네이티브 미지원(공식: iOS는 "시뮬레이터
  전체 지원"만); 커뮤니티 패치도 macOS+Xcode CLI+개발자계정 필요. 클라우드 팜(Sauce/BrowserStack)도 macOS 호스트를
  빌려 쓰는 것이라 반례 아님.
- ⛔ 앱이 자기 UI에 터치를 합성하는 유일한 방법은 **비공개 API**(GraphicsServices `GSEvent`, private `UITouch`/`UIEvent`
  필드) — `high` (3-0). **SDK 계약 위반 + App Store 리젝**(Guideline 2.5.1, 바이너리 심볼 스캔). 출시 불가 dead end.
  (2008/2013 코드라 현대 64-bit iOS에서 그대로는 동작도 안 함; "비공개 API로 Mac 없이 된다"는 강한 주장은 **0-3 반증**.)
- ✅ **정직한 경계**: 실터치의 **물리 실행은 반드시 Mac이 서비스**. 앱에서 가능한 것은 **선택·요청·트리거·결과표시**뿐.
  이는 이미 프로젝트 real-touch lane 설계와 **정확히 일치**한다. 이 제약을 우회하는 코드 요구는 정중히 불가함을 설명해야 함.

## A.1 권한 "한 번 허용" (사진·마이크·카메라·알림)

- **시뮬레이터: `xcrun simctl privacy`가 최선 레버** — `medium` (reset 3-0 / `grant all` 형태 0-3 반증).
  `xcrun simctl privacy reset <service> <bundle>`(booted)로 리셋, 서비스명(**photos/camera/microphone/location**)을
  **명시**해 setUp에서 사전 grant → 다이얼로그 없이 결정적 실행. ⚠️ 편의 명령 `simctl privacy booted grant all <bundle>`은
  **반증(0-3)** — `all`은 서비스 인자로 쓰지 말 것. 실기기엔 simctl 등가물 **없음**(결론 1 재확인).
- **네이티브 XCUITest `addUIInterruptionMonitor`는 되지만 플래키** — `high` (3-0). 핸들러가 **알림이 뜰 때가 아니라
  다음 상호작용이 막힐 때** 발동한다(LIFO, 권한마다 모니터 필요, 트리거하려면 `app.tap()`/`swipeUp()` 등 후속 조작 필요).
  iOS 17 SpringBoard 알림은 아예 처리 안 되는 사례 보고 → **simctl 사전허용을 선호**.
- **Appium은 `autoAcceptAlerts`/`autoDismissAlerts`로 일급 처리** — `high` (3-0). 위치·연락처·사진 등 모든 iOS 권한
  팝업 자동 수락/닫기. 단 iOS 13+ 버튼 **3개 이상** 알림은 accept/dismiss 매핑이 뒤집힘. 그리고 이 경로도 **여전히
  Mac 호스트+WDA 러너 필요**(결론 1).

## A.2 다양성 / 커버리지

- **SwiftMonkey(zalando): 랜덤 "몽키" 입력**으로 rare 크래시 스트레스 발굴 — `high` (3-0). 단 XCTest UI 타깃에 통합돼
  **러너 의존**(Mac 제약). 입력 다양성↑이지만 구조적/체계적 커버리지는 아님.
- **swift-snapshot-testing(pointfree): SwiftUI 스냅샷 회귀를 in-process 유닛테스트로** — `high` (3-0). UI 러너·합성터치
  **없이** 시뮬레이터에서 뷰를 이미지로 렌더해 회귀 비교 → **빠르고 플래키 없음**. 단 렌더 외형/상태 검증이지 인터랙션
  플로우는 아님(XCUITest 보완재). Swift Testing 지원(v1.17+).

## A.3 속도

- **build-for-testing / test-without-building(Xcode 8+)** — `high` (3-0). 빌드 **1회**로 `.xctestrun` 생성 → 여러
  `-destination`/시뮬레이터 클론에 배포해 병렬 실행. 이전 실행 타이밍 기반 샤딩(예: CircleCI `--split-by=timings`)으로
  스위트를 균등 분할. → build-once + 병렬 destination + 타이밍 샤딩.

## 반증 3건 (따르지 말 것)

| 주장 | 표결 |
| :-- | :-- |
| `xcrun simctl privacy booted grant all <bundle>`로 전 권한 일괄 허용 | **0-3** (`all` 인자 불가) |
| "러너는 합성터치가 아니라 Accessibility 액션만 프록시한다" | **0-3** (부정확) |
| "비공개 GraphicsServices로 Mac 없이 앱 내 합성터치 가능" | **0-3** |

## 한계 / 미검증 (이번 패스에서 확정 근거 없음 = 반증 아님, 후속 조사 대상)

- **launch argument/환경변수 사전동의 주입**, **deep-link 상태주입**(네비게이션 스킵), **property-based(SwiftCheck)**·
  **model-based UI testing**, **test-plan 병렬 시뮬 클론**, **자동 플래키 재시도**, **EarlGrey/KIF/Firebase Test
  Lab/Fastlane scan** — 이번 검증에서 살아남은 finding 없음(있음직하나 미확인).
- 시간민감: Maestro가 2025-12 기준 실기기 iOS **"내년 공식 지원" 계획** 보도 — 나와도 **Mac 빌드/서명 요구는 안
  사라지고** 서드파티 패치 의존만 줄어듦.

## Taption 적용 (파생 가이드)

1. **자동화 목표를 현실 구조로 이원화**:
   - (a) **콘솔 in-app 자체실행** = XCTest가 아닌 **앱 내부 결정적 하네스**(뷰모델/명령 레벨 + deep-link 상태주입).
     앱 단독·권한 무관·고속. "원탭 → 전부 자동"의 대부분은 여기로 흡수.
   - (b) **실터치 XCUITest** = **Mac 구동 필수**. 앱은 (b)의 **선택·요청·트리거·결과표시**만. (프로젝트 real-touch lane과 일치)
2. **권한 원큐**: 시뮬레이터 CI는 setUp에서 `simctl privacy grant` **서비스명 명시**(photos/microphone). 실기기는 최초
   1회 수동 허용 후 **권한 리셋을 피하면 재프롬프트가 안 뜬다**(원큐 유지).
3. **다양성 저비용 추가**: **SwiftMonkey 스모크**(크래시 헌팅) + **swift-snapshot-testing**(자막/에디터 뷰 회귀).
   특히 스냅샷은 러너 없이 **유닛 속도** → 도입 ROI 최고.
4. **속도**: `build-for-testing` 1회 + 병렬 destination/시뮬 클론 + 타이밍 샤딩. 플래키는 재시도보다 **안정 셀렉터
   (accessibility id) + 상태주입**으로 근본 감소.

## 출처 목록 (부록 A)

| 출처 | 품질 | 각도 |
| :-- | :-- | :-- |
| [Appium XCUITest real devices](https://appium.readthedocs.io/en/latest/en/drivers/ios-xcuitest-real-devices/) | primary | 실기기·Mac 필요성 |
| [maestro-ios-device (GitHub)](https://github.com/devicelab-dev/maestro-ios-device) | primary | 실기기·Mac 필요성 |
| [Maestro supported platforms](https://docs.maestro.dev/get-started/supported-platform/ios) | primary | 실기기·Mac 필요성 |
| [Maestro on real iOS (Requestly)](https://requestly.com/blog/maestro-testing-on-real-ios-devices/) | blog | 실기기·Mac 필요성 |
| [Fundamentals of XCUITest (Tauk)](https://medium.com/tauk-blog/fundamentals-of-xcuitest-7dcbc23c4ee) | blog | 러너 아키텍처 |
| [Synthesizing touch (Cocoa With Love)](https://www.cocoawithlove.com/2008/10/synthesizing-touch-event-on-iphone.html) | blog | 비공개 API 터치주입 |
| [Faking touch events (lazerwalker)](https://blog.lazerwalker.com/objective-c/code/2013/10/16/faking-touch-events-on-ios-for-fun-and-profit.html) | blog | 비공개 API 터치주입 |
| [Handling system alerts (Use Your Loaf)](https://useyourloaf.com/blog/handling-system-alerts-in-ui-tests/) | blog | 권한 자동수락 |
| [XCTest alerts & permissions (Akhmat S.)](https://medium.com/@akhmat-s/xctest-interaction-with-ios-alerts-and-permissions-in-ui-testing-c800bb94983d) | blog | 권한 자동수락 |
| [How to test permissions (Mobot)](https://www.mobot.io/blog/how-to-test-permissions-on-ios) | blog | simctl privacy |
| [Appium autoAccept/Dismiss (BrowserStack)](https://www.browserstack.com/docs/app-automate/appium/advanced-features/handle-permission-pop-ups) | secondary | 권한 자동수락 |
| [SwiftMonkey (GitHub)](https://github.com/zalando/SwiftMonkey) | primary | 다양성(몽키) |
| [swift-snapshot-testing (GitHub)](https://github.com/pointfreeco/swift-snapshot-testing) | primary | 다양성(스냅샷) |
| [SwiftCheck (GitHub)](https://github.com/typelift/SwiftCheck) | primary | 다양성(property-based) |
| [XCUITest parallel execution (CircleCI)](https://circleci.com/blog/xcuitest-parallel-execution/) | blog | 속도·병렬 |
| [Parallelism / faster jobs (CircleCI docs)](https://circleci.com/docs/guides/optimize/parallelism-faster-jobs/) | primary | 속도·샤딩 |
| [Launch arguments for UI tests (polpiella)](https://www.polpiella.dev/configuring-ui-tests-with-launch-arguments) | blog | 속도·상태주입 |
| [Re-running flaky XCUI tests (XCBlog)](https://medium.com/xcblog/stabilizing-ios-ci-by-re-runing-flaky-xcui-tests-fd202525263f) | blog | 플래키 재시도 |
| [Maestro vs Appium 2025 (devicelab)](https://devicelab.dev/blog/maestro-vs-appium-2025) | blog | 프레임워크 비교 |

<sub>통계: 5각도 · 23소스 fetch · 102클레임 → 25검증(22 confirmed / 3 refuted / 0 unverified) · 종합 8 finding · 105 agent calls.</sub>

---
---

# 부록 B — 통합 실행 액션 아이템 (우선순위순)

> 본문(성능)과 부록 A(테스트 자동화)의 검증된 finding에서 **바로 실행 가능한 작업만** 뽑아 우선순위로 통합.
> 각 항목: 근거(§finding) · owner 컴포넌트(라인 생략, `term_mapping.md`/`CODEMAP.md` 확인) · 검증법.
> 실제 구현·기기검증은 Dex 레인, 순수 로직·정책·테스트는 KPD 레인(app-visible 문구는 영어 유지).

## P0 — 저비용·고효과 (먼저)

- [ ] **export/transcode/STT 큐 QoS 낮추기** (§4.1) — dispatch 큐 QoS를 Utility/Background로 → 효율(E)코어, 발열·전력↓.
      owner: `AV1HEVCTranscodingService`, export 렌더러, WhisperKit 실행 경로. 검증: 발열/전력 프로파일 + 기능 회귀.
- [ ] **swift-snapshot-testing 도입** (부록 §A.2) — 자막/에디터 핵심 뷰 스냅샷 회귀. 러너 없는 유닛 속도, 플래키 0.
      owner: `TaptionTests/UI`, `SubtitleEditorPanelView`·`VideoTimelinePanels` 뷰. 검증: 시뮬레이터 유닛 실행.
- [ ] **hitch-ratio 회귀 게이트** (§5.1) — 기존 `PerfSignpost`(os_signpost)에 `XCTOSSignpostMetric`+`animationBegin`
      추가, 기준 `<5ms/s`·`<45FPS`=결함. 검증: 성능 테스트 리포트.
- [ ] **시뮬레이터 권한 원큐** (부록 §A.1) — CI setUp에서 `xcrun simctl privacy grant` **서비스명 명시**(photos/microphone).
      ⚠️ `grant all` 금지(반증). 검증: 권한 다이얼로그 없이 전체 스위트 완주.

## P1 — 핵심 개선

- [ ] **`ContentViewModel` 관찰의존 per-segment 분리** (§1.4) — 세그먼트 컬렉션 전체 `@Observable` 의존을 per-item
      뷰모델로 쪼개 body 재평가 대량 재실행 제거. `C114 dense reducer`를 idle/fit-zoom drag까지 확장.
      owner: `ContentViewModel`, `VideoTimelinePanels`, `TimelineSubtitleSegmentVisuals`. 검증: Instruments SwiftUI instrument.
- [ ] **스크럽 시간동기 = CADisplayLink 감사** (§1.1) — periodic observer를 coarse 표시로만 쓰는지 확인, 플레이헤드는
      visual clock. owner: `PlaybackRefreshClock`/`PlayheadVisualState`/`TimelinePlayheadView`. 검증: 스크럽 p95 os_signpost.
- [ ] **대용량 비디오 피크 메모리 실측** (§2.3) — AV1/HEVC 로드·AVAssetReader 경로 피크 메모리, `AVAsset.metadata` 반복
      접근 회피. (13GB/KPD-053와 인접) owner: AV1 transcoder, `PhotoLibraryVideoPlaybackPipeline`. 검증: Allocations/Leaks.
- [ ] **자동화 이원화 확정** (부록 §Taption 적용) — (a) 앱내 결정적 하네스(뷰모델/명령 + deep-link 상태주입) / (b) 실터치
      XCUITest=Mac 구동. 앱은 (b)의 선택·트리거·결과표시만. **Mac 없는 실터치 완주는 불가**(우회 코드 요구 시 불가 설명).

## P2 — 후속

- [ ] **큰 리스트 `List` 전환 검토** (§1.5) — 자막 에디터 행/타임라인 대량 세그먼트가 `LazyVStack`이면 `List`(셀 재사용).
- [ ] **export 트랙 병렬화** (§3.2) — 오디오·비디오 트랙별 직렬 큐 + 단일 dispatch group. owner: export 렌더러.
- [ ] **`ProcessInfo.thermalState` 훅** (§4.2) — Serious부터 transcode/export/필터/프레임레이트 스케일다운.
- [ ] **런치 400ms/dyld 감사** (§2.1–2.2) — 지연초기화, 미사용 프레임워크·`dlopen` 제거. owner: `TaptionApp`.
- [ ] **VideoToolbox HW 경로 확인** (§3.1) — transcode가 HW 경로인지, SW 폴백 빈도 로깅.
- [ ] **SwiftMonkey 스모크** (부록 §A.2) — 랜덤 입력 크래시 헌팅(러너 의존, Mac 레인).
- [ ] **build-for-testing + 병렬/샤딩** (부록 §A.3) — 빌드 1회 → 병렬 destination/시뮬 클론 + 타이밍 샤딩.

## 미검증(후속 조사 필요, 반증 아님)

launch-arg/deep-link 상태주입, property/model-based testing, test-plan 병렬 시뮬 클론, 자동 플래키 재시도,
Firebase Test Lab/BrowserStack, 실기기 메모리 상한 — 이번 리서치 패스에서 확정 근거 없음.

<sub>범례: §N = 본문 finding, 부록 §A.n = 부록 A finding. `[ ]`는 미착수. 실행 시 owner 라인은 `CODEMAP.md`로 확인.</sub>
