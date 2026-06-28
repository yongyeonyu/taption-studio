DEX_REVIEW_READY
역할: 한결
범위: Taption NLE boundary publish/projection coalescing C97 review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
결론:
자막 경계 갱신 및 플레이헤드 seek 틱에 따른 active subtitle publisher의 불필요한 ObjectWillChange 재갱신을 Coalescing(병합)하는 C97 사양과 동기화 이탈(Out-of-sync) 리스크 감사를 완료했습니다.

findings:
1. **현재 Owner 함수 및 상태 (Owner States)**
   - **진입점**: `ContentViewModel+Playback.swift` 내의 `syncTimelineNavigationSelection(...)` 및 `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`.
   - **상태 변수**: `@Published` 로 설정되어 UI 뷰포트 상태를 강제 리빌드시키는 `selectedSubtitleID` 및 `selectedSubtitleIndex`.

2. **데이터 유실 및 동기화 위험 (Out-of-sync Risks)**
   - **NLE Resize 드래그 꼬임**: 사용자가 드래그 resize/move 조작 중일 때, coalescing 딜레이로 인해 드래그 최종 완결 시점의 boundary 정보 갱신보다 seek 갱신이 늦게 발행되어 UI 뷰포트가 드래그 이전의 낡은 selected ID를 캐싱하고 엉뚱한 자막으로 롤백 스크롤되어 버리는 정합성 파괴 리스크.
   - **방어**: 드래그 세션 진행 중(`timelineDragSession != nil`)에는 coalescing 갱신을 강제 유보하고, 드래그가 종료되는 `finishSubtitleBoundaryDrag` 초입에 coalescing 캐시를 즉각 플러시(Force flush)하여 state projection 싱크를 맞춤.

3. **최소 Focused Test 및 Connected-iPad Dense NLE Proof Gate**
   - **focused unit test**:
     - *위치*: `ios/TaptionTests/UI/ContentViewModelTests+PlaybackTests.swift`
     - *이름*: `testPlaybackActiveSubtitlePublishCoalescingIntegrity`
     - *검증*: 한 자막 세그먼트 내에서 50회 seek targetFrame을 틱 이동시켜도 ObjectWillChange 방출이 50회가 아닌 최초 1회로 Coalesced 됨을 검사.
   - **Connected-iPad Dense NLE Proof Gate**:
     - *실기기 run*: `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_beta_device_test.sh`
     - *analyzer 검사*: `python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh`

4. **최소 Proof 실행 명령 (플레이스홀더 배제)**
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
- 플레이헤드가 자막이 없는 Gap 구간을 빠르게 스쳐 지나갈 때, coalescing 윈도우 지연으로 인해 gap 리포커싱(selectedSubtitleID = nil)이 누락되는 엣지 케이스 점검.
