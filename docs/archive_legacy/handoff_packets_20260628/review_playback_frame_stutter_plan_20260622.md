DEX_REVIEW_READY
역할: 한결
범위: iPad playback frame stutter graphics acceleration plan
읽은 파일:
- [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift)
- [VideoPlaybackUXController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VideoPlaybackUXController.swift)
- [VideoPreviewPerformancePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VideoPreviewPerformancePolicy.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [DeviceResourceManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift)

결론:
iPad 재생 시의 프레임 스터터링(끊김 현상)을 해결하기 위해 메인 스레드 SwiftUI 렌더링 과부하를 줄이고, 고성능 ProMotion 기기의 그래픽 가속 성능을 온전히 활용하기 위한 GPU 풀 가속(Maximum Resolution) 해제 및 버퍼 최적화 계획을 수립했습니다.

findings:

1. **원인 가설 3개**:
   - **가설 1 (UI Rendering Churn)**: ProMotion 120Hz 지원 iPad에서 `PlaybackRefreshClock.supportedDisplayFPS()`가 `120`을 반환하며, 이에 따라 `addPeriodicTimeObserver`가 초당 120회 메인 스레드에서 호출됨. 이 콜백이 `videoState`(@Published)를 갱신해 전체 SwiftUI 뷰 계층(타임라인, 파형 패널 등)이 초당 120회 레이아웃/렌더 무효화 연산을 수행해 메인 스레드 CPU 병목을 유발하고 비디오 프레임 드랍을 일으킴.
   - **가설 2 (Graphics Resolution Throttling)**: `VideoPreviewPerformancePolicy.usesDisplayOnly720pHint = true`로 인해 M시리즈 high-tier iPad에서도 비디오 재생 해상도가 `1280x720` 혹은 `1920x1080`으로 제한되어, AVPlayer 내부의 다운스케일 스케일러 리소스를 낭비하고 하드웨어 GPU 가속기의 100% 성능 발휘를 방해함.
   - **가설 3 (Disk/Decoder Buffer Stalling)**: `preferredForwardBufferDuration`이 `0.1초`로 너무 타이트하게 설정되어 있어서, 대용량 비디오의 오디오 파형 디코딩 등 백그라운드 I/O 병목이 발생할 때 렌더 버퍼 공급이 끊겨 동화상이 일시 정지(Stall)하거나 동기화를 위해 프레임을 드랍시킴.

2. **최소 측정/로그**:
   - **프레임 드랍 로깅**: `AVPlayerItemNewAccessLogEntry` 이벤트를 추적하여 `numberOfDroppedVideoFrames` 및 재생 누적 Stall 횟수를 `playback_performance_sample` 이벤트 필드에 포함하여 수집.
   - **메인 스레드 CPU 감시**: `CADisplayLink`를 활용하여 UI 렌더링 프레임 속도와 메인 스레드 지연(Interval Jitter)을 측정해 100ms 이상 지연 시 스택 트레이스 또는 경고를 로그에 기록.

3. **패치 계획**:
   - **1단계 (SwiftUI 갱신 주기 상한 제한)**: 120Hz ProMotion 기기이더라도 Time Observer의 시간 주기(`PlaybackRefreshClock.observerInterval`)는 최대 비디오 프레임 레이트 수준(최대 60fps, 이상적으로는 30fps)으로 제한(`min(displayFPS, 60)`)하여 SwiftUI 렌더링 과부하를 최소화함.
   - **2단계 (고성능 iPad Graphics 풀 가속 해제)**: `DevicePerformanceTier.high` 프로필의 고성능 iPad Pro에 대해서는 `preferredPreviewMaximumResolution = .zero`(무제한)를 적용해 비디오 디코더가 기기 가속을 제한 없이 사용하게 하고, GPU 다이렉트 렌더링 성능을 극대화함.
   - **3단계 (재생 시 백그라운드 I/O 스케줄링 제어)**: 비디오 재생 중(`isPlaying == true`)에는 메인 스레드에 무리를 주는 오토세이브 주기를 지연시키고, 오디오 파형 추출 스레드의 우선순위를 `utility` 이하로 강제 낮춰 디코더 스케줄링을 침범하지 않게 방어함.

4. **리스크와 검증**:
   - **메모리 압박 (OOM) 리스크**: 풀 해상도 가속 및 버퍼링 확장은 AVPlayer의 메모리 상주 용량을 급증시킬 수 있으므로 4GB 이하 RAM 기기에서는 이 성능 모드를 제한하고 high-tier에서만 차등 적용해야 함.
   - **발열로 인한 스로틀링 리스크**: 하드웨어 가속 최대화 시 일시적으로 프레임은 안정되나 GPU 발열이 축적되어 시스템이 결국 기기 전체 성능을 낮추는 2차 스터터링이 발생할 수 있음.
   - **검증 방법**: Instruments의 Core Animation 및 Metal System Analyzer 템플릿을 사용해 4K 60fps 미디어 재생 시의 프레임 레이트 플랫(Flat) 유지 여부 확인 및 5분 연속 재생 시의 메모리 프로필 안정성 검사.

defer:
- 재생 중 화면 해상도 락 해제가 landscape/portrait 상태 간 트랜지션 시 렌더링 왜곡을 유발하는지 여부 확인.

덱스 확인 포인트:
- `PlaybackRefreshClock.observerInterval` 상한 제약이 타임라인 플레이헤드의 시각적 전진 애니메이션 감각에 이질감을 주지 않는지 터치 스크롤링 스냅 반응성 실기기 테스트 요망.
