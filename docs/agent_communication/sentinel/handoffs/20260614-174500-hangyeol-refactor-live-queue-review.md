DEX_REVIEW_READY
역할: 한결 (Architecture / State ownership)
범위: top live queue item
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [HANDOFF.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/HANDOFF.md)

결론:
- **`release-critical code review / refactor / md sync`** 항목에 대한 3대 핵심 파일(`ContentViewModel.swift`, `VideoTimelinePanels.swift`, `EditorCanvasView.swift`)의 코드 및 아키텍처적 위협 요소를 아래와 같이 분석 및 정의하였습니다.

findings:
1. **Owner Files 분석**:
   - `ContentViewModel.swift` (1099줄): 대형 클래스이며, 수많은 Extension(`+AV1SoftwarePlayback`, `+Autosave`, `+Playback` 등)으로 쪼개져 있어 상태 결합도가 높습니다. 비동기 백그라운드 태스크에서 메인 액터 분기 없이 Published 프로퍼티를 변경하거나 클로저 내에서 `self`를 강하게 참조하는 메모리 누수 위험이 있습니다.
   - `VideoTimelinePanels.swift` (730줄): 타임라인 웨이브폼 및 눈금자, 트랙패드 드래그 클럭(`TimelineDragPreviewClock`)이 위치합니다. `CADisplayLink`를 구동할 때 타겟 프록시(`TimelineDragPreviewClockTargetProxy`)의 메모리 순환 참조 및 `deinit` 시 무효화(`invalidate()`) 누락 여부가 주요 모니터링 대상입니다.
   - `EditorCanvasView.swift` (502줄): 키보드 리프팅 상태 및 에디터 위젯 배치 조율 캔버스입니다. 에디터 모드 변경이나 키보드 노티피케이션 발생 시 자식 뷰(특히 VLC 비디오 뷰)가 레이아웃 애니메이션 도중 원치 않게 재생성되는 버그(`AV1SoftwareVideoPlayerView`의 `.id` 바인딩)가 발생하여 비디오 먹통 현상을 유발할 위험이 큽니다.

2. **Regression Risk (회귀 위협)**:
   - 비동기 태스크 취소 누락: 재생 제어 및 비디오 익스포트 연동 시, 생성된 `Task.detached`가 뷰 변경이나 모드 해제 시점에 취소되지 않아 백그라운드 리소스를 점유하거나 데드락을 유발할 수 있습니다.
   - 메인 스레드 블로킹: 30 FPS 수준으로 드래그 프레임을 갱신할 때 VLC 인스턴스에 대한 `seek` 및 `nextFrame()` 호출이 동기적으로 이루어지면 메인 스레드가 즉시 얼어붙는 프리징 위험이 존재합니다.

3. **Proof Plan (검증 계획)**:
   - **자동화 테스트**:
     - `ContentViewModelTests` 및 `TimelineTrackpadGesturePolicyTests`를 통해 비동기 상태 전환 및 뷰모델 프로퍼티 정합성을 검증합니다.
     - 명령어:
       ```bash
       xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
       ```
   - **수동 검증**:
     - AV1 영상을 불러온 뒤 자막 이동(`<<` / `>>`) 및 편집 모드 진입/해제를 5회 이상 반복하여 비디오 캔버스가 검게 변하거나 UI 프리징이 발생하지 않는지 물리 아이패드에서 확인합니다.

defer:
- 향후 `ContentViewModel` 내부의 비동기 리미터(Throttler/Debouncer) 구현을 표준화하여 `nextFrame()` 데드락과 같은 경쟁 상태를 구조적으로 방지해야 합니다.

덱스 확인 포인트:
- `TimelineDragPreviewClock` 및 `AV1SoftwarePlaybackController` 등 CADisplayLink / Task 생명주기를 가지는 객체들의 클리어 시점 보장 여부.
