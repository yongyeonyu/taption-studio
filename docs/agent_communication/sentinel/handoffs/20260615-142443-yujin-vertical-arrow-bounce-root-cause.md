# DEX_REVIEW_READY

- **역할**: 유진 (editor workflow / interaction clarity)
- **범위**: vertical floating arrow bounce root cause
- **읽은 파일**:
  - [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
  - [SubtitleEditModeCoordinator.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift)
  - [SubtitleEditorScrollFollowPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift)
  - [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
  - [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

---

## 결론 및 Findings
iPad 세로모드에서 플로팅 위/아래 네비게이션 화살표 입력 시 자막 에디터 및 타임라인 선택 영역이 튕기는(bounce) 버그의 근본 원인과 해결 방안 검토 결과입니다. (구현 없음)

1. **Root Cause (원인)**: 위/아래 네비게이션 포커스 이동 시, 비동기 blur/focus 간극에 의해 키보드가 일시 리사인되는 현상(Flicker)이 발생해 뷰포트 가용 높이와 스크롤 영역(`viewportWidth` 등)이 급변하는 레이아웃 변동이 유발됩니다. 동시에 `timelineSelectionFocusToken`이 변경되며 `syncSelectionCenterIfNeeded` 스크롤 갱신이 충돌하여 좌표 왜곡에 의한 bounce가 발생합니다.
2. **Root-Fix Seam 1 (Scroll Lock)**: `textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil`이거나 키보드 유전 락 동작 등 포커스 전이 트랜잭션 중에는 `TimelineViewportCanvas`의 `syncSelectionCenterIfNeeded` 자동 스크롤 동작을 일시 차단(Hold)합니다.
3. **Root-Fix Seam 2 (Post-Focus Sync)**: 네비게이션 전이 트랜잭션이 완료되어 새 UITextView 등록 및 키보드 높이 안착이 완전히 끝난 시점에 비로소 타깃 세그먼트로의 뷰포트 중앙 정렬 스크롤이 최종 1회 실행되도록 흐름을 보장합니다.
4. **가장 작은 Test 포인트**: `EditorTextInputNavigationControllerTests`에 전이 트랜잭션의 시작과 완료 이벤트를 모킹 주입하고, 트랜잭션 진행 상태 동안 스크롤 동기화 lock Flag의 활성화 및 해제 여부를 단언(Assert) 검증하는 테스트 케이스를 추가합니다.
