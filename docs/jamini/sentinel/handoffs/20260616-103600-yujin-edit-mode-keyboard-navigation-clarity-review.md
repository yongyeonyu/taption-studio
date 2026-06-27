DEX_REVIEW_READY
역할: 유진
범위: EditorMode, keyboard navigation, subtitle edit workflow (EditorCanvasView.swift, EditorCanvasView+SubtitleSegmentEditMode.swift, EditorCanvasView+SubtitleEditorEditMode.swift)
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [EditorCanvasView+SubtitleEditorEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift)

결론:
사용자가 타임라인과 텍스트 입력창 간에 겪을 수 있는 포커스 붕괴 위험(Trust Risks) 및 사용자 경험상의 혼선 상태(Confusing States)에 대한 정적 분석을 진행하고 대안을 제안했습니다.

findings:

### 1. Touch / Keyboard Trust Risks (포커스 신뢰도 하락 위험)
- **하드웨어 키보드 연결 시 피드백 부재**:
  - `activeKeyboardNavigationMode` (201~214줄)는 소프트웨어 키보드가 숨겨진 상황(`keyboardHeight <= 80`)이라도 포커스 컨텍스트가 존재하면 활성 상태를 유지합니다.
  - 사용자는 화면 상에 조작 버튼이 전혀 보이지 않는 상태에서 물리 방향키 입력으로 인해 플레이헤드가 널뛰는 비직관적인 동작을 겪게 되며, 이는 전체 제스처/입력 체계에 대한 불신으로 이어집니다.
- **우발적 터치에 의한 편집 세션 강제 종료**:
  - `dismissActiveSubtitleEditor()` (52줄)는 캔버스 영역 바깥 터치 시 즉시 `resignFirstResponder`를 보내 편집 세션을 폭파합니다.
  - 타임라인 미세 스크러빙 동작 중에 터치 경계선 침범으로 인해 세션이 강제 resign되어, 입력 중이던 자막 정보가 autosave 디바운스에 도달하기 전 유실될 수 있는 중대한 risk가 있습니다.

### 2. Confusing States (모드 인지 불일치)
- **이중 편집 모드의 모호한 visual boundary**:
  - 시스템은 `.editingTimeline(segmentID:)`와 `.editingSubtitle(segmentID:)`를 내부적으로 철저히 구분하여 text focus target 및 navigation controller를 관리합니다.
  - 그러나 유저의 시점에서는 두 상태 모두 동일하게 키보드가 올라온 상태로 보이며, 어느 영역을 조작해야 포커스가 전환되는지 명확한 가이드가 결여되어 있습니다.

---

safe-now vs defer:
- **Safe-now (즉시 반영)**:
  - 타임라인 드래그/스크럽 제스처 시작(`onUserNavigationStarted`) 시, 단순한 resign 대신 현재 포커스를 잠시 홀딩하고 제스처가 완전히 완료된 후에 커밋을 결정하는 interaction guard 보강.
- **Defer (유보)**:
  - 두 편집 모드 간의 테두리 컬러 피드백 및 UI 가이드 시각화 변경은 1.0 출시 스코프 밖으로 유보(Defer).

덱스 확인 포인트:
1. `dismissActiveSubtitleEditor()` 호출 시 입력 필드 내 임시 텍스트가 유실되지 않도록 `commit`을 동기적으로 강제 수행한 뒤 resign을 진행하는 체인이 안전한지 검토 필요.
2. 하드웨어 키보드가 커넥트된 상태에서 방향키 네비게이션이 활성화되었을 때, 화면 상단 또는 하단에 미니멀한 단축키/네비게이션 인디케이터 바(Indicator bar)를 노출하는 정책의 타당성 점검.
