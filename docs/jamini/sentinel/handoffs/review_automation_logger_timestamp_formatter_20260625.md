DEX_REVIEW_READY
역할: 서린
범위: P3 AutomationLogger timestamp formatter cache review
읽은 파일: [AutomationLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift), [InteractionDiagnosticsLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift)

결론:
`ISO8601DateFormatter`는 재생/동작 로깅 시 틱마다 호출되므로 생성 비용이 비쌉니다. 전역 인스턴스는 스레드-세이프하지 않아 사용할 수 없으므로 `Thread.current.threadDictionary`를 사용하는 per-thread 캐싱 설계는 스레드 경합(Race Condition)을 원천 차단하면서 할당 오버헤드를 극적으로 줄이는 매우 적절한 구조입니다. 다만 **(1) 디바이스 타임존 전환 시 시간 드리프트**, **(2) 밀리초(.withFractionalSeconds) 파싱 규격 불일치**, **(3) 백그라운드 GCD 스레드 내 딕셔너리 잔존 메모리** 요소를 사전 통제해야 합니다.

findings:
1. **Thread.current.threadDictionary 캐싱의 이점**:
   - `ISO8601DateFormatter` 및 `DateFormatter` 계열은 Thread-Safe하지 않은 대표적인 UIKit/Foundation 클래스로서, 전역 `static let`을 공유하면 멀티스레드 환경에서 메모리 오염이나 크래시가 납니다.
   - 스레드별 개별 사전(`threadDictionary`)에 포맷터를 1회 바인딩하여 재사용하는 방식은 `NSLock` 등 동기화 비용 없이 완전한 스레드 안전성(Thread-Safety)을 확보하며 allocation 오버헤드를 우회할 수 있습니다.
2. **QA 잠재 리스크 (False-Confidence)**:
   - **Timezone Drift (타임존 드리프트)**: 포맷터 초기화 시 타임존을 고정하지 않을 경우, 앱 실행 도중 디바이스의 시스템 타임존이 동적으로 변경(예: 비행 이동 등)되면 캐싱된 이전 타임존 오프셋이 계속 기록되어 시간 왜곡이 발생합니다. (타임존을 UTC/GMT로 고정 생성하거나 변경 감지 시 무효화가 필요).
   - **Fractional Seconds Formatting Parity**: 소수점 3자리 밀리초 표기 규격(`.withFractionalSeconds`)이 캐시 포맷터의 상태에 따라 미세하게 생략되거나(0밀리초일 때 생략되는 경우 등) 달라지면, 기존 자동화 로그 파서 및 정규식 검증 테스트가 오작동할 수 있습니다.

defer:
- **구조적 구현 권장안**: 캐시 포맷터 인스턴스 생성 시 `timeZone = TimeZone(secondsFromGMT: 0)`(UTC 고정) 및 `locale = Locale(identifier: "en_US_POSIX")` 설정을 고정 주입하여 디바이스의 국가/타임존/시간 규칙 변화에 로그 스키마가 오염되지 않도록 보장해야 합니다.

덱스 확인 포인트 (Must-run/QA 검증 최소 게이트 4개):
1. **Multi-threaded Stress & Thread-Safety Test**: 10개의 병렬 GCD global queue에서 동시에 수만 번 `log`를 호출 시 크래시나 로그 교착 현상이 없는지 스레드 안전성 테스트.
2. **Timestamp Regex/Format Compatibility Check**: 캐싱 후 생성된 문자열의 소수점 자릿수 및 포맷 규격이 이전 `ISO8601DateFormatter` 직접 할당 생성 결과물과 100% 동일(문자열 레벨 동등성)한지 확인.
3. **AutomationLogger & InteractionDiagnosticsLogger Test Suite Run**: 기존 타임라인 진단 테스트 케이스(`AutomationLoggerTests.swift` 등)를 수행하여 타임스탬프 파싱 어서트 실패가 발생하지 않는지 검증.
4. **Timezone Transition Dynamic Consistency Check**: 앱 구동 상태에서 강제로 시스템 타임존을 스위칭한 뒤 기록되는 로그의 시간이 세계 표준시(UTC) 일관성을 유지하는지 확인.
