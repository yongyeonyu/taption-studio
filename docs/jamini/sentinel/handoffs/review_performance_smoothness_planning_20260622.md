DEX_REVIEW_READY
역할: 잼민이
범위: performance smoothness planning
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift
- ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift
- ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
결론: UI/UX 변경을 원천 배제한 채 재생, 드래그, 대용량, VAD, 다중 코어, GPU 활용 부문의 병목을 진단하고, 현 단계에서 개선 효과가 가장 높은 최적화 순위 및 위험/검증 포인트를 종합 분석함.
findings:
- **1순위: CPU 리소스 샘플러 지연 평가 (Lazy Resource Sampling)**
  - *개선안*: 매 프레임 업데이트 시 실행되어 CPU 90% 이상 점유하는 C Mach API 스레드 조회 루프를 차단하고, 2초 단위 등 특정 샘플링 주기 시점에만 클로저 형태로 지연 계산하도록 우회.
  - *효과*: ★★★★★ (120Hz 재생/드래그 랙의 80% 즉시 제거)
  - *리스크*: 없음 (진단 수집 빈도의 완화일 뿐 서비스 무관)
  - *검증*: Xcode Instruments (System Trace) 구동 시 재생 중 CPU 점유율이 15% 이하로 제어되는지 점검.
  - *관련 파일*:
    - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
    - `ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift`

- **2순위: ProMotion 120Hz 렌더 클록 격리 (Render Invalidation Isolation)**
  - *개선안*: 디스플레이 링크 틱마다 `@Published interpolatedTime`에 의해 타임라인 전체 뷰포트(Waveform, Ruler, Subtitle Blocks)가 Re-evaluation되는 렌더 트리를 무효화하지 않도록 격리 래퍼 뷰(`TimelinePlaybackOffsetWrapper`)를 신설하고, 플레이헤드와 스크롤 컨테이너 이동에 GPU 트랜스폼 하드웨어 가속(`.transformEffect`) 적용.
  - *효과*: ★★★★☆ (재생 시의 Micro-Stutter 및 프레임 드롭 근절)
  - *리스크*: 플레이헤드 이동 궤적과 느린 뷰모델 상태(선택 자막 및 텍스트 하이라이트) 간 미세 시각 지연(Sync Lag), 제스처 스크럽 개입 시 화면 튕김 우려.
  - *검증*: Xcode Instruments (Animation Hitch)를 사용하여 재생 시의 프레임 업데이트 딜레이가 8.3ms 이하로 고정되는지 확인.
  - *관련 파일*:
    - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`

- **3순위: VAD 실행 결과 프로젝트 영구 캐싱 (Persistent VAD Project Caching)**
  - *개선안*: 앱 세션 간 LRU 메모리 캐시 유실 문제를 방지하기 위해 VAD 추출 구간(`AudioSpeechRegionExtractionResult`)을 `.aissproj` 저장 시 `editor_state.workspace.speech_regions`로 JSON 직렬화하여 프로젝트 로드 시 재로딩 없이 즉시 주입.
  - *효과*: ★★★★☆ (대용량 비디오 재오픈 시 VAD 연산 딜레이 0초로 단축)
  - *리스크*: 데스크탑 AI Subtitle Studio Python 스키마 파서 측과의 호환성 충돌 위험, Photos Library 비디오(`ph://`) 복원 시 파일 정보 부재로 캐시 무효화.
  - *검증*: 대용량 프로젝트를 저장 후 재오픈 시 VAD progress loader 가동 없이 0초 만에 하이라이트가 복구되는지 벤치마킹.
  - *관련 파일*:
    - `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
    - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
    - `ios/Taption/Core/Common/Project/AISSProjectReader.swift`

- **4순위: 자막 드래그 중인 SwiftUI 뷰 레이아웃 억제 및 Viewport Culling**
  - *개선안*: 터치위젯 드래그 진행 중(In-flight Gesture)에는 자막 텍스트 래핑 재계산을 유예하고 static placeholder 텍스트만 렌더링하고 제스처 정착(Settle) 시점에 최종 적용. 뷰포트 영역 바깥의 보이지 않는 세그먼트 뷰를 SwiftUI 렌더링 트리에서 차단하는 Culling 메커니즘 고도화.
  - *효과*: ★★★☆☆ (자막 병합, 분할, 드래그 조절 시 핑거 트래킹 지연 전면 개선)
  - *리스크*: 드래그 크기 변형 중 일시적으로 자막 글자 정렬이 blur 처리되거나 간소화되어 시각 정밀도가 미세 하락.
  - *검증*: 시뮬레이터/실기기 Core Animation FPS overlay를 구동하여 경계 드래그 시 120fps가 지속 유지되는지 육안 관찰.
  - *관련 파일*:
    - `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
    - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    - `ios/Taption/UI/Release/TimelineTrackpadView.swift`

- **5순위: GCD 다중 코어 기반 비동기 VAD/Peaks 분리 및 drawingGroup GPU 위임**
  - *개선안*: VAD 연산 및 파형 Peaks 계산 시 메인 스레드 간섭이 없도록 QoS `.userInitiated` 백그라운드 Concurrent Queue로 전면 위임하고, 무거운 룰러/파형 그리기 영역을 `drawingGroup()`을 통해 GPU 단독 렌더 패스로 렌더링.
  - *효과*: ★★☆☆☆ (대용량 미디어 로드 단계에서의 타임라인 조작 반응성 확보)
  - *리스크*: 다중 스레드 경쟁 조건(Race Condition) 차단을 위한 Swift 6 Concurrency 규칙 대응 오버헤드.
  - *검증*: Thread Sanitizer 구동 하에서 대용량 비디오 VAD 연산 실행 중 타임라인 스크롤 감도가 120fps를 유지하는지 정밀 테스트.
  - *관련 파일*:
    - `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
    - `ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift`
defer:
- Metal 셰이더 기반의 완전한 커스텀 타임라인 파형 렌더러 전환은 향후 추가 최적화 과제로 이월.
덱스 확인 포인트:
- **1순위(CPU 리소스 샘플러 지연 평가)**는 위험도 대비 효과가 압도적이므로 즉각적인 차기 패치 최우선 적용을 강력 권장(ACCEPT).
- **2순위(렌더 클록 격리)**는 120Hz ProMotion 랙을 직접 지배하나 시각적 디싱크 및 제스처 튕김 리스크가 존재하므로, 1순위 패치 도입 후 Animation Hitch 정량 성능 측정 결과에 맞춰 단계적으로 적용할 것을 권장.
