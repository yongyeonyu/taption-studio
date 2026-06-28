DEX_REVIEW_READY
역할: 한결
범위: Taption next P0 touch publish-pressure slice review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
결론:
보조 에이전트 Nietzsche가 제안한 `syncTimelineNavigationSelection` 내 early exit 최적화 코드 조각(Nietzsche's slice)의 터치/재생 병행 경합 리스크 및 롤백 복원 무결성을 감사 완료했습니다.

findings:
1. **Nietzsche 코드 조각 감사 (Early Exit Optimization)**
   - **제안 내용**: `syncTimelineNavigationSelection(...)`에서 갱신하려는 `focusedID` 가 현재 활성화된 `selectedSubtitleID` 와 일치할 경우, 추가적인 State Publish 호출을 우회하여 SwiftUI 뷰 계층의 매 틱당 렌더링 압력(Publish Pressure)을 제거.
   - **감사 결과**: 틱 단위로 빈번하게 갱신되는 플레이헤드 위치 갱신 압력을 경감시키는 타당한 Seam으로 판정됨.

2. **Touch Drag와 Playback Selection의 병행 경합 리스크**
   - **리스크**: 타임라인 드래그 resize/move 세션 진행 중에 플레이헤드가 다른 자막 경계를 스쳐가며 `selectedSubtitleID`를 덮어씌울 경우, 에디터의 gesture 락 상태가 취소되거나 복원 데이터(`originalSubtitlesBackup`)의 해시가 일시적으로 오염되는 중대 동기화 리스크.
   - **방어**: 최적화 코드 시작부에 `guard timelineDragSession == nil else { return }` 가드를 명시하여, 드래그 진행 중에는 플레이헤드에 의한 포커스 변경을 강제 유보(Lock/Defer)시켜야 함.

3. **롤백 정합성 및 캐시 미스 대응 (Rollback Safety)**
   - **리스크**: Undo/Redo 기동으로 자막 목록이 복구되어 데이터 해시가 변동되었을 때, `selectedSubtitleID` 문자열 값이 우연히 이전 포커스 ID와 일치하여 early exit 분기를 기동할 경우, 새로 덮어써진 자막 정보의 뷰포트 스크롤 갱신이 무시되는 렌더링 락(Freeze) 현상.
   - **대책**: ID 비교 이외에 자막 리스트의 history revision ID(`historyVersion`) 혹은 subtitles hash를 교차 검증하여 변동 감지 시 early exit를 강제 바이패스하는 롤백 가드 수립.

4. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testSyncTimelineNavigationSelectionDuringDrag -quiet
     ```
   - **iPad Run**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_beta_device_test.sh
     ```
   - **분석기 검증 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `syncTimelineNavigationSelection` 최적화가 재생 중 뷰포트 자동 스크롤(Auto-follow scroll) 컴포넌트에 프레임 딜레이를 유발하지 않는지 확인.
