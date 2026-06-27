DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: NLE Diagnostics Final Gate Log Gaps (automation_session_id & metrics)
읽은 파일:
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)

결론:
실기기 최종 검증 게이트의 NLE 메트릭 파서(`analyze_device_timeline_log.py`)가 통계 및 정합성 감사를 수행할 때 발생하는 `automation_session_id` 누락 현상과 고빈도 성능/코덱 메트릭 부재의 세부 원인을 규명하고, 최소 영향도 구현안을 정리했습니다.
`BetaDeviceTestRunner.swift`에서 직접 기록하는 `beta-device-test.jsonl`이 전역 로깅 흐름(`AutomationLogger.swift`)의 세션 ID 주입 로직을 우회하고 있으며, 실시간 재생 중의 렌더 패킷 및 프레임 드랍 수집 구조가 유입되지 않는 문제를 해결해야 합니다.

findings:
### 1. `automation_session_id` 누락 원인 (Beta Test Log)
- **우회 로직**: `BetaDeviceTestRunner.swift` 내의 `BetaDeviceTestFileEventLogger` 클래스는 `AutomationLogger.swift`를 통하지 않고 `AutomationLogRecord` 구조체를 직접 인스턴스화하여 `beta-device-test.jsonl`에 인코딩 및 기록합니다.
- **세션 식별자 매핑**: `AutomationLogger.automationSessionID`를 `fields["automation_session_id"]`로 강제 매핑하려고 시도하나, `app_launched` 및 `diagnostic_session_started` 이벤트가 `beta-device-test.jsonl`에 정상 포맷으로 기록되지 않고 `latest.jsonl`에만 잔류하고 있어서, `analyze_device_timeline_log.py`의 `latest_launch()` 탐색(`SESSION_ANCHOR_EVENTS` 매칭)에서 세션 정보를 복구할 수 없는 충돌 상태입니다.

### 2. NLE 렌더/플레이백/코덱 메트릭 필드 누락
- **샘플 부재**: `BetaDeviceTestRunner.swift`는 재생 제어 및 비주얼 어설션 수행 이력만 `beta-device-test.jsonl`에 기록할 뿐, 실제 미디어 재생 시의 `timeline_render_packet_sample`, `timeline_playback_render_frame_drop`, `playback_performance_sample` 등의 고빈도 메트릭 레코드를 획득하지 못합니다.
- **수집 분리**: 해당 성능 로그들은 글로벌 `latest.jsonl`에 기록되고 있으나, `run_beta_device_test.sh` 셸 실행 시에는 테스트용 개별 파일인 `beta-device-test.jsonl`만 대상 파일로 카피 및 연동하기 때문에 분석기 단계에서 모든 성능 메트릭이 누락 판정을 받게 됩니다.

### 3. Log Collection & Analysis Shell의 개선 대책 (최저 리스크 방안)
- **통합 로깅 구조**: `run_beta_device_test.sh` 수집 단계에서 `latest.jsonl`을 함께 복사하여 분석기에 두 파일(`latest.jsonl`과 `beta-device-test.jsonl`)을 동시에 공급할 수 있도록 `--latest` 매개변수 바인딩을 조정하는 방안.
- **세션 앵커 강제 생성**: `BetaDeviceTestRunner.swift`의 `setup` 또는 `reset` 세션 기동 단계에서 `diagnostic_session_started`와 `app_launched` 이벤트를 `beta-device-test.jsonl` 파일 내에 직접 기록하여 파서가 정상 탐지할 수 있도록 보장해야 합니다.
- **코덱 및 메트릭 기록 연결**: 재생 시나리오가 시작될 때 `TaptionEncoder` 및 `AVPlayer` 재생 틱 단위에서 발생한 렌더 패킷과 프레임 드랍 통계를 `BetaDeviceTestFileEventLogger.log` 메서드로 복제 또는 포워딩하는 얇은 가교 클래스를 배치하여, 단일 파일 내에 핵심 메트릭 검증 데이터를 통합하는 설계가 가장 안전합니다.

defer:
- `analyze_device_timeline_log.py`에서 두 개 이상의 분산 로그 경로(`latest.jsonl` 및 `beta-device-test.jsonl`)를 단일 타임스탬프 기준으로 정렬 병합하는 로그 믹서 기능 추가.

덱스 확인 포인트:
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift#L152)의 `BetaDeviceTestFileEventLogger.log` 메서드 진입부에 `app_launched` 앵커 이벤트를 강제 삽입하여 세션 파서를 만족시켜야 하는 점.
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh#L311)에서 `--latest` 인수 값으로 테스트 전용 로그가 아닌 앱 글로벌 복사 로그(`$AUTOMATION_LOG_COPY_PATH`)와 `beta-device-test.jsonl` 데이터를 상호 검증 및 참조하게 구성하는 점.
