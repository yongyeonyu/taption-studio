DEX_REVIEW_READY
역할: 한결
범위: Taption C96 implementation risk cross-check
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
C96 임시 자막 정리 구현 직전, 드래그 진행 지연과의 병행 경합에 따른 데이터 유실(Data-loss)을 원천 차단하는 가드 조건 및 로깅 컴팩트 사양의 아키텍처 크로스체크를 완료했습니다.

findings:
1. **데이터 유실 차단 최소 가드 조건 (DLP Conditions)**
   - **가드 1 (User Edit)**: `whisperProgressiveProtectedRanges[segment.id] != nil` (수동 텍스트 수정 세그먼트 보존).
   - **가드 2 (Active Drag)**: `timelineDragSession != nil` (타임라인 드래그 조작 진행 중인 임시 영역 보존).
   - **가드 3 (Origin Channel)**: `segment.source != Self.whisperProgressiveRecognitionSourceLabel` (수동 추가 또는 외부 srt 자막 보존).
   - **가드 4 (Boundary Lock)**: `protectedRanges.contains { Self.rangesOverlap(segment, $0) }` (드래그 완료 후 락 범위와 겹치는 세그먼트 보존).

2. **실제 존재하는 테스트 스타일 (Existing Test Style)**
   - **스타일**: Swift Testing `TaptionTests` 에 수립된 비동기 Mock recognition stream 주입 방식.
   - **검증**: `ContentViewModel.mock()` 상태 하에 임시 자막 세그먼트를 임의 바인딩하고, stream의 cancellation Task 및 error propagation을 비동기 스레드에서 직접 모사한 뒤, `selectedSubtitleID` 및 `subtitles` 의 차분 개수를 검증하는 Swift Testing framework 스타일.

3. **Beta Proof 에 기입할 Compact Field 제안 (C96 Diagnostics)**
   - **레코드**: `cleanup_temporary_segments_summary`
     - `removed_row_count`: 정리된 unprotected 임시 자막 수.
     - `retained_protected_row_count`: 유실 방지로 삭제 면제 및 보관된 protected 자막 수.
     - `cleanup_reason`: `user_cancellation` 또는 `engine_error`.
     - `cleanup_duration_ms`: 필터링 연산에 소요된 틱 시간.

4. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testWhisperProgressiveCancellationClearsOnlyUnprotectedSegments -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- cancellation과 drag가 동시 취소되는 엣지 케이스 시, subtitles backup 롤백 복원과 temp segment cleanup의 우선순위 연쇄 처리 흐름 점검.
