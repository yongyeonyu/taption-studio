DEX_REVIEW_READY
역할: 서린
범위: Taption syncTimelineNavigationSelection no-op guard implementation review
읽은 파일:
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
`syncTimelineNavigationSelection` 의 no-op guard 최소 패치와 관련한 nil/gap/crossing 전이 정합성, 드래그/해시 가드 적정성 및 XCTest 작성 구조 감사를 완료했습니다.

findings:
1. **nil/gap/crossing transitions 정합성 검증 (Transition Safety)**
   - **nil -> nil**: 동일한 nil 상태일 때 early exit를 타므로 불필요한 ObjectWillChange 방지 (정상).
   - **gap transition (빈 구간 진입)**: 자막 구간에서 자막이 없는 구간으로 seek 할 때, 기존 ID에서 `nil` 로 바뀜. `selectedSubtitleID != focusedID` 가 성립하여 guard를 통과하므로 `selectedSubtitleID = nil` 이 정상적으로 1회 재할당되어 UI 포커스 해제 전파가 일어남 (정상).
   - **crossing transition (경계 교차)**: 자막 ID가 바뀌는 순간에 `selectedSubtitleID != focusedID` 가 성립해 guard를 통과하고 새로운 ID가 할당되어 리포커싱 전파가 1회 일어남 (정상).
   - **결론**: Optional 비교 guard는 nil/gap/crossing transitions의 모든 유효 동작을 깨뜨리지 않고 정합성을 완벽하게 유지함.

2. **active timelineDragSession 및 history-hash guard 제안의 적절성**
   - **timelineDragSession 가드**: **필수적임.** 자막 드래그 바운더리 편집 중에 플레이헤드가 경계를 스쳐지나가며 `selectedSubtitleID`가 강제로 변경되어 드래그 상태가 꼬이는 것을 방어하기 위해 `guard timelineDragSession == nil else { return }` 가드는 반드시 기입되어야 함.
   - **history-hash 가드**: **불필요함(Over-engineering).** Undo/Redo 시 자막 목록의 전면 교체 렌더링은 어차피 subtitles 리스트 할당 채널이 담당하므로, selectedSubtitleID 갱신 로직에서 history hash 까지 대조하는 것은 과설계에 해당함.

3. **selectedSubtitleID publisher 관찰 테스트 위치와 형태**
   - **위치**: [ContentViewModelTests+PlaybackTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+PlaybackTests.swift) 하위.
   - **형태**:
     ```swift
     @Test func testSyncTimelineNavigationSelectionEmitsOnceOnSameID() {
         let viewModel = ContentViewModel.mock()
         var publishCount = 0
         let cancellable = viewModel.$selectedSubtitleID.sink { _ in
             publishCount += 1
         }
         viewModel.syncTimelineNavigationSelection(targetFrame: 100)
         viewModel.syncTimelineNavigationSelection(targetFrame: 100)
         viewModel.syncTimelineNavigationSelection(targetFrame: 100)
         XCTAssertLessThanOrEqual(publishCount, 2) // nil 초기값 수신 + 1회 할당
         cancellable.cancel()
     }
     ```

4. **Rerun할 focused proof**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -quiet
     ```
   - **분석기 검증 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- gap transition 발생 시, selectedSubtitleID가 정상적으로 nil 해제되며 Voice-script 패널의 하이라이트가 즉각 소멸하는지 확인.
