DEX_REVIEW_READY
역할: 한결
범위: playback render hitch next patch
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift
- ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift
결론: 최근 iPad 120Hz 재생 환경에서 보고된 CPU 99~101% 폭증 및 렌더링 프레임 드롭(timeline_playback_render_frame_drop) 현상의 핵심 원인을 분석하고, UI/UX 변경 없이 메인 스레드 부하와 상태 발행(Publish) 오버헤드를 대폭 축소할 수 있는 구체적인 위험/권장 패치를 도출함.
findings:
- **1. 매 프레임 리소스 샘플링으로 인한 시스템 콜 오버헤드 (치명적 병목)**
  - *원인*: `ContentViewModel+Playback.swift`에서 `samplePlaybackPerformanceIfNeeded`를 매 디스플레이 갱신(120Hz 재생 중 초당 120회)마다 호출함. 이때 `playbackResourceSampler()` 호출이 인자 평가로 인해 즉시(Eager) 실행되어, 매 프레임마다 Mach 커널 API인 `task_threads`, `thread_info`를 다수 호출하여 모든 스레드의 CPU 사용량을 계산하는 무거운 연산이 수행됨.
  - *위험 요소*: CPU 샘플러가 매 프레임 실행되어 그 자체로 CPU 90% 이상을 점유하고 재생 랙을 유발함.
  - *권장 패치*: `playbackResourceSampler`를 즉시 호출하지 않고, 뷰모델 내부에서 Uptime 기반 시간 체크(예: 2초 경과 여부)를 먼저 수행한 뒤, 샘플링 주기 조건이 완벽히 충족되었을 때만 실제 시스템 콜(`PlaybackResourceSampler.sample()`)이 유발되도록 지연 평가(Lazy Evaluation) 구조로 패치함.
- **2. CADisplayLink tick에 의한 `@Published` 상태 변경 전파 및 뷰 리빌드 (렌더링 병목)**
  - *원인*: `TimelinePlaybackRenderClock`이 `@Published private var interpolatedTime`을 디스플레이 링크 틱마다 업데이트함. 이를 `@StateObject`로 보유한 `TimelineViewportCanvas`가 초당 120회 뷰 본문 전체를 Re-evaluation하게 되어 자막 블록과 룰러 뷰 등의 SwiftUI 계층 전체에 과도한 Redraw 유발.
  - *위험 요소*: ProMotion 환경에서 타임라인 영역 전체가 리빌드되며 GPU/CPU 렌더 락업 및 프레임 드롭 누적.
  - *권장 패치*: `TimelineViewportCanvas`의 `body` 단에서 `@StateObject` 발행을 끊고, 뷰 갱신이 빈번한 Playhead 위치 좌표 이동만 로컬 `@State`나 로컬 바인딩으로 격리하거나, Core Animation Layer 단의 오프셋 이동(`.transformEffect`)으로 처리하여 전체 SwiftUI 렌더 트리 무효화(Invalidation)를 방지함.
- **3. `timeline_playback_render_frame_drop` 진단 로그의 디스크 I/O 병목**
  - *원인*: 120Hz 재생 중 미세한 틱 오차로 인해 드롭이 감지될 때마다 `AutomationLogger.shared.log("timeline_playback_render_frame_drop")`가 빈번히 동작하여 디스크 파일 I/O와 JSON 직렬화 연산이 CPU 부하를 가속함.
  - *권장 패치*: 로깅 임계치(Hitch Threshold)를 ProMotion의 경우 1프레임이 아닌 연속 2~3프레임 이상 드롭될 때로 완화하고, `hitchLogInterval`을 1초에서 3초 이상으로 늘리거나 Release 빌드 환경에서는 로깅을 제외하도록 가드 처리.
- **4. Playback Center Lock 초반 false -> true 전환 시 뷰포트 점프**
  - *원인*: 재생 초기에 뷰포트 중앙 정렬 정책(`followsPlaybackCentered`)이 false에서 true로 바뀔 때, 뷰포트 오프셋(`contentOffsetX`)이 수백 픽셀 이상 큰 폭으로 점프하게 되며, 이 리포지셔닝 시점에 타임라인 콘텐츠 전체가 다시 레이아웃되어 드래그/재생 시작 랙(Stutter)으로 시각화됨.
  - *권장 패치*: Center Lock 전환 시 애니메이션 효과를 완전 배제하거나, 첫 Center Lock 전환 직전 1~2프레임 동안은 강제 레이아웃 동기화를 유예하고 백그라운드 렌더 안정화 후 뷰포트를 연동함.
defer:
- Metal/CoreGraphics 기반의 하위 렌더링 파이프라인을 완전히 갈아엎는 Metal Waveform 최적화는 출시 이후 roadmap으로 연기.
덱스 확인 포인트:
- `playbackResourceSampler()` 호출을 지연 평가로 전환한 뒤 재생 시 메인 스레드 CPU 사용량이 15% 이하로 정상 수렴하는지 Xcode Instruments를 통해 점검.
- Center Lock false->true 전환 시 순간 프레임 드롭(Hitch)이 해소되었는지 visual validation 진행.
