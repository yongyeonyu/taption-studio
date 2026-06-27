DEX_REVIEW_READY
역할: 서린
범위: playback_active_subtitle_synced diagnostics gating
읽은 파일: [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift), [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
결론: MODIFY-ADOPT (수정 채택 권고)

findings:
- **로그 누락으로 인한 QA 증거 유실 (Lost QA Evidence)**: `playback_active_subtitle_synced` 이벤트는 재생 중 자막 갱신 타이밍을 역추적할 수 있는 중요한 황금 추적 경로(Golden Trail)입니다. 이를 완전히 끄면 재생 중 싱크 어긋남이나 비동기화 현상 발생 시 기기/iCloud 로그를 통한 진단 증거가 완전히 소멸되는 위험이 있습니다.
- **테스트 환경 False Confidence 리스크**: `TaptionUITests` 및 단위 테스트에서 이 동기화 이벤트를 구독하여 자막 동기화 동작 정합성을 검증하고 있습니다. 단순히 플래그 뒤로 모든 로깅을 숨겨두면 기본 설정 테스트 시 동기화 성공 여부를 보장할 수 없게 되며, 겉보기에만 FPS가 향상된 것으로 오판하는 거짓 성능 확신(False Confidence)을 유발할 수 있습니다.
- **오버헤드 영향도 분석**: 자막이 전환되는 순간(수십~수백 프레임에 1회)에만 단발성으로 발생하므로 평상시 I/O 부하는 극도로 낮지만, 성능 계측 노이즈를 제로화하기 위해 메트릭 측정 레인에서 이를 끄는 방향성 자체는 동의합니다.

defer:
- **동적 가드 우회(Modify-Adopt) 적용**:
  1. `ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil` 또는 테스트 프레임워크 런타임 환경 감지 시에는 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS` 플래그 설정 여부와 상관없이 `playback_active_subtitle_synced` 로깅이 강제 활성화되도록 예외 처리(Test Bypass)를 제안합니다.
  2. 성능 벤치마크 계측 전용 스크립트 실행(Metric Lane) 시에만 명시적으로 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=0` 환경변수를 설정하고, 기능 연계/QA 통합 테스트 레인에서는 기본적으로 켜서 수행하도록 테스트 환경을 이원화(Separate Lane)할 것을 권장합니다.

덱스 확인 포인트:
- `ContentViewModel+Playback.swift`에 패치 적용 시 `logAutomation` 호출부 전면에 `capturesSyncDiagnostics` 조건 가드를 치되, 테스트 실행 상태 감지 가드가 Or 조건으로 결합되었는지 검증해야 합니다.
