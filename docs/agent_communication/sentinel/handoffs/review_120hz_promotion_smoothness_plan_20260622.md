DEX_REVIEW_READY
역할: 한결
범위: 120Hz ProMotion playback timeline smoothness planning
읽은 파일:
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [TimelineViewportState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineViewportState.swift)
- [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift)

결론:
ProMotion 120Hz 지원 iPad에서 재생 시 발생하는 타임라인 및 플레이헤드의 뚝뚝 끊기는 현상을 극복하기 위해, 메인 스레드 SwiftUI 무효화를 타지 않고 재생 시점에 플레이헤드와 뷰포트 스크롤을 CADisplayLink로 정밀 프레임 보간(Interpolation)하는 고성능 렌더링 계획을 수립했습니다.

findings:

1. **현상 및 끊김 원인**:
   - 현재 타임라인 스크롤 및 플레이헤드 갱신 주체는 AVPlayer의 Periodic Time Observer 콜백임. 이 콜백 주기가 60fps나 30fps로 캡핑되어 있어, ProMotion 120Hz 디스플레이 환경임에도 렌더링 주기가 강제 제한되어 시각적 흐름이 거칠고 불안정하게 흐름.
   - `followsPlaybackCentered` (Center-lock) 활성화 시, 타임라인 세그먼트 레일 전체가 30Hz 주기로 화면 뒤로 이동하여 극심한 뷰포트 스터터링(덜덜 떨림)을 동반하게 됨.

2. **120Hz 렌더 보간 계획 (CADisplayLink & Sub-frame Interpolation)**:
   - **재생 보간 클락 도입 (`TimelinePlaybackInterpolationClock`)**:
     - 재생 시작 시 `CADisplayLink`를 120Hz(또는 기기 최대 프레임 레이트)로 구동함.
     - 매 display 틱마다 최신 Time Observer Uptime과 재생 속도(rate)를 기준으로 서브 프레임 타임라인 재생 시점 보간:
       $$\text{interpolatedTime} = t_{\text{last\_observer}} + (T_{\text{now}} - T_{\text{last\_observer\_uptime}}) \times \text{rate}$$
   - **TimelineViewportCanvas 스크롤 보간**:
     - `TimelineViewportState`에 보간된 시간 오프셋(`interpolatedScrollOffset`)을 전달하고, 뷰포트 캔버스가 60Hz/120Hz에 맞춰 타임라인을 끊김 없이 밀어주도록 렌더링 구조 개편.
   - **AVPlayerLayer 튜닝**:
     - `playerLayer.drawsAsynchronously = true` 설정을 기반으로 하며 iOS 15 이상 대응을 위해 디스플레이 링크에 최대 120fps의 프레임 레이트 가속 범위(`preferredFrameRateRange`)를 명시해 ProMotion과 동기화.

3. **리스크**:
   - **SwiftUI State Churn 오버헤드**: 120Hz 틱마다 SwiftUI `@Published var videoState` 전체를 다시 갱신하면 렌더링 루프 부하로 CPU가 병목을 일으켜 오히려 끊김이 극대화됨.
     - *대응책*: 보간 업데이트 대상 데이터를 플레이헤드 단일 레이어와 캔버스의 Offset 변환 부하가 적은 CoreAnimation/Metal 직접 변환 영역으로 한정하여 격리해야 함.
   - **AV Sync Jitter (위치 워프 현상)**: 보간 계산한 가상의 Uptime 시간이 AVPlayer의 실제 버퍼나 시간 상태와 미세하게 엇갈려 플레이헤드가 틱마다 순간적으로 튀어 복구되는 지터 현상 우려.
     - *대응책*: 보간 시간이 observer 타임 대비 1 프레임 이상 멀어지지 않도록 하는 데드레코닝(Dead Reckoning) 캡핑 필터 적용 필요.

4. **검증 및 테스트 포인트**:
   - **Core Animation Instruments**: Xcode CA Instruments 프로파일링 도구를 사용하여, 120Hz 재생 중 `FPS` 수치가 120fps 플랫(Flat)하게 고정되고 Dropped Frames가 극소량인지 기기 측정.
   - **유닛 테스트**: `TimelineViewportStateTests`에 가변 시간 보간에 따른 픽셀 오프셋 변환 유틸리티 유닛 테스트 코드 보충.

defer:
- 재생 중 사용자가 수동으로 드래그 탐색(Scrubbing)을 하는 시점의 CADisplayLink 해제 및 즉각적인 스냅 복구 예외 시나리오 정밀 테스트.

덱스 확인 포인트:
- 플레이헤드를 120Hz로 부드럽게 미는 것이, 24fps 영화 원본 비디오 프레임 재생 주기와 엇갈려 싱크로에 불일치를 주지 않는지 감각 튜닝 필요.
