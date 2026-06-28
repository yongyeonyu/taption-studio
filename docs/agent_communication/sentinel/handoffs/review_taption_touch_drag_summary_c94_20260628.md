DEX_REVIEW_READY
역할: 서린
범위: Taption compact touch drag summary C94 diagnostics
읽은 파일:
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
- [TimelineTrackpadCompletionPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift)
- [InteractionDiagnosticsLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [test_analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/test_analyze_device_timeline_log.py)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
터치 드래그 세션 진행 시 매 프레임 move 로깅 스팸을 피하고, 최종 완결 시 단 한 줄의 `input_touch_trackpad_drag_summary` 에 풍부한 디버깅 필드를 탑재하는 릴리즈 게이트 하위 호환성 분석을 완료했습니다.

findings:
1. **현재 Summary Fields 와 Hot-Path 부담**
   - **분석**: 매 touch move 틱마다 absolute coordinate 와 디렉토리 Disk I/O 쓰기(`write`)를 수행하면 SwiftUI 메인 스레드(Hot-path) 블로킹으로 120Hz 인터랙션이 무너짐.
   - **해법**: 제스처 기동 중에는 인메모리 카운터(`moveCount += 1`)만 가볍게 누적하고, 제스처가 종료(`finishSubtitleBoundaryDrag`/`cancelSubtitleBoundaryDrag`)되는 단 1회 시점에 백그라운드 스레드에서 요약 레코드 I/O를 수행하여 hot-path 부담을 0%에 수렴시킴.

2. **추가할 가치가 큰 Fields 우선순위 (Priority Fields)**
   - **1순위 (기기 로깅 가능 - 필수)**:
     - `drag_duration_ms`: 제스처 시작부터 완료까지 소요된 총 시간.
     - `move_count`: 세션 내 발생한 총 touch move 틱 횟수.
     - `max_tick_latency_ms`: 틱 간의 최악 지연 차분 (ms). (Hitch 감지용)
   - **2순위 (NLE 트랜잭션 & 렌더링 - 권장)**:
     - `model_commit_latency_ms`: 드래그 완료 후 `subtitles = merged` 반영 시의 NLE 트랜잭션 커밋 소요 시간.
     - `render_rebuild_count`: 드래그 무브 중 자막 뷰 계층 리빌드 횟수.
   - **3순위 (Coalesced / Predicted - 보류)**:
     - `coalesced_touch_count` (XCUI 환경 하에서 검증의 한계가 있어 우선순위 낮음).

3. **Analyzer 하위 호환성 분류 (Hard-gate vs Optional)**
   - **Hard-gate (강제 통과 게이트)**:
     - `drag_duration_ms`: 모든 드래그 요약에 무조건 존재해야 함 (0보다 큼을 검증).
     - `move_count`: 드래그 행위 발생을 보증하기 위해 1 이상임을 검증.
   - **Optional Summary (구버전 로그 호환)**:
     - `max_tick_latency_ms`, `model_commit_latency_ms`: 신규 최적화 패치가 안 된 구버전 로그 수합 시에는 필드가 누락되어 있을 수 있으므로, 해당 필드가 존재하는 경우에만 한계치(`<= 16.7ms`)를 검사하고, 없으면 skip.

4. **Focused simulator + analyzer proof command**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testTimelineTrackpadDragSummaryDiagnostics -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `TimelineTrackpadGesturePolicy` 내에서 드래그 감도 조절(`detail-drag sensitivity 3x reduction`) 변수가 적용된 상태에서의 `cumulative_delta_x` 측정 정합성 점검.
