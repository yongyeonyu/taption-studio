DEX_REVIEW_READY
역할: 한결
범위: playback smooth drag parity and save-ad playback freeze
읽은 파일:
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [TimelineDragPreviewClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [VideoPlaybackUXController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VideoPlaybackUXController.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel+ExportAdGate.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ExportAdGate.swift)
- [ContentViewModel+ExportVideo.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift)

결론:
재생(playback) 시 자막과 파형이 수동 드래그(drag)보다 뚝뚝 끊겨 보이는 원인과, 내보내기/저장 광고(Save ad) 송출 이후 비디오 재생 및 플레이헤드 전진이 완전히 먹통이 되는 프리징(freeze) 오류의 원인을 파일 단위로 규명했습니다.

findings:

1. **파일 단위 원인 검토**:
   - **`PlaybackRefreshClock.swift` & `VideoPlaybackUXController.swift` (재생 시의 렌더 주기 한계)**:
     - 재생 시에는 AVPlayer의 `addPeriodicTimeObserver`가 제공하는 주기에만 의존해 플레이헤드와 타임라인 캔버스를 갱신함. 이 주기(`observerInterval`)가 30fps/60fps로 제한되어 있어, ProMotion 120Hz 화면의 최대 부드러움을 활용하지 못함.
     - 메인 스레드에서 `@Published var videoState`를 갱신할 때마다 뷰 계층 전체의 레이아웃 무효화(SwiftUI Render Churn)가 동반되어 프레임 드랍이 추가로 축적됨.
   - **`TimelineDragPreviewClock.swift` & `TimelineViewportCanvas.swift` (드래그 시의 극적 주사율 대조)**:
     - 수동 드래그 중에는 `TimelineDragPreviewClock` 내의 `CADisplayLink`가 120Hz ProMotion 주파수에 동조하여 변위 오프셋을 매 디스플레이 프레임마다 스무딩하여 캔버스에 직접 쏘기 때문에, 상대적으로 재생할 때만 현저히 끊겨 보임.
   - **`ContentViewModel+ExportAdGate.swift` & `VideoPlaybackUXController.swift` (광고 후 오디오 세션 릭 및 프리징)**:
     - 구글 모바일 광고 SDK(`GADAudioVideoManager`)가 전면/보상형 광고를 띄워 자체 비디오 소리를 재생할 때 iOS 시스템의 `AVAudioSession` 카테고리/활성 상태를 임의로 지배 및 선점함.
     - 광고가 닫혀 앱 메인으로 돌아왔을 때, `handleSRTExportAdGateResult` 또는 `handleSubtitleVideoExportAdGateResult` 에서 `AudioSessionManager.activatePlaybackSession()` 또는 `activatePlaybackAudioSessionIfNeeded()`를 명시적으로 실행해 오디오 파이프라인을 복구해주는 로직이 누락됨.
     - 이 결과 `AVPlayer`가 오디오 하드웨어 세션 상실로 내부 스태프 상태(.stalled/.failed)에 빠져 멈추고, 재생 틱 콜백 호출이 중단되어 플레이헤드 추적(`playback follow`)이 멈춤.

2. **안전한 최소 패치 Seam**:
   - **`ContentViewModel+ExportAdGate.swift` (광고 종료 시점 오디오 복구 Seam)**:
     - 광고 송출이 정상 종료(`result.adAllowedToContinue` 등)되거나 취소(`cancelSRTExportAdGate` 등)되는 모든 출구 지점에 `AudioSessionManager.activatePlaybackSession()`를 호출해 오디오 인터럽트를 완전 수동 해제하고 비디오 플레이어 복구 신호를 날림.
   - **`VideoPlaybackUXController.swift` (재생 강제 리셋 Seam)**:
     - 광고 종료 후 첫 재생(`play()`) 틱 진입 시, player의 currentItem status가 `.failed`이거나 오디오 세션이 막혔는지 감지하여 플레이어를 가볍게 리셋/리빌드해주는 안전 가드 도입.

3. **검증 및 테스트 포인트**:
   - **Save Ad 검증 시나리오**:
     1. 프로젝트에 대용량 비디오 및 자막 매칭.
     2. 비디오 내보내기/자막 내보내기를 시도하여 전면 광고(Interstitial Ad) 유도 및 감상.
     3. 광고를 닫고 메인 에디터 화면으로 복귀.
     4. 스페이스바 또는 재생 버튼을 눌렀을 때, 딜레이나 정지 없이 비디오와 플레이헤드가 매끄럽게 재생을 개시하는지 검사.
   - **기기 테스트**: 실제 iPad Air/Pro 실기기에 설치 후 광고 시뮬레이션을 연속 3회 이상 테스트하며 오디오 장치 충돌이나 스터터링이 유발되지 않는지 감시.

defer:
- 광고 송출 중 비디오 백그라운드 임시 프리캐시(Pre-roll) 데이터가 오디오 카테고리 해제 시점에 한꺼번에 몰려와 크래시를 유발하는 메모리 누수성 정체 구간 검증.

덱스 확인 포인트:
- `AudioSessionManager.swift` 에 `activatePlaybackSession()` 외에 추가로 광고 종료 직후 150ms 대기 후 세션을 재가동시키는 지연 방어 로직 추가 타당성 검토.
