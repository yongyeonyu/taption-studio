DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: landscape edit video rail control 4가지 요구사항 owner seam + 회귀 위험
읽은 파일: EditorWidgetLayout.swift, EditorWidgetHostView.swift, EditorCanvasView+Widgets.swift, PadBottomMenuBarView.swift, VideoTimelinePanels.swift

결론:
  ① transport 키보드 엣지 고정: 이미 완전 구현됨 (locksPlaybackTransportToKeyboardEdge)
  ② zoom top-line 정렬: seam 없음, overlay 또는 새 EditorWidgetKind 필요
  ③ special 4 buttons 항상 표시: 조건부 (trackpadHeight>0, !usesFloatingTextNavigationWidget)
  ④ 별도 프레임: 현재 subtitleSegments 내부, 신규 kind 또는 overlay 필요

findings:

  [①] locksPlaybackTransportToKeyboardEdge seam (완전 구현):
    - EditorCanvasView+Widgets.swift L661: keyboardHeight > 80 && editingTimelineSubtitleID != nil
    - PadBottomMenuBarView.swift L60-74: transportLift, transportScale, isAtTop 분기
    - lock 시 leftMenuGroup/rightMenuGroup 완전 숨음 (L85)
    - 비편집 모드에서도 고정 원하면 조건 확장 필요 (transportLift 두 경로 영향)

  [②] zoom top-line 정렬 seam 부재:
    - zoom toolbar는 SubtitleSegmentsPanelView 내부 trackpadControlColumn 최상단
    - 실제 minY = subtitleSegments.frame.minY + trackHeight + globalCanvasHeight + 5pt inset
    - 정렬 달성 옵션:
      A. editorWidgetOverlay()에 절대좌표 overlay 추가 (권장: 좌표 파라미터 이미 존재)
      B. 새 EditorWidgetKind.zoomControls 추가 (넓은 변경)
      C. SubtitleSegmentsPanelView 내 layout 재배치 (좁은 변경, 제약 있음)
    - 위험: zoom toolbar를 외부로 꺼내면 portrait/landscape 두 경로 동기화 필수

  [③] special 4 buttons 표시 조건:
    - showsTouchWidgetArea = metrics.trackpadHeight > 0
    - usesFloatingTextNavigationWidget = true 이면 special area 숨고 floating widget 표시
    - "항상 표시" 요구가 floating widget 케이스를 포함하면 floating widget 전략 전체 재검토 필요
    - 강제 표시 시 trackpadHeight=0 극소 상황에서 UI 겹침 위험

  [④] 별도 프레임 배치 옵션:
    - 현재 subtitleSegments(zIndex=10) 내부 local zIndex 80 적용 중
    - 신규 kind 추가 시 zIndex 권장: 21-29 (waveform=20보다 높고 subtitleEditor=30보다 낮게)
    - Option A (새 kind): EditorWidgetLayout+EditorWidgetHostView+EditorCanvasView+Widgets 3파일 수정
    - Option B (overlay): editorWidgetOverlay() 확장, VideoTimelinePanels에서 control column 제거
    - 새 kind 추가 시 exhaustive switch 및 landscape/portrait/keyboard/phone 모든 spec 처리 필요

회귀 위험:
  HIGH: zoom/special을 SubtitleSegmentsPanelView 밖으로 꺼낼 경우 portrait/landscape/keyboard 3경로 검증
  MEDIUM: usesFloatingTextNavigationWidget 정책 충돌
  LOW: locksPlaybackTransportToKeyboardEdge 조건 변경 시 PhoneBottomMenuBarView 동기화

defer: 구현 전략 결정은 덱스 직접 판단

덱스 확인 포인트:
  1. ①은 이미 완료 — 추가 작업 없음
  2. ②③④ 구현 전략 (overlay vs 새 kind) 결정 후 재위임 또는 덱스 직접 구현
  3. ③ floating widget 표시 정책 유지 여부 명확화 필요

DEX_VERDICT: 미결 (전략 결정 대기)
