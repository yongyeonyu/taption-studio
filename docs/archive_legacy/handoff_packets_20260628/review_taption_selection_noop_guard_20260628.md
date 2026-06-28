DEX_REVIEW_READY
역할: 한결
범위: Taption next P0 touch publish-pressure slice review
읽은 파일:
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
`syncTimelineNavigationSelection` 호출 시 동일 ID 재할당을 회피하는 no-op guard 도입의 side-effect 무결성 및 터치 지연(touch latency) 검증에서의 유효 한계 감사 완료했습니다.

findings:
1. **동일 ID 재할당의 Side Effect 검토**
   - **분석**: `selectedSubtitleID` 는 `@Published` 변수로, Seek 또는 Playback 틱마다 동일 ID가 반복 재할당될 때 Combine ObjectWillChange가 연속 기동되어 SwiftUI 뷰 계층에 불필요한 Publish Pressure를 초래함.
   - **부작용 검토**: 자막 포커스 및 Voice-script follow scroll 갱신 로직은 ID의 **실제 변동(Change)** 이 일어날 때만 스크롤/뷰포트 정렬을 트리거하므로, 동일 ID 할당을 no-op 처리해도 런타임 UI 정합성 부작용은 전혀 유발하지 않음.

2. **Crossing another segment emits once 조건**
   - Seek/Playback 도중 플레이헤드가 현재 자막 영역을 벗어나 다른 세그먼트로 **진입하는 시점(Crossing boundary)** 에만 `selectedSubtitleID` 갱신 및 UI Publish 가 딱 1회 발행됨을 보장. 윈도우 스판 내 seek 무브 중의 redundant publish pressure 완벽하게 차단.

3. **Focused unit test 배치 대상**
   - [ContentViewModelTests+PlaybackTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+PlaybackTests.swift) (유실 시 신설) 또는 [ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift) 하위에 `testSyncTimelineNavigationSelectionNoOpForSameID` 를 추가하여, 동일 프레임 연속 seek 호출 시 ObjectWillChange sink 수집 카운트가 늘어나지 않음을 검증.

4. **Touch Latency / NLE Proof 과장 한계 (False-Confidence Risk)**
   - **한계 경고**: 본 no-op 패치는 재생/탐색 시의 UI 렌더링 부하를 줄일 뿐, 사용자가 L-handle을 잡고 터치 드래그할 때 발생하는 `SubtitleBoundaryDragging` 기하 연산 오버헤드와는 무관함.
   - 따라서 실기기 터치 지연 릴리즈 게이트(`input_touch_trackpad_drag_summary` 의 `average_latency_ms`) 돌파 시 이 seek 최적화 패치의 기여도를 과장해서는 안 되며, 터치 반응성 개선은 드래그 lock guard 튜닝이 유일한 실효 해법임을 명시.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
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
- `syncTimelineNavigationSelection` no-op 적용 시, 외부 자막 삭제/Undo 에 따른 자막 포커스 강제 해제(`selectedSubtitleID = nil`) 정합성 처리 흐름 확인.
