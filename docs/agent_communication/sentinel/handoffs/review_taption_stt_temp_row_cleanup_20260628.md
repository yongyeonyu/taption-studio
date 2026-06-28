DEX_REVIEW_READY
역할: 서린
범위: Taption C96 STT cancel/failure temp-row cleanup review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
progressive STT의 취소/실패 발생 시 임시 자막(`.recognizing`) 찌꺼기 행을 소멸시키되, 사용자가 수동 편집하여 보호된 행(Protected rows)을 안전하게 보존하는 파일 단위 정리 정책 감사를 완료했습니다.

findings:
1. **취소/실패/완료 이벤트의 Owner Path 감사**
   - **이벤트 핸들러 진입점**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift) 내의 `cancelWhisperProgressiveRecognition()` 및 `handleWhisperProgressiveError(_:)`.
   - **정리 훅 배치**: 백그라운드 transcribing Task가 해제되는 시점에 `cleanupTemporaryRecognizingSegments()` 를 기동하여, UI 자막 목록인 `subtitles` 에 떠 있는 임시 `.recognizing` 행들을 제거함.

2. **사용자 편집 보호 행 삭제 금지 조건 (Do Not Delete Protected Rows)**
   - **규칙**: ASR 진행 중 사용자가 직접 수정한 세그먼트는 `whisperProgressiveProtectedRanges[segment.id]` 에 보존됨.
   - **예외**: 임시 자막 정리 루프에서 `segment.state == .recognizing` 일지라도 `whisperProgressiveProtectedRanges[segment.id] != nil` (사용자 편집/드래그 완료)인 행은 **소멸 대상에서 제외하고 자막 리스트에 유지**해야 데이터 유실(Data Loss)을 방지함.

3. **최소 Focused Test 사양**
   - **테스트 파일**: `ios/TaptionTests/UI/ContentViewModelTests+WhisperProgressiveTests.swift`
   - **테스트 이름**: `testWhisperProgressiveCancellationClearsOnlyUnprotectedSegments`
   - **검증 시나리오**:
     - 임시 세그먼트 2개 생성 (A: 미수정 상태, B: 수동 수정되어 `whisperProgressiveProtectedRanges` 에 기재됨).
     - `cancelWhisperProgressiveRecognition()` 실행.
     - `XCTAssertFalse(subtitles.contains(A))` 및 `XCTAssertTrue(subtitles.contains(B))` 만족 검증.

4. **거짓 신뢰 리스크 (QA 관점)**
   - **보호 이탈 유실 리스크**: 사용자가 자막 편집을 완료하지 않고 드래그 '진행 중'일 때는 락 딕셔너리에 아직 등록되지 않은 상태임. 이 찰나에 STT 취소가 비동기로 돌면 드래그 중인 텍스트가 보호받지 못하고 휘말려 지워지는 리스크 (드래그 세션 활성 여부인 `timelineDragSession != nil` 도 삭제 면제 조건에 포함해야 안전함).

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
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
- cancellation 동작이 SwiftUI MainActor 큐에 오버헤드를 주지 않도록, segment filtering 연산의 비동기 격리성 확인.
