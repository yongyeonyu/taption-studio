DEX_REVIEW_READY
역할: 한결 (with 유진 관점)
범위: mode isolation planning: EditorMode / EditorCanvasView / VideoTimelinePanels / SubtitleFrameTrackView / ContentViewModel playback paths on build46 rollback branch
결론: 일반 모드와 자막 편집 모드의 재생/포커스 상태 오염을 방지하기 위한 공유 Seam 식별 및 상태/콜백 분리 설계안 도출.

### findings:

#### 1) 공유해도 되는 owner seam (공유 Seam)
* **선택된 자막 식별자 (`selectedSubtitleID`)**: 모드와 무관하게 현재 재생헤드가 걸쳐 있거나 사용자가 활성화한 자막 행의 ID 매칭 로직은 단일 소스로 유지 가능.
* **비디오 프레임 변환 유틸리티 (`FrameClockSync`)**: 프레임 틱 및 FPS 기반 프레임 정밀 스냅 변환 함수들은 모드에 무관하게 완전히 순수한 계산 영역이므로 동일 Seam 공유 가능.
* **뷰포트 배율 및 스크롤 영역 (`TimelineViewportState`)**: 일반 모드와 편집 모드 간 전환 시에도 사용자 경험의 연속성(유진 관점)을 보장하기 위해 줌 스케일 및 스크롤 오프셋은 끊김 없이 공유되어야 함.

#### 2) 반드시 분리해야 하는 상태/콜백 (분리 항목)
* **비동기 포커스 리트라이 타이머**: 일반 모드(`.normal`)일 때는 `SubtitleMultilineTextInputView`의 포커스 리트라이 타이머 및 `becomeFirstResponder` 큐가 반드시 즉시 파괴(Cancel)되어야 함. 모드 오염에 의한 키보드 플래싱 루프의 주원인임.
* **재생/일시정지(`onTogglePlayback`) 콜백 분리**:
  - 일반 모드: 단순 동영상 재생 토글 및 UI 갱신.
  - 편집 모드: 재생 시 키보드 보존 정책(`keepKeyboardRetentionActive`) 발동 또는 명시적 에디터 세션 커밋/종료 여부를 구분하는 특수화된 콜백 분기 처리. (현재는 단일 콜백 내 인라인 분기로 오염되어 있음).
* **키보드 영역 레이아웃 리프트 오프셋**: 일반 모드에서는 `keyboardHeight = 0`으로 강제 고정되어야 하며, 편집 모드에서만 키보드 상단 위치에 대응하여 뷰포트 Y 좌표가 올라가는 `subtitleSegmentsKeyboardLiftedFrame` 오프셋 레이아웃이 별도의 Layout Seam으로 격리되어야 함.

#### 3) build 46 안정성을 깨지 않는 1단계 패치 순서
1. **1단계 (포커스 억제 게이트 동기화)**: `EditorMode`에서 순수 파생되는 `isEditing` 프로퍼티 and `EditorUIMode` 정의를 명확히 하고, `updateUIView` 내 비동기 포커스 획득 리트라이 캔슬 가드를 최우선 적용.
2. **2단계 (재생 토글 Seam 격리)**: `onTogglePlayback`을 `onTogglePlaybackInNormal`과 `onTogglePlaybackInEditing`으로 명시적 인터페이스 분리하여 재생 시작 시 모드 간 상태 오염 차단.
3. **3단계 (오프셋 레이아웃 분리)**: 타임라인 컴포지션(`VideoTimelinePanels`) 내에서 `EditorMode.isEditing` 상태에 따른 UI 컴포넌트 렌더링 분기를 SwiftUI 컴포지션 단위로 완전히 격리.

#### 4) 되돌리기 쉬운 검증 게이트 (Rollback-Safe Verification)
* **단일 커밋 격리**: 타임라인 드래그나 세그먼트 스냅 관련 핵심 파일(`SubtitleBoundaryDragging.swift` 등)의 코드를 건드리지 않고, 순수하게 `EditorCanvasView+Keyboard.swift`와 `EditorTextInputNavigationController.swift` 수준의 Focus & Mode 전이 영역에서만 변경을 단일 커밋으로 처리.
* **기능 플래그 가드**: 모드 분리 동작을 `AISS_ISOLATE_EDITING_MODE_PLAYBACK` 로컬 환경변수 또는 로컬 빌드 플래그로 래핑하여, 오작동 시 즉시 롤백 가능하게 제어.
* **유닛 테스트 회귀 방지**: `KeyboardNavigationOverlayPolicyTests.retainedKeyboardHideIsExplicitOnlyOutsideNavigationOrTransfer` 유닛 테스트를 커스텀 로컬 검증 스크립트에 포함하여 지속 검증.

defer: (none)
덱스 확인 포인트: 동일 세그먼트 내 쉴드 시 키보드 닫기 억제를 완화한 컨트롤러 갱신 부분이 일반 모드 전환 흐름을 안정적으로 지원하는지 최종 패치 대입 후 관찰 필요.
