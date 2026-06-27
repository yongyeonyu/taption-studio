DEX_REVIEW_READY
역할: 서린
범위: Metal background foreground simulator proof
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift), [ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift), [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
결론: ADOPT (채택 및 검증 설계 반영 권고)

findings:
- **과한 Assertion (Over-assertion) 리스크**:
  1. **정밀 타임스탬프 및 프레임 매칭 오차**: 백그라운드 전환(`press(.home)`) 후 복귀 시, OS 스케줄링 및 비디오 디코더 일시 정지 지연으로 인해 재생 헤드 프레임이 백그라운드 진입 시점과 완전히 일치하지 않고 ±1~3프레임 정도 미세 이동할 수 있습니다. 이를 정확한 상수로 고정(exact assert)하면 Flaky Test가 쉽게 유발되므로, 백그라운드 진입 시 `isPlaying == false` 상태로 전이됨과 프레임 이동이 특정 범위 내에서 멈췄는지만 Assert해야 합니다.
  2. **메모리 인스턴스 주소 보존성**: 뷰 계층이 background -> foreground 복귀 중 SwiftUI의 2-pass layout에 의해 `TimelineInputOverlayView`나 `MTKView`가 완전히 dismantle되었다가 다시 mount될 수 있습니다. 뷰 인스턴스 자체의 영속성(Identity)을 검증하려 들면 안 되며, 복귀 후 '동작 정합성'(터치/스크럽 라우팅 가능 여부)만 입증해야 합니다.

- **False Confidence (거짓 확신) 요인**:
  1. **OS 레벨 자원 회수(Resource Eviction) 미재현**: macOS 에뮬레이터 환경은 iOS 실기기처럼 백그라운드 전환 시 GPU 드라이버 메모리(MTLTexture, MTLBuffer, Pipeline State)를 강제로 회수하거나 스레드 실행을 제한하지 않습니다. 따라서 시뮬레이터에서 백그라운드 전환 테스트를 수만 번 성공하더라도, 실기기에서 `draw(in:)`이 didEnterBackground 이후 비동기 실행되어 발생하는 `GPUDriver / Command Buffer Execution Crash`를 예방하지 못합니다.
  2. **메모리 라이프사이클 분리 한계**: 시뮬레이터 UITest 상에서 `XCUIDevice.shared.press(.home)` 후의 복귀는 단순히 앱 윈도우의 비활성화/활성화 수준으로 에뮬레이션되며, 실기기에서 흔히 겪는 "백그라운드 장기 대기 시 메모리 부족 종료(OS Termination)"나 "Core Animation Presentation Transaction 레이스 컨디션"을 감지하지 못합니다.

- **실기기/Instruments 대체 불가 경계 (Verification Boundary)**:
  1. **GPU Allocation & Leaks**: 백그라운드 진입 시 Metal 커맨드 버퍼 세마포어 해제 및 미사용 텍스처 메모리 해제 상태는 시뮬레이터에서 추정할 수 없으므로, Xcode Instruments(Leaks & GPU trace) 상의 Zero-Leak 수치 증명이 필수 게이트가 되어야 합니다.
  2. **Display Link & Metal Cadence Sync**: foreground 복귀 시 ProMotion(120Hz) 클럭 동기화 렉(hitch)은 실기기 주사율 상에서만 계측되므로 시뮬레이터 수치는 보조 지표로 한정합니다.

defer:
- **안전한 XCUITest 검증 시나리오 설계 초안**:
  1. 비디오 재생 중 `XCUIDevice.shared.press(.home)` 실행 후 2초 대기.
  2. `XCUIApplication().activate()`로 복귀 후 `model.isPlaying == false` 및 에디터 키보드 보존 상태 확인.
  3. 복귀 직후 타임라인 영역(`TimelineInputOverlayView`)에 가상 좌우 드래그(±50px)를 수행하여 플레이헤드 좌표 이동 검출.
  4. 복귀 후 드래그 시 `timeline_input_overlay_sample` 로그가 `capture_decision == "capture"` 상태로 다시 원활하게 발행되는지 확인하여 입력 라우터 생존성을 최종 검증.

덱스 확인 포인트:
- `TimelineMetalSurfaceView.swift` 내의 `appStateLock`이 `setAppActive(false)` 시점에 이미 큐에 들어가 있는 pending draw work item을 안전하게 차단하는지, 백그라운드 진입 중 command buffer commit이 실행되는 레이스가 발생하지 않는지 debug trace로 교차 대조해야 합니다.
