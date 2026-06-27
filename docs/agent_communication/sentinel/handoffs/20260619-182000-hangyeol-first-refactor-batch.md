DEX_REVIEW_READY
역할: 한결
범위: first executable refactor batch only
읽은 파일:
- implementation_plan.md
- .agents/reviewer_hankyeol_editor_refactor_review/handoff.md
- .agents/reviewer_seorin_editor_refactor_qe_review/handoff.md
- docs/agent_communication/sentinel/handoff.md

결론:
이번 dirty worktree에서 가장 먼저 착수해야 할 최우선 refactor batch는 **"EditorUIMode 결합 분리 및 키보드 dismiss 복구 정책 이관"**입니다. 모델 계층(`EditorUIMode`)에 누출되어 있는 복잡한 키보드 제어 및 dismiss 복구 정책(`shouldUseLandscapeNormalAfterKeyboardDismissal`)을 걷어내어 순수한 presentation enum으로 정제하고, 해당 정책을 `EditorCanvasView+Mode`와 `KeyboardNavigationOverlayPolicy`로 정위치 시켜 키보드 소멸 시점의 오동작 레이스 컨디션을 방지하는 것이 최우선 과제입니다.

findings:
### 1) Batch 목표
- `EditorUIMode`를 복잡한 컨트롤러 레벨 결합이 배제된 순수한 Presentation/UI Layout enum으로 경량화
- `EditorUIMode.swift` 내의 복잡한 키보드 소멸(dismiss) 복구 로직(`shouldUseLandscapeNormalAfterKeyboardDismissal`)을 `EditorCanvasView+Mode.swift` 또는 `KeyboardNavigationOverlayPolicy`로 안전하게 환원 및 이관
- UIKit의 asynchronous lifecycle(keyboard show/hide, responder transitions) 간 타이밍 이슈로 인해 키보드가 사라졌으나 편집 화면에 갇히는 stuck/freeze 리스크 방지

### 2) 수정 대상 파일 (최대 5개)
1. `ios/Taption/UX/Common/EditorUIMode.swift` (Heuristic 메서드 및 파라미터 결합 제거, enum 정의만 유지)
2. `ios/Taption/UI/Release/EditorCanvasView+Mode.swift` (이관된 키보드 복구 Heuristic 로직 통합 및 derived 모드 분류 정밀화)
3. `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift` (키보드 유지/해제 정책의 동기화)
4. `ios/TaptionTests/UX/EditorUIModeTests.swift` (분리된 결합에 맞게 격리 테스트 케이스 갱신 및 검증 추가)

### 3) 절대 같이 건드리면 안 되는 파일/분기
- 물리 프레임 계산 및 좌표 공간 어댑터: `EditorFrameLayout.swift`, `EditorFrameLayout+LandscapeEditing.swift`, `EditorFrameHostView.swift`
- 레이아웃 기본 규격 명세: `EditorWidgetLayoutBuilder.specs()`에 대한 전역 수정 (타 기기/iPhone 통합 또는 확장 포함)
- 타임라인 제스처 및 터치 영역: `TimelineTrackpadView.swift`, `TimelineViewportCanvas.swift`, `SubtitleBoundaryDragging.swift` (터치 가로채기 위협 차단)
- 키보드 유지용 커스텀 Drag 제스처 우회 코드: `TrackpadSpecialTouchAreaView.swift` 내의 `DragGesture(minimumDistance: 0)` 기반 가로채기 로직 (보류 대상)
- 비디오 플레이어 리사이즈 핸들 충돌 정리와 관련된 `VideoPlayerPanelView.swift` 등의 레이아웃 변경 (다음 batch의 대상이므로 보호)

### 4) Batch 완료 최소 proof
- **유닛 테스트**: `EditorUIModeTests` 통과
- **엣지 검증**: 하드웨어 키보드 연결 시(`keyboardHeight <= 80` 이하)의 fallback 모드 매핑 동작 검증 및 소프트웨어 키보드 해제(WillHide) 시점의 responder chain 레이스 방지 코드가 테스트 코드로 구현되어 패스할 것
- **정적/빌드**: `git diff --check` 무오류, `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 성공

### 5) Batch 완료 후 다음 batch로 넘어가도 되는 조건
- `EditorUIMode`가 완전한 순수 모델 enum으로 분리가 완료되어, 더 이상 키보드 focus/persistence 관련 외부 변수와 파라미터를 입력받지 않는 상태여야 함.
- 키보드 해제 시 `dismissActiveSubtitleEditor()` 호출과 포커스 resign 이벤트 간의 순서 불일치로 인한 UI stuck 위험을 회피하는 복구 정책이 `EditorCanvasView+Mode`와 `KeyboardNavigationOverlayPolicy`에서 안정적으로 통과되어야 함.
- 이 batch가 완료되면, 비디오 플레이어 리사이즈 핸들의 중복 렌더링 충돌 및 preferences 불일치 문제를 해결하는 "Group 2: Landscape Editing Frame & Handle Cleanup Batch"로 이행 가능.

defer:
- `TrackpadSpecialTouchAreaView` 내의 `DragGesture(minimumDistance: 0)` 기반 버튼 우회 제스처 리팩토링 (접근성 및 제스처 충돌 방지를 위해 후순위로 완전 이관)
- 타 기기(Phone/iPhone)용 4-mode layout specs 통합
- `ContentViewModel` 및 global transport lifecycle의 대규모 분리 작업

덱스 확인 포인트:
- `EditorUIMode`에서 키보드 해제 Heuristic 로직이 제거되었을 때, 기존의 derived mode 변환 테스트(`EditorUIModeTests`)가 깨지지 않고 새로운 이관 처리를 반영하도록 설계할 것.
- 하드웨어 키보드 연결 환경(`keyboardHeight <= 80`)에서의 layout fallback 동작이 유닛 테스트 상에서 Mocking을 통해 검증 가능한 구조로 격리되었는지 확인할 것.
