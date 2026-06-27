# DEX_REVIEW_READY
역할: 유진
범위: VideoPlayerPanelView.swift, EditorCanvasView+Widgets.swift, TaptionUITests.swift
읽은 파일:
  - ios/Taption/UI/Release/VideoPlayerPanelView.swift
  - ios/Taption/UI/Release/EditorCanvasView+Widgets.swift
  - ios/TaptionUITests/TaptionUITests.swift

결론:
  편집 모드에서 비디오 패널 탭은 현재 재생/정지 toggle이 동작한다.
  차단되는 유일한 실질적 조건은 isPendingSliceDraftInteractionPresented == true 뿐.
  단, 경로 A(SwiftUI Button)와 경로 B(UIKit TouchView)가 동시 활성화되어
  단일 탭이 handleCenterPlaybackToggle을 두 번 호출할 수 있는 위험이 있다.

findings:
  - 경로 A: SwiftUI Button (isVideoLoaded가 true일 때만 활성, 편집 모드 조건 없음)
  - 경로 B: VideoWidgetKeyboardPreservingTouchOverlay (editorMode.isEditing == true시 활성)
  - VideoWidgetEditingDismissOverlay: shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss()가
    항상 false 반환 → 실질적 차단 없음 (의도적 설계 확인)
  - isPendingSliceDraftInteractionPresented == true → EditorTapDismissOverlay가 탭 소비 → toggle 미전달
  - 편집 모드에서 경로 A + 경로 B 동시 활성 → 중복 호출 위험

테스트 gap:
  - Gap 1 (❌): 편집 모드 → 비디오 탭 → isPlaying 상태 변화 미검증
    (testVideoWidgetTapKeepsSubtitleEditorKeyboardVisible은 keyboard 유지만 확인)
  - Gap 2 (❌): slice 팝업 중 탭 차단(toggle 미전달) 미검증
  - Gap 3 (❌): 경로 A/B 중복 호출 방지 미검증
  - Gap 4 (△): center_toggle accessibilityIdentifier 직접 탭 검증 없음
    (footer button 경유 간접 검증만 존재)

defer:
  - Gap 2, Gap 4는 환경변수 조합이 필요해 별도 배치에서 처리
  - Gap 3 수정(경로 A 비활성화 분기)은 덱스 판단 필요

덱스 확인 포인트:
  1. 경로 A/B 중복 호출 위험 — preservesKeyboardOnTouch == true일 때
     경로 A를 .disabled(true)로 비활성화하는 것이 권장 seam
  2. Gap 1 테스트 추가는 TaptionUITests.swift + AISS_DISABLE_PLAYER_FOR_UI_TESTS:"0" 조합
  3. Gap 3 수정과 Gap 1 테스트를 한 배치로 묶을 수 있음

DEX_VERDICT: 수정채택
  - 경로 A/B 중복 호출 방지(Gap 3): 적용 — preservesKeyboardOnTouch == true시 경로 A 비활성화
  - Gap 1 테스트: post-current-batch로 추적 (ACTION_ITEMS P1 추가)
  - Gap 2, Gap 4: 보류 (환경변수 조합 필요, 별도 배치)
