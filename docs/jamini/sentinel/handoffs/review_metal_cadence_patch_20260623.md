# DEX_REVIEW_READY

역할: 한결 (Architecture/Rollback/State Ownership)
범위: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift) Metal timeline surface frame cadence & MTKView preferredFramesPerSecond 패치 검토
읽은 파일:
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)

결론:
`TimelineMetalSurfaceView`가 `packet.metrics.displayHz`에 맞춰 `MTKView.preferredFramesPerSecond`를 120Hz/60Hz로 조절하는 패치는 On-Demand(수동) 렌더링을 수행하는 현재의 [MTKView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift) 라이프사이클 조건 하에서는 **직접적인 프레임 레이트 향상을 만들어내지 못합니다.**
도리어, [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift) 내부의 `requestDraw`에 강제 하드코딩되어 있는 **50ms(0.05초) 비동기 디바운스 대기시간이 120Hz(8.33ms) 재생 프레임 케이던스를 인위적으로 가로막는 실질적인 병목 지점**입니다.
따라서 `preferredFramesPerSecond` 갱신과 더불어 `requestDraw` 내의 `asyncAfter` 지연 시간을 `1.0 / displayHz` 주사율 윈도우(e.g., 120Hz 시 8ms)에 맞춰 동적으로 축소/조율해야만 UI/UX 변경 없이 120Hz 렌더링 성능에 도달할 수 있습니다.

---

## Findings (분석 결과)

### 1. MTKView On-Demand 렌더링의 동작 구조 분석
[TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)는 성능 극대화 및 불필요한 GPU 오버드로우(Overdraw) 방지를 위해 수동(On-Demand) 드로잉을 채택하고 있습니다:
- `makeUIView` 시점에 `view.isPaused = true` 및 `view.enableSetNeedsDisplay = true`로 설정하여 MTKView 내부 타이머에 의한 60/120프레임 무한 루프를 원천 차단합니다.
- 패킷이 전달될 때마다 `requestDraw` 내부에서 `view.isPaused = false` -> `view.draw()` -> `view.isPaused = true`로 1프레임만 수동 제출하고 다시 정지합니다.
- **결과**: `isPaused = true` 상태이므로 `MTKView.preferredFramesPerSecond` 값을 120으로 설정하더라도 MTKView 타이머 자체가 휴면 중이므로 프레임 케이던스에 아무런 영향을 주지 않습니다.

### 2. 숨겨진 120Hz 병목: `requestDraw` 내 50ms 비동기 지연
[TimelineMetalSurfaceView.swift:L91](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L91)의 구현을 보면:
```swift
DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: workItem)
```
- **문제점**: 패킷이 갱신되어 그리기 요청을 보낼 때마다 메인 스레드 큐에 `0.05초 (50ms)`의 대기 마진을 주어 디바운싱하고 있습니다. 이는 약 **20 FPS** 수준으로 출력을 제한하는 족쇄이며, Metal 셰이더 연산이 1ms 이하로 완료되더라도 120Hz(8.33ms 간격) 또는 60Hz(16.6ms 간격) 주사율을 렌더링 레벨에서 물리적으로 깎아내려 타임라인 끊김(Stutter)을 유발합니다.

### 3. 패치 도입 시 회귀 위험 요인 (Regression Risks)

1. **화면 지터 및 엇박자 오버드로우 (Overdraw Out-of-sync)**
   - 만약 타이머 렌더링을 켜기 위해 `isPaused = false`를 상시 유지하게 된다면, 뷰모델의 [PlaybackRefreshClock](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)(CADisplayLink) 구동 주기와 MTKView 내부 루프 주기가 동기화되지 않아 동일 프레임의 중복 드로잉 레이스 및 GPU/CPU 연산 과열을 초래할 수 있습니다.
2. **Dynamic Refresh Rate (ProMotion) 에너지 고갈**
   - 120Hz 주사율을 고정 세팅하고 지속 렌더링 루프를 돌릴 경우, 스크롤/재생이 멈춘 정적 상태에서도 GPU가 대기 전류를 과도하게 끌어 써 ProMotion 디바이스의 dynamic 10Hz 저전력 상태 진입을 방해하고 배터리 소모를 가속화합니다.
3. **preferredFramesPerSecond 재세팅 오버헤드**
   - `updateUIView`가 불릴 때마다 `preferredFramesPerSecond`를 패킷 값에 의해 매번 덮어쓰게 되면, MetalKit 내부의 CADisplayLink 재생성/재바인딩 오버헤드가 발생하여 런타임 프레임 튐이 순간적으로 가중될 수 있습니다.

---

## Defer (보류 및 향후 과제)
- **CADisplayLink 단일 Clock 통합**: 뷰포트 드로잉 클록과 재생 프레임 틱 클록을 ProMotion 주사율에 맞춰 일원화하기 위해, MTKView의 내부 타이머를 끄고 메인 `TimelinePlaybackRenderClock`의 DisplayLink 틱 콜백 이벤트가 직접 `MTKView.draw()`를 동기적으로 제어하도록 그리기 파이프라인 단일화.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **asyncAfter 지연 시간의 가변 축소**: 120Hz(또는 60Hz) 주사율 정합성을 확보하기 위해 `requestDraw` 내의 `asyncAfter` 지연 시간을 아래와 같이 패킷 displayHz를 반영해 동적으로 단축 연동할지 여부 결정.
   ```swift
   let delaySeconds = 1.0 / Double(max(60, packet?.metrics.displayHz ?? 60))
   DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds, execute: workItem)
   ```
2. **preferredFramesPerSecond 중복 대입 가드**: 만약 MTKView 타이머 모드로 전환을 대비해 값을 지정한다면, 불필요한 setter 호출을 차단하기 위해 `if view.preferredFramesPerSecond != targetFps` 가드를 반드시 포함시킬지 여부.
