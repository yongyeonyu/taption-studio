DEX_REVIEW_READY
역할: 서린
범위: touch-widget diagnostic slice: trackpad drag summary logging, analyzer/test only
읽은 파일:
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift)
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
결론:
터치 지연 및 렌더링 부하를 예방하기 위해 per-move 로깅을 차단하고, 세션 완결 시점에 1회 요약 발행하는 `input_touch_trackpad_drag_summary` 구조의 타당성을 검토하여 필수 테스트 및 낡은 로그(Stale-log) 방어책을 수립했습니다.

findings:
1. **Per-Move 로깅 차단 및 Per-Drag 요약 아키텍처**
   - **타당성**: 제스처 이동(`onChanged` 콜백)마다 매번 I/O 로그를 찍는 per-move logging은 디바이스 로깅 병목 및 뷰 갱신 지연을 일으켜 120Hz visual cadence를 손상시킵니다. 터치 제스처 종료(`onEnded`) 시점에만 1회 `input_touch_trackpad_drag_summary`를 찍는 구조로 설계되어야 합니다.
   - **요구 필드 매핑**:
     - `touch_move_to_visual_ms`: 터치 감지 시점부터 뷰포트/플레이헤드가 최종 갱신될 때까지의 전파 지연.
     - `touch_sample_rate_hz`: 제스처 틱의 수집 주기율.
     - `coalesced/predicted totals`: iOS UIEvent가 리포트하는 coalesced/predicted 터치 포인트 총 누적량.
     - `model_commit_count_per_drag`: 드래그 중 발생한 VM 데이터 커밋 횟수. (NLE 설계 상 드래그 완료 전까지는 `0` 유지 확인 필수)
     - `snap lookup count/time`: 이진 탐색 스냅 후보 탐색 빈도 및 연산 소요 시간.
     - `render rebuild count`: Metal 타임라인 렌더 패킷 재생성 횟수.
     - `swiftui publish count`: SwiftUI invalidation 발생 횟수.
     - `current-session marker`: 세션 식별 UUID.

2. **Must-Run Focused Tests (반드시 실행할 테스트)**
   - `TimelineTrackpadGesturePolicyTests.swift`: 두 손가락 슬라이스 제스처 분기 및 singleFingerDecision/twoFingerDecision 임계값 적합성 검증.
   - `TimelineScrubSeekCoalescerTests`: 고빈도 드래그 입력에 대한 Coalescing(합산) 로직 작동 여부 검증.

3. **Stale-Log Risks (낡은 로그 리스크)**
   - **세션 누수**: 드래그 도중 다른 passthrough 제스처로 인해 터치 강제 취소(Touch Cancel)되거나 팝업 등이 열려 `onEnded` 트리거를 거치지 않고 세션이 종료될 경우, 기존의 누적 틱 데이터(predicted totals, snap lookup count 등)가 초기화되지 않고 메모리에 잔존하여 **다음 정상 드래그 세션의 요약 로그에 합산 누적되는 오염 리스크**.
   - **방어**: 제스처 시작(`onStarted`) 진입 시점에서 기존 누적 통계 인스턴스를 강제로 clear/new 인스턴스로 교체하는 초기화 락 보장 필요.

defer: (none)
덱스 확인 포인트:
- `TimelineTrackpadTouchSurface.swift` 내의 `DragGesture.onEnded` 및 `onChanged` 시점의 통계 인스턴스 라이프사이클 클리어 시점 검토.
