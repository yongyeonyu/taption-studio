DEX_REVIEW_READY
역할: 한결
범위: TimelineViewportCanvas render clock isolation
읽은 파일:
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
결론: ProMotion 120Hz 재생 중 뷰 전체가 Re-evaluation되어 CPU 99~101% 폭증을 초래하는 문제를 해결하기 위해, `@Published interpolatedTime`에 의한 SwiftUI body 무효화 범위를 플레이헤드와 뷰포트 오프셋 이동 레이어만으로 국소 격리(Render Isolation)하는 패치 설계 및 위험/테스트 포인트를 검토함.
findings:
- **1. `@Published interpolatedTime` 무효화 범위 광역 전파 병목**
  - *원인*: `TimelineViewportCanvas`가 `@StateObject private var playbackRenderClock`을 관찰하고 있어, 디스플레이 링크 틱마다 본문(`body`)이 통째로 다시 빌드됨. 이로 인해 본문 안에서 즉시 평가되는 `content(layout, proxy.size)` 클로저가 매 틱마다 재실행되어 하위의 Waveform, Ruler, Subtitle Row 뷰들을 전부 불필요하게 갱신함.
  - *격리(Isolation) 권장 패치*:
    - `TimelineViewportCanvas` 자체는 틱 주기마다 Re-evaluation 되지 않도록 `playbackRenderClock` 관찰을 제거하고, `content` 뷰는 static 뷰포트 구조로 한 번만 마운트함.
    - 틱 주기 업데이트가 필요한 Playhead 좌표와 뷰포트 스크롤 오프셋 이동만 관찰하는 전용 컨테이너 뷰(예: `TimelinePlaybackOffsetWrapper`)를 별도로 신설하고, 이 하위 격리 계층에서만 `@StateObject`를 구독하게 제한함.
    - 플레이헤드와 스크롤 컨테이너 이동에 `.offset(x:)` 수식어 대신 Core Animation 단의 GPU 트랜스폼 하드웨어 가속(`.transformEffect`)을 적용하여 렌더링 무효화 루프를 완전히 우회시킴.
- **2. 패치 도입 시의 잠재적 위험 요소 (Risks)**
  - *시각적 디싱크 (UI Desync)*: 플레이헤드 위치 이동은 120Hz Core Animation 레이어로 부드럽게 흐르지만, 실제 자막 재생 액티브 상태(`selectedSubtitleID`)나 텍스트 갱신은 뷰모델의 메인 스레드 런루프 속도에 바인딩되어 있어 플레이헤드가 자막 테두리를 지나갈 때 하이라이트 활성화가 미세하게 늦게 보이는 불일치 발생 가능.
  - *좌표계 미스매치 (Hit-Testing Drift)*: GPU 트랜스폼으로 뷰포트만 물리적으로 이동하고 SwiftUI의 실제 레이아웃 좌표 공간은 즉각 업데이트되지 않을 경우, 재생 도중 자막 블록이나 드래그 핸들을 터치할 때 핑거 터치 포인트 인식이 어긋나는 버그 발생 가능.
  - *제스처 개입 시 락백 (Gesture Race)*: Core Animation 재생 이동 상태에서 사용자가 파형을 터치하여 드래그 스크롤로 즉시 전환할 때, 애니메이션 레이어 상태와 제스처 입력값 간의 동기화가 지연되면서 화면이 튕기는 현상(Jerk) 우려.
- **3. 패치 검증을 위한 핵심 테스트 포인트 (Test Points)**
  - *ProMotion 120fps Hitch Rate 감사*: Xcode Instruments의 `Animation Hitch` 분석 툴을 통해, 재생 개시 및 유지 도중 프레임 업데이트 딜레이가 8.3ms(120fps 기준 1프레임) 이하를 안정적으로 유지하는지 정량 측정.
  - *제스처 인터럽트 복구 궤적*: 재생 중 파형을 즉각 터치-드래그하여 재생 클록이 즉시 멈추고 뷰포트가 터치 원점으로 유연하게 fallback하는 인터럽트 제스처 시나리오 검증.
  - *화면 회전 및 줌아웃(Scale) 동기화*: 타임라인 줌인/줌아웃 시 렌더 격리된 오프셋 컨테이너가 엇갈림 없이 즉시 뷰포트 중심점을 재조정하는지 에지 케이스 검사.
defer:
- 뷰포트 외부 영역의 자막 데이터를 완전히 Lazy 형태로 동적 페이징 처리하는 기법은 1차 격리 패치 적용 후 안정성 분석에 따라 추가 적용 여부 결정.
덱스 확인 포인트:
- Render Clock 격리 구현 시, SwiftUI `ZStack` 내부에서 `content` 클로저의 Re-evaluation 횟수가 120Hz에서 0Hz(정적 상태)로 격리 및 정제되었는지 SwiftUI Instruments 업데이트 카운터를 통해 필히 증적 확보할 것.
