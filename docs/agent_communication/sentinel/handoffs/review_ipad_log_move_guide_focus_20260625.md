# DEX_REVIEW_READY: iPad Log Move Guide & Text Focus Diagnosis

iCloud 로그 `TaptionLogs-20260625-142304.txt`를 기반으로 자막 경계 드래그 튐 및 텍스트 편집 포커스 이탈 현상을 정밀 진단했습니다. 이 Handoff는 코드 직접 수정을 금지하는 규칙에 따라 오직 분석 및 설계 가이드만 전달합니다.

## 1. singleEdgeMove 스냅 가이드라인 고정 및 튐 현상 진단

### 현상 및 로그 증거
- 로그에서 `singleEdgeMove` 드래그 도중 `adjusted_target_frame`은 계속해서 변화(128 -> 120 -> 117 -> 89 -> 2 등)하고 있습니다.
- 그러나 UI에 매핑되어 그려지는 가이드라인 기준인 `segment_move_cursor_frame` (즉 `segmentMoveInsertionCursorFrame`)은 매 틱마다 드래그 시작 시점의 프레임인 `131`로 고정되어 갱신되지 않는 현상이 발생합니다.
- 드래그 릴리즈 시점에 최종 위치로 한 번에 자막 경계가 이동되면서 화면 상에서 튐(Jump) 현상이 목격됩니다.

### 원인 가설
- `SubtitleFrameTrackGestureManager+Drag.swift` 내 `updateBoundaryDragPreview` 함수에서 `behavior == .singleEdgeMove` 조건일 때 `applySegmentMoveInsertionCursorFrame`를 호출하여 내부 상태는 변경하고 있습니다.
- 그러나 바로 아래에 위치한 `guard behavior != .singleEdgeMove else { return }` 가드로 인해 `dragPreviewClock.scheduleBoundaryFrameRanges`와 같은 UI 렌더링 갱신 스케줄링 트리거가 조기에 차단(Return)됩니다.
- 이로 인해 드래그 틱 도중에는 실시간 UI 바인딩 갱신이 누락되어 가이드라인 좌표가 화면에 반영되지 않다가, 드래그 종료 시점의 릴리즈 로직에서 갱신이 일어나면서 튀는 정합성 어긋남이 발생합니다.

### 추천 수정 방안 (가이드)
- `SubtitleFrameTrackGestureManager+Drag.swift` 의 early return 조건 또는 `dragPreviewClock` 스케줄러 진입 시점을 분석하여, `singleEdgeMove` 제스처 도중에도 스냅 가이드라인 렌더링을 업데이트할 수 있는 갱신 패스를 열어주어야 합니다.
- (예: `guard behavior != .singleEdgeMove` 가드를 제거하거나, singleEdgeMove용 개별 스케줄러 틱 갱신 로직을 추가하는 방향)

---

## 2. editor_text_editing 포커스 이탈 (focus_transfer_cancelled) 현상 진단

### 현상 및 로그 증거
- 사용자 내비게이션 혹은 타임라인 스크롤 등 미세 조작 도중에 `input_text_navigation_lifecycle` 및 `keyboard_focus_lifecycle_trace` 이벤트에서 즉시 `phase: focus_transfer_cancelled`가 유입되는 로그가 약 1~2초 간격으로 밀도 높게 유입되었습니다.
- 이로 인해 활성화되어 있던 텍스트 에디팅 세션이 갑작스럽게 취소되고 에디터 포커스가 풀리는 현상이 나타납니다.

### 원인 가설
- **가설 A (스크롤/내비게이션 간섭)**: 사용자의 터치 미세 제스처가 뷰포트 드래그(`timeline_user_navigation` phase: `began`)로 감지되는 순간, 뷰포트 제스처 정책에서 텍스트 에디팅 상태를 능동적으로 보존하기 위해 활성화되어 있는 `cancels_pending_text_editing_transfer` 혹은 포커스 해제 액션이 즉시 실행되어 펜딩 중이던 텍스트 포커스 트랜잭션이 취소됩니다.
- **가설 B (타이머/경쟁 조건)**: `SubtitleEditHistoryFocusResolver`와 `ContentViewModel.swift` 간의 키보드 보존 상태 타이머(`preserveRecentTimelineFocusGraceKeyboardCollapse`) 간에 경쟁이 생겨, UI 상태 업데이트 주기 내에 정식으로 포커스 복원이 완료되지 못하고 타임아웃/취소 처리됩니다.

### 추천 수정 방안 (가이드)
- 터치 및 드래그 제스처 감지 시 스크롤 이동량이 최소 임계값(예: panning threshold) 이하인 경우에는 포커스 해제 트리거가 일어나지 않도록 감도를 조절합니다.
- `ContentViewModel.swift` 및 `EditorTextInputNavigationController.swift` 내부에서 포커스 트랜잭션 수명 주기(`focus_transfer_cancelled`)가 발생하는 조건 분기를 점검하고, 명시적 내비게이션 인텐트가 아닐 경우에는 복원 기조를 끝까지 유지하도록 grace period 타이밍을 재배치합니다.

## 3. 영향 영역 및 검증 계획

### 관련 파일 소유자 (Owner Focus)
- `Taption/UX/Editor/SubtitleFrameTrackGestureManager+Drag.swift`
- `Taption/UI/Editor/ContentViewModel.swift`
- `Taption/UI/Editor/TimelineTrackpadView.swift`

### 검증 방법
- **Unit Test**: `EditorTextInputNavigationControllerTests` 등에서 강제 제스처 유입 시 포커스 락 유지를 확인하는 시나리오 테스트 실행.
- **Manual Verification**: iPad 시뮬레이터 또는 실기기에서 `singleEdgeMove` 제스처를 조작하여 드래그 중간에도 빨간색 점선 스냅 가이드라인이 부드럽게 실시간으로 따라오는지 눈으로 확인하고, 텍스트 포커스 도중 타임라인 미세 터치 시 키보드가 내려가거나 이탈하지 않는지 재현 테스트 진행.
