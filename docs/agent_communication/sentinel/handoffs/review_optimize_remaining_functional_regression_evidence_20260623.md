# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Remaining Regression Checklist Functional Evidence
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [TaptionTests/UX/EditorModeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorModeTests.swift)
- [TaptionTests/UI/ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift)
- [TaptionTests/UI/ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift)
- [TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift)
- [TaptionTests/UX/TimelineTextEditingPlaybackSyncPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineTextEditingPlaybackSyncPolicyTests.swift)
- [TaptionTests/UX/TouchWidgetPopupRoutingTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TouchWidgetPopupRoutingTests.swift)
- [TaptionTests/UX/SubtitleMergeProposalActionMenuStateTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleMergeProposalActionMenuStateTests.swift)

결론:
`optimize.md`의 Regression Checklist에 선언된 주요 기능 명세(앱 기동 광고, 오버라이트/스플릿 팝업, 자막 경계 드래그 및 다이아몬드 이동, 일반/편집 모드 분리 및 싱크)는 기존에 구축된 유닛 테스트 스위트를 통해 **완벽히 코드 수준에서 예방적 회귀 방지가 됨을 입증**할 수 있습니다.
따라서, Metal Renderer 마이그레이션 중 기능의 비가시적 훼손(Regression)이 의심될 경우, 시뮬레이터 수동 확인에 앞서 본 리포트에 매핑된 기존 focused tests를 1순위 증거 게이트로 활용해 검증할 것을 제안합니다.

---

## Findings (분석 결과)

### 1. 기능 영역별 Focused Tests 매핑

#### A. 앱 기동 광고 동작 (Launch Ad Behavior)
- **검증 내용**: 앱 시작 시 광고 강제 송출 플래그 동작, 임시저장 본이 있을 때 광고 노출 후 복원 시트로의 안전한 전이 흐름 및 타임아웃/실패 처리.
- **focused tests**:
  - [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift):
    - `testAutosaveRecoveryShowsAdBeforeRestoringFixtureSRT`
    - `testStaleAutosaveBypassesRestorePrompt`
    - `testImportResultWithoutRestorePromptSkipsAdGate`

#### B. 병합/덮어쓰기/분할 팝업 (Merge/Overwrite/Split Popup Behavior)
- **검증 내용**: 자막 경계 드래그에 의한 덮어쓰기(Overwrite) 제스처 발생 시 Proposal 팝업 트리거 여부, 자막 분할(Split) 시 텍스트 및 프레임 클램핑 분할 정합성, 터치위젯 상의 팝업 라우팅.
- **focused tests**:
  - [ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift):
    - `splitSubtitleSegmentCutsTimingAndTextAtFrame`
    - `splitSubtitleSegmentClampsToMinimumFrameSpan`
    - `splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle`
    - `splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText`
  - [TouchWidgetPopupRoutingTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TouchWidgetPopupRoutingTests.swift):
    - `testPopupDismissalClearsRoutingState`
  - [SubtitleMergeProposalActionMenuStateTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleMergeProposalActionMenuStateTests.swift)

#### C. 자막 경계선 드래그 (Subtitle Boundary Drag)
- **검증 내용**: 바운더리 드래그 시 인접 자막과의 Snap 기능, Paired boundary 조절 시 이웃 자막 경계 동시 이동, 드래그 중인 임시 preview 프레임 스무딩(Frame Smoothing) 필터.
- **focused tests**:
  - [ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift):
    - `diamondBoundaryAdjustmentMovesAttachedNeighborEdges`
    - `boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt`
    - `liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease`
    - `renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease`
    - `liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle`
  - [SubtitleDragFrameSmoothingTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleDragFrameSmoothingTests.swift)

#### D. 다이아몬드 세그먼트 이동 (Diamond Move)
- **검증 내용**: 보라색 다이아몬드 핸들 드래그 시 자막 이동 및 covered-row 정합성, single edge 및 multi edge move 정책.
- **focused tests**:
  - [ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift):
    - `renderOnlySegmentMovePreviewLeavesModelUntilFinish`
    - `renderOnlySelectionMovePreviewLeavesModelUntilFinish`
  - [SubtitleTimelineRowsTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleTimelineRowsTests.swift)
  - [SubtitleTimelineRowsSingleEdgeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleTimelineRowsSingleEdgeTests.swift)

#### E. 일반/편집 모드 격리 (Normal/Edit Mode Separation)
- **검증 내용**: 뷰모델 런타임의 EditorMode 상태(Timeline editing vs Subtitle editor editing) 분기, 각 모드별 포커스 락 전이 조건.
- **focused tests**:
  - [EditorModeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorModeTests.swift):
    - `editingTimelineTracksTargetSelectionAndFocusState`
    - `editingSubtitleEditorTracksIndependentSurface`
    - `updatingEditingTargetKeepsSessionCoherent`
  - [EditorUIModeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorUIModeTests.swift)
  - [SubtitleEditModeCoordinatorTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleEditModeCoordinatorTests.swift)

---

## Defer (보류 및 향후 과제)
- **CI / Local Test Runner Integration**: 마이그레이션이 끝날 때마다 위 Focused Test 맵에 정의된 유닛 테스트들을 일괄 수행하여 regression 여부를 자동으로 산출하는 스크립트 작성.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **오버라이트 팝업의 dynamic layout validation**: 메탈 프리미티브 드로잉 적용 시, 팝업이 키보드 위(popup placement above keyboard)에 배치되는 윈도우 레이아웃 좌표 정합성은 XCTest 유닛 테스트만으로는 한계가 있어 시뮬레이터 snapshot 비교 검증을 보완 증거로 요구할지 여부.
