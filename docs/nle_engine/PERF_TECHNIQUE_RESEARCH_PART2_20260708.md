# Performance Technique Research — Part 2 (심화·보완, 2026-07-08)

**작성:** 크피디 (2차 웹 리서치 3-lane 병렬 종합). Part 1(`PERF_TECHNIQUE_RESEARCH_20260708.md`)과 **무중복** 보완.
**성격:** 읽기전용 리서치 → ACTION_ITEMS 후보. 제품 소스 미수정. 적용은 Dex 렌더-코어 + device proof.

> Part 1이 얕게 다룬 축을 심화: **자막/텍스트 렌더링(Taption 특화)**, **AVFoundation/VideoToolbox 재생·디코드 내부**,
> **Swift 동시성/backpressure**, **메모리/써멀/전력 거버넌스**, **타임라인 자료구조·undo**, **자동 perf 계측·CI 게이트**, **엔진 teardown**.

## 매핑 범례 (Part 1 연속)
`[text]` 자막/텍스트 렌더 · `[preview]` 비디오 프리뷰 파이프라인 · `[scrub]` 스크럽 지연/디코드 · `[concur]` 동시성 파이프라인 ·
`[backpressure]` · `[mem]` 메모리압박 · `[thermal]` · `[data]` 타임라인 자료구조/undo · `[ci]` perf CI 게이트 · `[field]` 필드 메트릭 ·
`[signpost]` 계측 · `[gpu]` GPU 합성 · `[engine]` 엔진 아키텍처.

---

## H. 자막/텍스트 렌더링 (Taption 특화 — Part 1 미커버)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| H1 | **CTFramesetter/CTLine·attributed string 캐시·재사용** | framesetter/typeset가 비싼 단계. per-label CTLine을 인스턴스 보관, `draw`에서 재빌드 금지. 스크롤/zoom은 재-타입셋 없이 transform만. | `[text]` | Low | CoreText docs, cocoanetics |
| H2 | **TextKit2 뷰포트 레이아웃(화면 fragment만)** | `NSTextViewportLayoutController`가 가시 fragment만 레이아웃. 긴 자막 트랙 스크롤의 핵심. iOS16+. | `[text]` | Med | WWDC21 10061 / WWDC22 10090 |
| H3 | **SDF/MSDF 글리프 아틀라스(Metal, burn-in)** | CoreText로 글리프를 거리장 아틀라스에 1회 베이크, 프래그먼트 셰이더 `smoothstep`로 어떤 배율에도 ~1px 선명. 폰트 크기 무관 상수 메모리, per-frame 래스터화 0. | `[preview][text][gpu]` | High | metalbyexample, msdfgen |
| H4 | **CATextLayer vs CoreImage text vs Metal 선택** | CATextLayer(평문/attributed, ~<5ms, 최저비용) → CoreImage(효과 풍부, CPU/GPU↑, 약한 iPad 4K HDR서 드롭) → Metal/SDF(효과+zoom 선명 상한). export burn-in은 `AVVideoCompositionCoreAnimationTool`로 동일 CATextLayer 오프라인. | `[preview][text]` | Low→High | CATextLayer docs |
| H5 | **정적 자막 라벨 1회 래스터(shouldRasterize/CGImage 텍스처 캐시)** | translate/scale만 하는 캡션은 (text,style,width) 키로 1회 렌더 후 이동/스케일. **매 프레임 변하면 오히려 악화 → content-stable 게이트.** | `[text]` | Low | iOS perf cheatsheet |
| H6 | **SwiftUI 자막 트랙: 재활용 컨테이너 + Equatable + Canvas/drawingGroup** | 긴 트랙엔 `List`(셀 재활용)가 LazyVStack보다 120fps 유지. row `.equatable()`로 diff=바이트비교. 밀집 글리프는 `Canvas`/`drawingGroup`로 1 텍스처(단 단순 계층엔 악화, hit-test 손실). | `[text]` | Low-Med | jacobstechtavern, HackingWithSwift |

## I. 비디오 프리뷰 / AVFoundation·VideoToolbox 디코드

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| I1 | **AVPlayerItemVideoOutput + CADisplayLink pull** | 매 틱 `hasNewPixelBuffer`→`copyPixelBuffer`. AVPlayer 오디오/트랜스포트 유지하며 비디오+자막을 직접 Metal 합성. 프레임 드롭으로 sync 유지. | `[preview]` | Med | AVBasicVideoOutput, img.ly |
| I2 | **zero-copy CVPixelBuffer→MTLTexture (CVMetalTextureCache)** | 디코더 IOSurface를 복사 없이 MTLTexture로 래핑, 캐시가 리소스 재활용. GPU 완료까지 CVMetalTexture 유지(completedHandler서 release). 디코드 프레임↔자막 합성 seam. | `[preview][scrub]` | Low-Med | WWDC20 10090 |
| I3 | **AVAssetReader 튜닝(no-copy·네이티브 포맷·random access)** | `alwaysCopiesSampleData=NO`, 디코더 네이티브 픽셀포맷(숨은 VTPixelTransfer 회피), `supportsRandomAccess`+`resetForReadingTimeRanges`로 리더 재생성 없이 스크럽. 단 실시간 보장 아님→프리버퍼. | `[scrub]` | Med | AVAssetReader docs, WWDC20 10090 |
| I4 | **VTDecompressionSession 직접 디코드(async·HW·다중 세션)** | 압축 CMSampleBuffer를 async HW 디코드, 스크럽이 필요한 프레임만. look-ahead용 2nd 세션. output handler 블록 금지. | `[scrub]` | High | VideoToolbox docs |
| I5 | **AVSampleBufferDisplayLayer + RenderSynchronizer** | 디코드 프레임을 enqueue, `AVSampleBufferRenderSynchronizer` timebase로 `setRate`. 프레임정확 저지연 프리뷰·step·reverse(역순 enqueue). Metal PiP 유일 지원 경로. | `[preview][scrub]` | High | AVSampleBufferDisplayLayer docs |
| I6 | **zero-tolerance seek + seek coalescing(chase)** | 프레임정확엔 `tolerance=.zero`. 비싸므로 `chaseTime`+`isSeekInProgress`로 최신 target만 재발행. 표준 AVPlayer 경로 최저노력 win(단 long-GOP HEVC선 느림). | `[scrub]` | Low | AVPlayer seek docs |
| I7 | **AVSampleBufferGenerator/AVSampleCursor(프레임정확 step/reverse)** | decode-order 커서로 결정론적 forward/back step, generator로 정확 프레임 생성. 반복 full seek 대신. long-GOP는 선행 키프레임 포함 필요. | `[scrub]` | Med-High | WWDC20 10090 |
| I8 | **압축샘플 추출 + on-demand 디코드(보이는 것만)** | `outputSettings:nil`로 압축 CMSampleBuffer 싸게 읽어 인덱싱, 스크럽 위치 프레임만 VTDecompressionSession에. 클립 길이 무관 스크럽 지연 평탄. | `[scrub]` | High | WWDC20 10090 |

## J. Swift 동시성 (렌더/디코드 파이프라인)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| J1 | **actor-work 배칭(핫패스 hop 제거)** | 매 프레임 executor hop=컨텍스트 스위치. 한 번 hop해 배치 디코드/캐시 후 완성 배치를 @MainActor로. Swift 6.2 default main-actor isolation으로 hop 가시화. | `[concur]` | Med/Low | avanderlee, hackingwithswift |
| J2 | **`assumeIsolated`(동기 vsync/디코드 콜백)** | CADisplayLink/VT 디코드 콜백은 동기·await 불가. `MainActor.assumeIsolated`로 Task hop 없이 격리 상태 접근(잘못된 executor면 trap). | `[concur]` | Low/Low-Med | SE-0423 |
| J3 | **watermark backpressure(SE-0406)** | `AsyncStream.BackpressureStrategy.watermark(low:high:)`. high서 producer suspend, low로 drain 시 재개. 빠른 디코드/120Hz 틱이 느린 소비자 flood 방지, 메모리 bounded. | `[backpressure]` | Med/Low | SE-0406 |
| J4 | **MPSC bounded async channel** | `MultiProducerSingleConsumerAsyncChannel`(size-aware watermark: 4K 프레임을 자막 이벤트보다 무겁게). 다중 feeder(디코드/썸네일/파형/자막)→1 compositor. | `[backpressure][concur]` | Med | swift-async-algorithms 0016 |
| J5 | **`OSAllocatedUnfairLock<State>` 단일슬롯 mailbox** | 값을 락 저장소에 보관, `withLock{ $0=new }` 몇 명령. 동기 호출부·hop이 측정될 만큼 뜨거운 곳 권장. producer가 최신 playhead 덮고 consumer가 최신 읽기(큐·per-tick 할당 0). | `[concur]` | Low/Med (critical section 최소) | bleepingswift |
| J6 | **lock-free atomic 단일슬롯/더블버퍼(Swift Atomics)** | `UnsafeAtomic`로 불변 프레임/스냅샷 포인터·인덱스 원자 발행. 더블/트리플버퍼: writer가 back 채우고 인덱스 원자 스왑, reader 무블록·무tear. | `[concur][backpressure]` | Med-High (ABA/ordering 주의) | swift atomics |
| J7 | **구조적 prefetch: N-ahead 디코드·scrub 취소·우선순위** | `withTaskGroup`가 playhead 앞 N 디코드, scrub 시 group 취소로 in-flight 전파(단 `Task.isCancelled` 체크포인트 필수). scrub=`.userInitiated`/prefetch=`.utility`. | `[concur]` | Med/Low | WWDC21 10134 / WWDC23 10170 |

## K. 메모리 / 써멀 / 전력 거버넌스

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| K1 | **GCD 메모리압박 dispatch source** | `makeMemoryPressureSource([.warning,.critical])` 백그라운드 큐, UIKit warning보다 조기·세분. warning→prefetch/원거리 썸네일 축소, critical→프레임캐시·풀 flush. | `[mem]` | Low | DispatchSource docs |
| K2 | **`os_proc_available_memory` + increased-memory-limit entitlement** | jetsam 한계까지 남은 바이트 폴링해 캐시 자기조절. `increased-memory-limit`+`extended-virtual-addressing`로 4K 프로젝트 상한 확장(보장은 아님). | `[mem]` | Low | Apple forums |
| K3 | **`NSCache`+purgeable memory 자동 eviction** | `NSCache`(totalCostLimit=디코드바이트, 압박 시 자동 purge, thread-safe). `NSPurgeableData` begin/endContentAccess로 미사용 즉시 회수. 썸네일/파형 캐시. | `[mem]` | Low | antongubarenko |
| K4 | **CVPixelBufferPool + CVMetalTextureCache 재활용** | 릴리즈된 버퍼 IOSurface가 풀로 복귀(malloc/free churn 제거), 텍스처 캐시가 재바인딩 skip. 해상도당 1 풀 → 4K 재생 할당 평탄. | `[mem][gpu]` | Med | WWDC20 10090 / WWDC14 513 |
| K5 | **ImageIO 다운샘플(필름스트립 썸네일)** | `CGImageSourceCreateThumbnailAtIndex`+`kCGImageSourceThumbnailMaxPixelSize`로 타깃 크기 직접 디코드(풀해상 비트맵 미생성, ~85% 절감). 화면 px로만. | `[mem][text]` | Low (다운샘플 CPU는 off-main) | swiftsenpai |
| K6 | **써멀·저전력 적응 down-clock** | `thermalStateDidChange` 사다리: fair/serious→prefetch·프리뷰 해상도·애니 rate 축소, critical→비필수 디코드 정지. LPM 120→60Hz면 `preferredFrameRateRange`·스크럽 cadence 하향. | `[thermal]` | Low | ProcessInfo docs |
| K7 | **jetsam 회피(per-process-limit/vm-pageshortage)** | resident set 상한(프레임캐시를 `os_proc_available_memory` 기준), 백그라운드 시 GPU/디코더 해제, 4K 프레임은 UIImage 대신 IOSurface/풀 버퍼+불변 스냅샷 보유. | `[mem]` | Med | jetsam docs |

## L. 타임라인 자료구조 / undo

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| L1 | **interval tree(구간 overlap 쿼리)** | max-endpoint augmented BST, `[a,b]` 겹치는 구간 O(log n+k), insert/delete O(log n). "현재 스크롤 창 [t0,t1]에 보이는 클립/자막" 컬링. | `[data]` | Med | intervaltree refs |
| L2 | **segment tree(점 stabbing 쿼리)** | 점 p 포함 세그먼트 O(log n+k)+범위 무효화. 탭/playhead x 아래 클립·자막 히트테스트를 트랙 수 무관 log time. | `[data]` | Med/Low | cp-algorithms |
| L3 | **정렬배열+이진탐색(더 단순 기본)** | 트랙당 start로 정렬, 창 경계 이진탐색+전방스캔. 캐시 지역성·코드 단순성 우수(비겹침 트랙엔 트리보다 실전 우위). **트리 전에 이것부터.** | `[data]` | Low | 비교 refs |
| L4 | **persistent/구조공유 불변 모델(싼 undo 스냅샷)** | swift-collections `TreeDictionary`/`TreeSet`(CHAMP): 편집 시 root→edit 경로만 복사·나머지 공유. 값 시맨틱, O(log n) 편집, undo=이전 불변 버전 참조 유지(스레드 무락 읽기). 타임라인이 이미 불변값이라 컬렉션만 교체. | `[data]` | Med/Low | swift-collections 1.1 |

## M. 자동 perf 계측 / CI 회귀 게이트 (Part 1 G1을 기계검증화)

| # | 기법 | 메커니즘 | 매핑 | 노력/위험 | 출처 |
|---|------|----------|------|-----------|------|
| M1 | **`XCTest measure(metrics:)` 4종(Clock/CPU/Memory/Storage)** | 스크럽/스크롤 틱 hot path를 `measure([XCTClockMetric(),XCTCPUMetric()])`. **CPU instructions delta**가 "body 재평가+서명 재빌드" 비용의 최선 프록시. 베이스라인은 device-UUID 바인딩→**고정 실기기** 필수. | `[ci]` | Low-Med/Med | XCTMetric docs |
| M2 | **`XCTOSSignpostMetric` 애니메이션 메트릭(히치→red/green)** | signpost 인터벌 측정이 hitch-time ratio·frame rate·frame count 산출. `.scrollDraggingMetric`/`.customWithName`. **Release·실기기·스크린샷/coverage off.** UITest가 스크럽 구동 → p95 히치 fail-closed. | `[ci][frame-drop]` | Med/Med | XCTOSSignpostMetric, WWDC20 10077 |
| M3 | **히치 정의·임계 상수** | hitch time ratio=hitch time/interval, **hitch-ms/s**. **<5=양호, 5–10=조사, >10=UX 저해.** Render Loop=Commit→RenderPrepare→RenderExecute. "body 재평가 fan-out"=commit 히치, Metal 과부하=render 히치 → SwiftUI vs GPU 어디를 고칠지 구분. | `[ci]` | Low/Low | Apple hitches docs |
| M4 | **`OSSignposter` 인터벌 계측(4 hot 경계)** | `beginInterval`/`endInterval` 토큰으로 (1)body 재평가 (2)서명 재빌드 (3)per-tick Task hop (4)display-link apply 계측. 미캡처 시 near-zero → 출시코드 유지. Instruments(dev)+XCTOSSignpostMetric(CI) **1회 계측 2회 측정.** | `[signpost]` | Low | OSSignposter |
| M5 | **MetricKit 필드 메트릭** | `MXAnimationMetric.scrollHitchTimeRatio`(M3와 동일 지표를 실사용자 fleet서), `MXAppResponsivenessMetric.histogrammedApplicationHangTime`(hang 히스토그램), `MXAppLaunchMetric`. 랩 게이트로 실기기 증명 + fleet로 유지 증명(base iPad vs Pro ProMotion). | `[field]` | Low-Med | MetricKit docs |
| M6 | **CADisplayLink timestamp-delta 프레임드롭(+맹점)** | 델타>nominal duration=드롭. **맹점: GPU 합성 과부하는 콜백이 정시 발화→60/120 오보고.** 메인스레드 드롭만 봄. 그래서 Metal 프리뷰(C6/D7)를 이것만으론 게이트 금지 → M2/M3와 병행. | `[frame-drop]` | Low/Low-Med | CADisplayLink docs, Tech Talk 10855 |
| M7 | **fail-closed CI 실무(분산 규율)** | XCTest perf는 outlier多, XCTMemoryMetric은 XCUIApplication서 0. 레시피: 고정 실기기·Release·sanitizer/coverage/screenshot off·warm-up throwaway·**median/p95+tolerance band**로 게이트(auto stddev 베이스라인 회피). `.xcresult` 파싱해 p95 히치≤임계 & CPU-instr≤baseline×(1+ε). | `[ci]` | Med/Med | chimehq, WWDC20 10077 |

## N. 엔진 teardown / GPU 합성 아키텍처 (Part 1 C6/C7/D5/D7/F4 근거)

| # | 사례 | 메커니즘 | 매핑 | 출처 |
|---|------|----------|------|------|
| N1 | **Procreate Valkyrie/Silica(Metal-native, ~9ms 입력→photon)** | 손으로 쓴 64-bit Metal-native 엔진, 범용 UI-diff 프레임워크 밖에서 인터랙티브 경로 소유. 16k 캔버스 zoom/pan 반응. → 스크럽 입력-photon 목표 ~9ms, C3/C6(SwiftUI 밖 retained Metal/CALayer surface) 방향 검증. | `[engine]` | macstories |
| N2 | **TBDR memoryless target+programmable blending+triple buffer** | 애플 GPU=타일기반. memoryless 타깃(RAM 백업 0), programmable blending으로 패스 병합(중간 텍스처 RAM 왕복 제거), per-frame 유니폼 트리플버퍼. → D7 자막·오버레이를 **1패스**로 video+overlay 합성, 중간=memoryless. | `[gpu]` | heinapurola |
| N3 | **Metal for Pro Apps: MTLHeap·aliasing·decode-ahead·shared events** | heap 1회 할당·aliasing(비겹침 transient 재사용), **10프레임 decode-ahead**로 GPU 대기 제거, MTLSharedEvent로 큐간 동기. → D5/F2 prefetch의 GPU측 쌍, per-frame 합성 scratch를 heap aliasing으로(per-tick 할당 제거). | `[gpu][engine]` | WWDC19 608 |
| N4 | **Kdenlive+Movit GPU 필터 체인(교훈)** | Movit=GLSL 필터 체인을 셰이더 패스로 fuse. 단 앱이 GL 컨텍스트 소유·체인 병렬 렌더 불가. → 자막/효과 스택을 **1 셰이더 체인**으로 fuse, 컨텍스트는 단일 소유자(Dex)·직렬. | `[gpu][engine]` | mltframework |
| N5 | **GStreamer glvideomixer: 전용 GL 스레드+GstGLMemory zero-copy** | 모든 GL 호출을 단일 전용 스레드로 마샬, 프레임=GPU 텍스처(GstGLMemory), CPU 왕복은 dirty flag lazy. glvideomixer가 GPU-resident 합성. → Taption 프리뷰 정석: 전용 GPU 큐 1개, 디코드=CVMetalTextureCache 텍스처, export 전 CPU 복사 없음. | `[gpu][engine]` | gstreamer docs |
| N6 | **DaVinci Resolve: Metal + MPSGraph ML 오프로드** | 컬러/FX=Metal, ML(Magic Mask·optical flow)=MPSGraph/Neural Engine으로 render 큐 밖. → 온디바이스 ML(자막 타이밍/세그멘테이션)은 MPSGraph/ANE에, compositor엔 텍스처로만 → commit/render 히치 안 됨. | `[engine][gpu]` | WWDC19 608 |
| N7 | **CapCut export: split-GOP 병렬 인코딩** | 타임라인을 독립 GOP/씬으로 분할·병렬 렌더+인코드·재정렬 stitch. **각 세그먼트가 frame-range의 결정론적 함수**여야. → F4(결정론적 frame-number 클록) 완성 시 export를 프레임범위로 샤딩해 다중 VideoToolbox 세션 병렬. | `[engine]` | banuba, nvidia |

---

## Taption ROI (measurement-first, "provable + protected")

1. **1회 계측(M4)**: `OSSignposter`를 audit 4 hot 경계에. Instruments(dev)+XCTOSSignpostMetric(CI) 공용 어휘.
2. **CI 게이트(Python 게이트 옆)**: M2(히치 p95, M3의 5/10ms/s 상수 fail-closed)+M1(스크럽 틱 XCTCPUMetric), **고정 실기기**·M7 분산규율·`.xcresult` 파싱.
3. **필드 검증(M5)**: MetricKit `scrollHitchTimeRatio`·`histogrammedApplicationHangTime`로 A/B/C 클러스터 fix가 fleet서 유지 증명.
4. **GPU 맹점(M6)**: CADisplayLink 드롭카운터는 메인스레드용, Metal 프리뷰는 M2/M3 병행 필수.
5. **자막/재생(H·I)**: H1+H5+H4(CATextLayer)+I6(seek coalescing)로 즉시 win → I1+I2(Metal 프리뷰 합성) → H2/H6(트랙 스크롤). 상한: H3(SDF)·I4/I5/I7/I8(커스텀 디코드).
6. **동시성/메모리(J·K)**: J5(mailbox)+J1(actor 배칭)+J7(prefetch 취소) / K1+K5+K6(압박·다운샘플·써멀) 저위험 조기.
7. **자료구조(L)**: L3(정렬배열) → L1/L2(트리) → L4(TreeDictionary undo).
8. **엔진(N)**: Dex 렌더-코어. E2(1패스 memoryless)·E3(decode-ahead+heap)·E5(전용 GPU 스레드)·E7(F4 샤딩 export)이 C6/C7/D5/D7/F4의 기계적 근거.

**경계**: 대부분 Dex 렌더-코어 + device proof. M1–M7은 KPD가 CI 게이트로 소유 가능(고정 실기기 필요). 벤치 `analyze_reactive_body_reeval_cost.py`가 그 검증 축.
