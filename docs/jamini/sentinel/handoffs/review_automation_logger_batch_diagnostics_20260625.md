DEX_REVIEW_READY
역할: 서린
범위: P3 AutomationLogger batch diagnostics 후보
읽은 파일: [AutomationLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift), [TimelineRenderDiagnosticsView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderDiagnosticsView.swift)

결론:
`AutomationLogger`에 일괄 파일 쓰기 API(`logBatch`)를 도입하고 진단 뷰의 4~5개 연속 로그를 배치화하는 설계는 I/O 시스템 콜을 1/5로 축소하는 우수한 성능 보완책입니다. 그러나 **(1) 배치 인코딩/기록 과정에서 로그 순서(Log Ordering) 뒤바뀜 리스크**, **(2) 외부 UI 테스트 에이전트의 로그 폴링(Wait Loop) 타이밍 타임아웃 리스크**, **(3) 다중 스레드 호출 시의 Lock 경합으로 인한 오디오/렌더링 틱 지연** 등 QA 관점의 잠재 회귀 요소를 신중히 통제해야 합니다.

findings:
1. **현재 I/O 비효율의 원인**:
   - `TimelineRenderDiagnosticsView`는 매 2초 혹은 렌더 시그니처 변경 시마다 `timeline_render_packet_sample`, `timeline_ui_state_trace`, `timeline_render_cadence_trace`, `timeline_interaction_state_trace` 등의 이벤트를 각각 `log()`로 기록합니다.
   - 이는 매번 lock 획득, 파일 오픈/포지셔닝/라이팅/클로즈 과정을 4~5회 반복 수행하여 심각한 File I/O 병목을 유발합니다.
2. **logBatch API의 효율성**:
   - `logBatch` 내에서 단 1회의 Lock 세션을 쥐고, 각 이벤트를 개별 인코딩하여 단일 `Data` 버퍼에 `\n` 바이트와 함께 Concatenate한 후, **1회의 FileHandle 쓰기**로 해결하면 버퍼링 대기 지연(Buffered Latency) 없이 즉각적인 디스크 일관성(Immediate Visibility)을 유지할 수 있습니다.

defer (False-Confidence Risks):
1. **Log Ordering (순서 뒤바뀜) 위험**:
   - 일괄 기록 시 배열 내 인덱스 순서대로 버퍼가 이어붙지 않거나 병렬 스레드의 로그가 배치 중간에 섞여 들어오면, 자동화 테스트 파이프라인에서 순서대로 로그 흐름을 검증하는 파서들이 크래시나 어서트 실패를 유발합니다.
2. **UI Test Wait Loop Timeout 위험**:
   - 테스트 자동화 에이전트(예: Node.js/Python runner)가 `latest.jsonl`에 특정 이벤트가 출현하는지 대기(Polling)할 때, 배치 처리가 하나의 쓰기 트랜잭션으로 파일에 뒤늦게 한꺼번에 안착하면 지연 및 타임아웃이 발생할 수 있습니다.
3. **Lock Contention (락 경합 및 렌더/오디오 스레드 블로킹)**:
   - 4~5개 로그의 JSON 인코딩 연산 전체를 `lock.lock()` 내부에서 처리하면 락 유지 시간이 늘어납니다. 이 시점에 백그라운드 오디오 스레드(VAD 등)에서 개별 `log()`를 쓰려고 대기할 경우, 오디오 스레드 락업 또는 렌더 틱 프레임 드롭(Hitch)이 유발될 수 있습니다.

덱스 확인 포인트 (Must-run tests 제안 - 4개):
1. **Automation Test Pipeline Parsing Validation**: 배치 기록 이후 JSONL 파일 내 로그 줄 순서가 전송한 인덱스 순서대로 보장되어 기존 파서에서 에러 없이 수집되는지 검증.
2. **UI Test Wait Polling Sync Check**: 자동화 테스트 에이전트가 폴링 대기하는 UI Test Suite를 구동해 타임아웃 오류가 발생하지 않는지 검사.
3. **Thread Contention & Lock Block Time Profiling**: 메인 스레드가 대형 배치 이벤트를 인코딩/기록하는 동안 백그라운드 스레드의 개별 로그 락 대기 시간이 1ms 이하로 제한되는지 Instruments Thread 분석으로 통과 확인.
4. **Schema Compliance & session_id Mapping Test**: 배치 데이터의 `automation_session_id`와 `timestamp` 포맷이 손실/왜곡되지 않고 정상 파싱되는지 검증.
