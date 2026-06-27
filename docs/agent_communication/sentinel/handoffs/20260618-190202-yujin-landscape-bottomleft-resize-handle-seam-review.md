DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: landscape 편집 모드 bottom-left ㄴ 핸들 요구사항 owner seam + 테스트 포인트

결론:
  ㄴ 핸들은 이미 완전히 구현되어 있음.
  LShapeHandle View, cornerDragGesture, clamp 모두 존재.
  요구사항 재정의 또는 추가 없음 결정이 필요한 상태.

findings:

  [구현 완료] 핸들 렌더링:
    - EditorWidgetLayoutHandleView.swift L91-112: LShapeHandle Path (세로→우로 꺾음)
    - 활성: cyan, 비활성: white(0.85), 30×30 frame, lineWidth=4

  [구현 완료] 핸들 위치 seam:
    - EditorPadLandscapeLayout.cornerHandleFrame (EditorWidgetLayout.swift L98-107)
    - x = topHorizontalInset + subtitleWidth + splitHandleReservedWidth
    - y = topHeight - 30pt (상단 패널 하단)

  [구현 완료] 핸들 노출 조건:
    - padLandscapeLayout != nil && !isEditing
    - 편집 모드에서 핸들 숨김 (isEditing=true 시 cornerHandleView 미렌더)

  [구현 완료] 드래그 제스처 경로:
    - DragGesture.onChanged → clamp → onPreferenceChanged → activeEditorLayoutPreference @State
    - translation.width → subtitleWidthFraction, translation.height → topHeightFraction 동시 반영
    - clamp: min(max(target, min), max) 양방향 완비

  [구현 완료] clamp 범위:
    - minimumVideoWidth = min(max(280, topContentWidth*0.28), ...)
    - minimumSubtitleWidth = min(max(320, topContentWidth*0.30), ...)
    - minimumTopHeight = min(max(220, size.height*0.30), maximumTopHeight)

  [기존 테스트 커버]:
    - padLandscapeLayoutExposesCornerSplitHandle (L518): 위치 검증
    - padLandscapeHorizontalDragGeneratesClampedPreferenceWithinBounds (L544)
    - padLandscapeVerticalDragGeneratesClampedPreferenceWithinBounds (L553)

  [신규 테스트 갭]:
    G1: 동시 (dx+dy) translation 시 subtitleWidthFraction AND topHeightFraction 동시 변경 검증 없음
    G2: 극단값 (dx=-10000, dy=-10000) 동시 clamp 검증 없음
    G3: SubtitleEditorPanel 내부 리사이즈 핸들과 cornerHandle 동시 드래그 충돌 여부 미확인

defer:
  G3 SubtitleEditorPanel 내부 핸들 충돌 — 별도 확인 필요
  핸들 편집 모드 숨김(G4) — UI 레벨, 단위테스트 불가, 수동 검증

덱스 확인 포인트:
  1. 요구사항이 이미 구현된 상태이므로 "추가 구현 없음" 결정 가능
  2. 요구사항이 "핸들 위치 이동(왼쪽 하단으로)" 또는 "단순 좌우 드래그만" 등 재정의된 경우 → 별도 구현 필요
  3. G1/G2 테스트 갭은 기존 horizontal/vertical 패턴 조합으로 단일 배치에 추가 가능

DEX_VERDICT: 미결 (요구사항 재확인 후 "추가 구현 없음" 또는 재정의 구현 결정)
