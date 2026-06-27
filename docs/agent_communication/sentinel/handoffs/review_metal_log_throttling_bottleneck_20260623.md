DEX_REVIEW_READY
역할: 유진, 서린
범위: Throttling bottleneck and frame drops due to spam logging during timeline scroll/playback
읽은 파일: [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift), [AutomationLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift)
결론: ADOPT

findings:
- **실시간 Offset에 의한 geometrySignature의 실시간 변경**:
  - `TimelineInputOverlayView.swift` 내의 `logBoundaryTargetSnapshot`에서 디바이스 진단 및 테스팅 로깅을 위한 `geometrySignature`를 조합할 때, 실시간 스크롤 및 재생에 의해 매 프레임 지속적으로 변하는 `packet.layout.contentOffsetX` 값이 signature의 문자열 값에 포함되어 있습니다.
- **스로틀 무효화로 인한 로깅 루프 폭주**:
  - `boundaryTargetSnapshotThrottle`은 동일한 signature에 대해 일정 주기(예: 0.5초) 동안 중복 로깅을 막아야 하지만, `contentOffsetX`의 지속적인 변동 때문에 매 프레임 `geometrySignature`가 갱신되어 동일성 판정이 우회됩니다.
  - 이로 인해 스크롤이나 재생 중 초당 최대 120회까지 AutomationLogger.shared.log() 파일 IO가 발생하며, 디바이스 렌더링 스레드의 ProMotion(120Hz) 프레임 드랍을 직접적으로 초래합니다.

defer:
- **최소 패치 후보 설계**:
  1. **실시간 변수 제거**: `geometrySignature` 문자열 구성에서 `packet.layout.contentOffsetX` 및 contentMidpoint/windowMidpoint의 실시간 물리 좌표를 원천 제외합니다. 대신 boundary의 index나 segment ID와 같은 구조적 속성만을 identity 및 geometry의 고정 키로 사용하도록 설계를 보강합니다.
  2. **스크롤/재생 감지 디바운스**: 스크롤(pan) 또는 비디오 재생 상태가 활성화(active)되어 있는 동안에는 boundary snapshot 로깅 트리거 자체를 펜딩시키고, 움직임이 멈춘(idle/ended) 상태에서만 최종 1회 기록하도록 디바운스(Debounce) 설계를 제안합니다.

덱스 확인 포인트:
- 타임라인을 강하게 스크롤하거나 재생을 유지하는 상황에서 디버그 콘솔 및 로그 파일에 `boundary_target_snapshot` 관련 기록이 매 프레임 폭주하지 않고 스로틀링이 적용되어 조용히 동작하는지 확인해야 합니다.
