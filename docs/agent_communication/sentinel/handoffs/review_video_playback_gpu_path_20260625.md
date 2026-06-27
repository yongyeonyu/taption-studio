# Taption Video Playback GPU Path & 120Hz ProMotion CPU Bottleneck Review

- **Date**: 2026-06-25
- **Category**: Playback Performance Optimization Review
- **Role Perspectives**: 한결 (Architecture & Rollback Safety) / 서린 (QA & Regression Guard) / 유진 (Interaction Smoothness)

---

## 1. AVPlayerLayer GPU Path Verification
`Taption`의 비디오 재생 및 렌더링 컴포넌트를 정적 분석한 결과, 하드웨어 디코딩 및 GPU 가속 경로가 적절하게 구성되어 있음을 확인하였습니다.

- **클래스**: [LightweightPlayerLayerView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift#L27-L58)
- **검증 세부 정보**:
  - `layerClass`를 `AVPlayerLayer.self`로 정상적으로 오버라이드하여, CoreMedia 디코딩 결과 프레임을 UIKit 컴포지팅 경로로 즉시 전달합니다.
  - `configure()` 함수 내에서 `playerLayer.drawsAsynchronously = true`를 선언하여 GPU 비디오 프레임 업로드와 드로잉 연산이 메인 스레드를 블로킹하지 않도록 보장합니다.
  - `isOpaque = true` 및 `backgroundColor = .black`으로 백그라운드 레이아웃 오프라인 시 혼합 투명도(Alpha Blending) 연산으로 인한 GPU 복잡도 상승을 미연에 방지합니다.
- **결론 (Verdict)**: 비디오 디코딩 및 프레임 버퍼 프레젠테이션 수준의 **AVPlayerLayer GPU/하드웨어 가속 경로는 정상 동작 중**입니다. CPU 90% 병목 현상은 하드웨어 렌더러 계층이 아닌 메인 스레드 갱신 주기 및 결합 연산 오버헤드에서 발생하고 있습니다.

---

## 2. 120Hz ProMotion 환경 CPU 90% 병목 원인 진단
120Hz 주사율 기기(iPad Pro 등 ProMotion 지원 장치)에서 CPU가 급증하는 근본 원인은 메인 스레드(`.main`)로 집중되는 갱신 루프의 비효율성에 있습니다.

1. **시간 옵저버 주기 캡**:
   - `VideoPlaybackUXController.reinstallTimeObserver()`는 `PlaybackRefreshClock.observerInterval(forSourceFPS: sourceFPS)`를 활용해 주기를 결정합니다.
   - ProMotion 기기에서 `supportedDisplayFPS()`가 `120`을 반환하더라도, `observerFPS` 구현에 의해 `min(120, 30)` 즉 **30Hz(초당 30회)**로 캡이 적용되어 전달됩니다.
2. **메인 스레드 Contention (Contention)**:
   - 30Hz 주기는 디스플레이 주사율보다 낮으나, 매초 30번씩 호출되는 `onTimeUpdate` 콜백이 **메인 큐(`.main`)**에서 처리되면서 SwiftUI 상태 `videoState`를 업데이트합니다.
   - `videoState`가 바뀔 때마다 SwiftUI 뷰 트리 전체의 레이아웃 재계산(Diffing) 및 `visibleTimelineBlocks` 갱신이 발생하여 CPU가 크게 잠식됩니다.
3. **진단 로깅 오버헤드**:
   - `emitPlaybackDiagnostic` 메서드가 메인 스레드에서 디바이스 리소스 샘플링 및 로깅 객체를 생성하고 직렬화(JSON)하므로, 재생 중 로그가 빈번하게 쌓일 때 CPU 부하를 가속화합니다.

---

## 3. 공격적이지만 안전한 3대 개선 후보 기획

### [후보 1] 옵저버 주기 디커플링 & 120Hz 플레이헤드 보간
- **개념**: `AVPlayer`가 메인 스레드로 전달하는 `addPeriodicTimeObserver` 콜백의 물리적 빈도를 30Hz에서 **15Hz~20Hz**로 대폭 낮추어 메인 스레드 레이아웃 갱신 오버헤드를 약 50% 절감합니다.
- **안전 장치**: 플레이헤드가 버벅여 보이지 않도록, Metal Surface 및 SwiftUI 렌더 영역에서는 내부 타이머(CADisplayLink)나 재생 스피드를 기반으로 한 **보간(Interpolation/Local Animation)**을 적용해 120Hz ProMotion에 걸맞게 부드러운 플레이헤드 스크롤 움직임을 독자 연출합니다.
- **리스크**: 자막 탐색(Seek) 및 드래그 스냅 완료 시 자막 시간과 플레이헤드가 미세하게 어긋나 보이는 Lag 리스크가 존재하므로, 재생 중단(Pause) 혹은 Seek 종료 즉시 정확한 AVPlayer 타임을 동기화하는 가드가 필요합니다.

### [후보 2] SwiftUI 상태 업데이트 디바운스 및 경격리
- **개념**: 매 틱마다 `videoState` 전체 구조체를 새로 배포해 SwiftUI 뷰 트리 계층 전반을 무효화(Invalidate)하지 않고, 일반 재생 중의 플레이헤드 오프셋과 시간 텍스트 업데이트는 SwiftUI 바인딩이 아닌 경량 레이어(UIKit 또는 Direct Metal 뷰 속성)를 통해 메인 뷰 트리 변경 없이 직접 처리합니다.
- **안전 장치**: 자막 세그먼트 경계를 돌파하거나 텍스트 포커스가 전환되는 등 **비즈니스 상태 변화가 있는 시점에만 선택적으로 SwiftUI `videoState`를 갱신**합니다.
- **리스크**: UIKit/SwiftUI 복합 트리 구조상 좌표 정합성이 깨질 수 있으므로, 뷰포트 확대/축소(Zoom) 및 스크롤 이벤트와 플레이헤드 드로잉 오프셋 계산식을 강결합 상태로 모니터링해야 합니다.

### [후보 3] 진단 로깅/분석 연산의 백그라운드 큐 격리 및 스로틀링
- **개념**: `emitPlaybackDiagnostic` 내에서 동작하는 `accessLog()` 읽기, `numberOfDroppedVideoFrames` 분석, JSON 인코딩 등의 무거운 연산을 전면 **백그라운드 직렬 큐(Background Serial Queue)**로 이격합니다.
- **안전 장치**: 재생 중 매 프레임 발생하는 반복 진단 이벤트는 발행하지 않고, 상태 전환(Play, Pause, Seek, Stall, Error) 시점에만 로깅하도록 제한(Throttling/Gating)을 강화합니다.
- **리스크**: 비동기 로깅으로 인해 크래시나 에러 발생 시점의 정확한 시스템 타임라인 로그 순서가 어긋날 위험(Trace Out-of-Order)이 있으므로 로그 메시지에 나노초 Uptime 타임스탬프를 명시하여 격리합니다.
