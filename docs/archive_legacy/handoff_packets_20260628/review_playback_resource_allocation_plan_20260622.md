DEX_REVIEW_READY
역할: 한결
범위: smooth playback resource allocation implementation review
읽은 파일:
- [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift)
- [VideoPlaybackUXController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VideoPlaybackUXController.swift)
- [VideoPreviewPerformancePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VideoPreviewPerformancePolicy.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [DeviceResourceManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)

결론:
High-tier iPad의 풍부한 하드웨어 스펙을 활용하여 그래픽 가속을 최대화하고 프레임 끊김을 방어하기 위한 구체적인 리소스 할당(Resolution/Buffer Cap 해제) 및 뷰 갱신 주기 캡핑(Frame Cadence Throttling)을 포함하는 안전한 구현 패치 Seam을 도출했습니다.

findings:

1. **안전한 최소 패치 Seam (Swift Code Level)**:
   - **`DeviceResourceManager.swift`**:
     - `previewMaximumResolution(for:idiom:)` 함수 내 `.high, .pad` 케이스 반환값을 `.zero`(또는 풀 해상도 크기)로 변경해 해상도 강제 제한을 해제함.
     - `preferredForwardBufferDuration(for:)`에서 `.high` 기기 반환값을 `0.1`초에서 `0.3`초(혹은 `0.4`초)로 상향 튜닝.
   - **`VideoPreviewPerformancePolicy.swift`**:
     - `usesDisplayOnly720pHint` 연산 프로퍼티 내에서 디바이스 프로필이 `.high` 등급일 경우 동적으로 `false`를 반환하도록 Seam을 배치하여 `applyPreviewTuning` 시 resolution 캡핑이 차단되게 함.
   - **`PlaybackRefreshClock.swift`**:
     - `supportedDisplayFPS(profile:)`에서 ProMotion 주사율(120Hz/240Hz)이 들어오더라도 `min(rawFPS, 60)` 형태로 갱신 상한선을 캡핑함.
   - **`VideoPlaybackUXController.swift`**:
     - `makeLightweightPlayer`에서 `item.preferredPeakBitRate = 0` (비트레이트 무제한) 설정을 명시해 디코딩 대역폭 캡을 제거함.
     - `installObservers` 내에 `AVPlayerItemPlaybackStalled` 노티피케이션 옵저버를 추가해, 재생 멈춤(Stall) 이벤트 발생 시 버퍼 및 타임 파라미터를 로깅하는 계측 코드를 삽입함.

2. **리소스 Allocation 정책**:
   - **Graphics & Bitrate Cap 해제**: 고성능 iPad Pro(M시리즈, 7GB RAM 이상)에서는 AVPlayerItem의 `preferredMaximumResolution`과 `preferredPeakBitRate` 제한을 전면 해제하여 하드웨어 GPU 가속기의 원본 디코딩 스펙을 온전히 사용함.
   - **Forward Buffer 확장**: 백그라운드 I/O 병목에 대한 재생 안정성 마진을 확보하기 위해 Forward Buffer Duration을 기존 `0.1초`에서 `0.3초` 이상으로 3배 이상 확장해 디코더가 프레임을 풍부하게 선행 적재하도록 설계함.

3. **Frame Cadence 정책**:
   - **SwiftUI 렌더 루프 60fps 캡핑**: ProMotion 120Hz 지원 기기에서도 Periodic Time Observer의 메인 스레드 디스패치 빈도를 60fps(혹은 비디오 소스 FPS)로 캡핑하여, SwiftUI 뷰 구조 전체가 불필요하게 초당 120번씩 다시 레이아웃/렌더링되는 CPU 스파이크를 원천 억제함.

4. **검증 리스크**:
   - **RAM 압박 및 백그라운드 Kill 리스크**: 고해상도 가속 및 버퍼 크기 증가로 인해 비디오 레이어의 RAM 사용량이 늘어나, 백그라운드 전환 시 iOS에 의해 앱이 강제 종료(OOM Kill)될 가능성이 증가함.
   - **탐색 반응성(Seek Latency) 저하 리스크**: 버퍼 요구 시간이 길어져 사용자가 타임라인을 드래그하여 고속 탐색(Scrubbing)할 때 렌더링 지연이 다소 늘어날 수 있음. (안전을 위해 드래그 중에는 버퍼 길이를 최소화하고, 손을 떼고 일반 재생이 시작될 때만 `0.3초`로 확장하는 조건부 튜닝 검토가 필요).

defer:
- 고해상도 영상 재생 중 메모리 사용량이 1GB 임계점을 넘을 때의 UI 안정성 모니터링 필요.

덱스 확인 포인트:
- `VideoPlaybackUXController.swift`에 `AVPlayerItemPlaybackStalled` 알림을 결합하여 발생하는 로깅 부하가 오히려 메인 스레드 병목을 주지 않도록, 계측 로그는 background actor 또는 throttle 큐를 통해 지연 로깅하는 방안 권장.
