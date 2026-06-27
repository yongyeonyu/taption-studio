# DEX_REVIEW_READY

## 역할
한결 (Architecture / Rollback / State ownership)

## 범위
quality audit / long-file refactor candidates

## 읽은 파일
- [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)
- [docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

## 결론
현재 dirty worktree(M `handoff.md`) 및 마이그레이션이 집중된 owner 파일들을 진단하여, 리스크가 높은 긴 파일들의 모듈화 분리 후보를 추출하고 State Ownership 및 Rollback 관점의 구조적 위험을 분석했습니다. 이를 예방하기 위한 draft 수준의 아키텍처 제안을 구성했습니다.

---

## findings

### 1. 긴 파일 분리 후보 (Refactor Candidates)
* **`ContentViewModel.swift` (1,091줄 Facade 본체 및 연관 확장 파일들)**
  * **진단**: 자막 로직, 재생 메커니즘, 디바이스 기능 제어 상태가 단일 클래스의 `@Published` 속성들로 분산되어 있어, 상태 Churn(무효화 진동) 범위가 넓고 컴파일 타임 및 런타임 추적 비용이 큽니다.
  * **분리 후보**: 에디터 내 편집 세션 상태를 전담 소유할 lightweight struct/class 격리.
* **`SubtitleFrameTrackGestureManager+Drag.swift` (902줄)**
  * **진단**: 드래그 피드백 스냅 계산(`SubtitleBoundarySnapFeedback`), 자막 리사이즈 경계 갱신, 세그먼트 전체 이동 및 Reorder 덮어쓰기 팝업 트리거 제안(`SubtitleSegmentMergeProposal`) 등의 상태 변경 코드가 하나의 파일에 과하게 결집되어 있습니다.
  * **분리 후보**: Boundary 조정과 Reorder 이동 로직을 각각 `SubtitleBoundaryResizeInteraction` 및 `SubtitleSegmentMoveInteraction`으로 책임 분할.
* **`VideoTimelinePanels.swift` (935줄)**
  * **진단**: Timeline viewport canvas, Waveform panel, Segment blocks 등의 SwiftUI 뷰 계층이 얽혀 있어, 컴파일러의 타입 추론 오버헤드와 120Hz ProMotion 렌더 틱 상의 뷰 invalidation 병목을 발생시키기 쉽습니다.
  * **분리 후보**: `TimelinePlayheadView` 및 `DetailedWaveformView`를 완전 격리된 단독 SwiftUI 뷰 파일로 추출.

### 2. State Ownership Risk (상태 소유권 리스크)
* **상태 전파 범위 초과**:
  * 드래그 중인 임시 preview ranges(`boundaryDragPreviewFrameRanges`)를 관리하는 상태의 변경 흐름이 뷰모델 전역에 직접 바인딩되지 못하고 제스처 매니저 내부에 보관되어 있으나, 리사이즈 드래그 진행 중 `ContentViewModel`이 UI 갱신을 인지하기 위해 수동으로 `dragPreviewClock`을 건드리는 불안정한 state-bridging 구조를 유지하고 있습니다.
* **Undo stack 등록 타이밍 불안정**:
  * `updateBoundaryDrag` 패스에서 임시 Preview 프레임 범위가 계산될 때, 비정상적인 document mutation에 의한 Autosave(또는 Undo 등록) 방지 수단이 제스처 릴리즈(`finishBoundaryDrag` / `cancelBoundaryDrag`) 상태 플래그에 의존하고 있어, 제스처가 끊길 때의 상태 정합성 위반 위험이 있습니다.

### 3. Rollback Risk (롤백 리스크)
* **SwiftUI 타입 추론 복잡도 재발**:
  * 컴파일 문제를 해결하기 위해 switch case 분기에 직접 environment 설정을 주입했으나, 뷰 컴포넌트의 단순 수정만으로 컴파일러가 타입 체크 시간 한계 오류를 다시 일으켜 빌드 자체가 중단되는 롤백 리스크가 상존합니다.
* **제스처 취소 시 포커스 복원 실패**:
  * 드래그 도중 `cancelBoundaryDrag`가 발동되면, 01.00.15 스펙상 기존 텍스트 입력창 포커스가 복원되어 키보드가 닫히지 않고 편집 상태가 유지되어야 합니다. 그러나 상태 복원 체인(`SubtitleEditHistoryFocusResolver`)이 제스처 취소 플로우와 밀접하게 동기화되어 있지 않아 롤백 시 포커스가 유실될 수 있습니다.

---

## 코드 수정안 (Draft)

### 제안 A: `ContentViewModel` 내의 Editor Session 상태 격리 DTO
```swift
// Draft Only - Do not implement
struct SubtitleEditorSessionState: Equatable {
    var selectedSubtitleID: UUID?
    var selectedSubtitleLoopSegmentID: UUID?
    var isSelectedSubtitleLoopPlaybackActive: Bool = false
    var textInputFocusedSegmentID: UUID?

    // 개별 값 변경 시의 SwiftUI 무효화 범위를 Editor Canvas 뷰 계층으로 좁히는 효과 제공
}

// ContentViewModel.swift 본체 내 적용 예시
// @Published var editorSession = SubtitleEditorSessionState()
```

### 제안 B: `SubtitleFrameTrackGestureManager` 내의 Drag Session DTO 캡슐화
```swift
// Draft Only - Do not implement
struct SubtitleBoundaryDragSession {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    var anchorFrame: Int
    var originalSubtitles: [SubtitleSegment]
    var previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    var activeDragFrame: Int?
}

// SubtitleFrameTrackGestureManager 내부에 파편화된 다수의 @State/@Published 변수들을
// var currentDragSession: SubtitleBoundaryDragSession? 로 통합하여 취소/종료 시 일괄 메모리 해제 보장
```

---

## Defer & 덱스 확인 포인트
* **Refactor 보류 시점**:
  * 현재 NLE 마이그레이션 및 재생 중 CPU 점유율 최적화가 완결되지 않은 시점에서의 broad refactoring(ViewModel 쪼개기)은 side-effect를 낳고 rollback risk를 크게 증가시킵니다.
  * 따라서, 최신 릴리즈 증거(`real-device runtime hot path` p95 CPU <= 65, cache rebuilds = 0)가 확보된 이후 단계로 리팩토링 진행을 Defer하는 것을 추천합니다.
