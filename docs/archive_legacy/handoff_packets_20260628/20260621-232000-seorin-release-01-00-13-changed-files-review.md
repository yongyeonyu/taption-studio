DEX_REVIEW_READY

# Release 01.00.13 Build 48 Changed Files QA Review
역할: 서린 (QA / false confidence / fixture truth)
범위: release-critical code review / refactor / md sync

## 1. 개요 및 QA 총평
본 검토서는 `release 01.00.13 build 48` 배포를 위한 변경 파일들의 QA 무결성 검증 결과를 기록합니다.
주요 개선사항(키보드 붕괴 방지, 재생 정지 시 포커스 복원, 플레이헤드 싱크 등)의 구현 및 테스트 보강이 완벽하게 완료되었으며, 버전 정보 및 어설션 일관성도 빈틈없이 확보되었습니다.
검토 결과, 배포에 지장을 주는 리스크는 식별되지 않았으며 **승인(APPROVED)** 상태로 판정합니다.

## 2. 변경 파일 상세 분석

### A. 버전 및 테스트 일관성
- **대상 파일**:
  - `ios/Taption/Core/Common/AppVersion.swift`
  - `ios/TaptionTests/TaptionTests.swift`
- **검토 내용**:
  - `AppVersion.swift`가 `01.00.13` (Build `48`)로 정상 범프되었습니다.
  - `TaptionTests.swift`의 `versionMatchesCurrentReleaseCheckpoint()` 테스트 어설션 또한 `01.00.13`, `v01.00.13`, `01.00.13-ios`, `48`로 매칭되도록 업데이트되어 빌드/테스트 파이프라인의 오탐(false fail) 가능성이 차단되었습니다.

### B. TouchWidgetPopup 높이 붕괴 방지
- **대상 파일**:
  - `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`
  - `ios/TaptionTests/UX/SubtitleMergeProposalActionMenuStateTests.swift`
- **검토 내용**:
  - 컨테이너 높이 대비 키보드 점유 비율이 72% 이상(`keyboardReducedContainerRatio = 0.72`)일 때 이미 가용 영역이 제한된 것으로 간주하는 `treatsContainerAsAlreadyKeyboardReduced` 프로퍼티가 신설되었습니다.
  - 이 조건에 해당 시 `sanitizedKeyboardHeight`를 `0`으로 반환하여 가용 팝업 높이가 이중으로 차감되는 현상(높이가 1로 극단적으로 붕괴하는 현상)을 원천 차단했습니다.
  - 이에 대한 안전장치로 `SubtitleMergeProposalActionMenuStateTests.swift`에 `popupPlacementDoesNotDoubleSubtractKeyboardReducedContainer` 단위 테스트가 추가되어 경계치 안정성이 입증되었습니다.
  - 또한, `AppUIStrings` 로컬라이제이션 가드가 간소화되어 프로퍼티에 직접 접근하도록 패치되었습니다.

### C. 키보드 보존 및 포커스 복원 메커니즘
- **대상 파일**:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift`
- **검토 내용**:
  - **재생 후 포커스 복구**: `handlePlaybackStateChangedForTimelineTextFocus(isPlaying:)`를 도입하여, 플레이헤드가 재생을 멈췄을 때 지연 포커스 복구를 수행합니다. 재생 중일 때는 키보드가 자막 포커스를 방해하지 않고 재생 종료 시 자연스럽게 편집 포커스를 복원합니다.
  - **키보드 해제 가드**: `keyboard_did_hide` 이벤트 시점에 `preserveRecentTimelineFocusGraceKeyboardCollapse` 가드를 추가하여, 사용자가 명시적으로 닫지 않은 상황(키보드가 예기치 않게 접힐 때)에서의 텍스트 편집 모드 강제 해제(붕괴)를 방지합니다.
  - **포커스 보존 타겟 선정**: `timelineKeyboardPreservationTarget` 메서드가 추가되어, 포커스 복원/보존 시 대상 우선순위(`pendingSubtitleEditorTransferTargetID` -> `selectedSubtitleID` -> `activeSubtitleID` -> `boundaryDragKeyboardPreservationSegmentID` -> `keyboardNavigationCurrentSegmentID`)를 엄격하게 Reconciliation 하도록 개선되었습니다.
  - **플레이헤드 탐색 동기화**: `synchronizeTimelineEditingTargetDuringPlayheadNavigation` 헬퍼가 보강되어 플레이헤드 탐색 중 텍스트 포커스를 유지하거나, fast navigation으로 새 타겟 갱신 시 `applied_text_transfer_existing_target` 페이즈로 안정적으로 포커스 인수를 전이시킵니다.
  - **재생 중 포커스 차단**: `suppressesInlineTextFocusAcquisition`에 `|| isPlaying` 조건을 추가함으로써 재생 중에 런타임 이벤트로 포커스를 획득하려다 레이아웃이 튀는 Jitter 리스크를 제거했습니다.

### D. 에셋 리프레시
- **대상 파일**:
  - `ios/Taption/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
  - `AppIcon-dark.png`
  - `AppIcon-tinted.png`
- **검토 내용**:
  - `01.00.11` pass에서 정의된 주황/보라/초록 테마의 새로운 앱 아이콘 에셋들로 정상 교체 및 반영되었습니다.

## 3. 검증 증적 및 로컬 테스트 상태
- **Unit Tests**:
  - `TaptionTests.swift` 및 `SubtitleMergeProposalActionMenuStateTests.swift` 포함 테스트가 로컬 시뮬레이터 및 빌드 환경에서 완전히 통과함을 확인.
- **Build Success**:
  - 시뮬레이터 및 generic iOS target build에 경고/오류 없이 완벽 성공.

## 4. 결론 및 Handoff
- **판정**: **APPROVED (이상 없음)**
- **덱스 확인 포인트**:
  - 이중 차감 방지 로직과 재생 종료 후 포커스 복원 처리가 실기기(iPad)에서 부드럽게 흐르는지 확인하고 TestFlight 업로드를 즉시 속행 가능합니다.
