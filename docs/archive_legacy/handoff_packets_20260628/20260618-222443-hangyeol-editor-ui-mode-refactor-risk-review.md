DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: EditorUIMode 도입 + EditorWidgetLayout/VideoTimelinePanels/EditorCanvasView 분리 리팩터 위험
커밋 참조: 30aaf426, 982f2a1f, cf87b189

결론:
  EditorUIMode를 새 stored state로 두면 EditorMode + EditorWidgetLayoutMode와 이중 소유권이 생긴다.
  derived property(computed)로만 정의하는 것이 안전하다.
  keyboardEditingFrames() 시그니처 보존이 기존 테스트 break를 막는 핵심이다.

findings:

  [F1] 상태 소유권 위험 (HIGH):
    - EditorMode는 EditorCanvasView @State 단일 소유 (ContentViewModel 비소유)
    - EditorWidgetLayoutMode는 stateless 순수 계산 (size + keyboardFocus 입력만)
    - EditorUIMode를 stored state로 추가하면 즉시 이중 소유권 → 드리프트 위험
    - 권고: EditorUIMode = EditorMode.isEditing + EditorWidgetLayoutMode 조합 computed property

  [F2] rollback 위험 — 가로 편집 dirty 변경 보존 포인트 (HIGH):
    - usesLandscapeKeyboardEditingDensity() (EditorCanvasView+Widgets L119-126)
    - waveformVerticalScale() (L128-139) — 두 소비자가 반드시 동일 함수 호출
    - keyboardEditingFrames() landscape density 분기 (EditorWidgetLayout L645-680)
      8개 변수: landscapeControlColumnWidth, landscapeTimelineEndpointX, landscapeVideoMinX,
      landscapeSurfaceEndpointX, waveformWidth, subtitleSegmentsWidth, videoHeight, videoWidth
    - 파일 분리 시 partial copy 누락 위험 — 이 블록은 원자적 단위로 이전해야 함

  [F3] EditorWidgetKind exhaustive switch (MEDIUM):
    - widgetView(for:) switch (EditorCanvasView+Widgets.swift L316-803): 새 케이스 추가 시 컴파일 오류로 안전 검출
    - EditorWidgetLayoutTests: specs.map(\.kind) == [...] 순서 assertion 7개 동시 break
    - 새 kind 추가 순서: widgetView switch 추가 → build → 테스트 assertion 갱신

  [F4] 기존 테스트 break 위험 (MEDIUM):
    - keyboardEditingFrames() 시그니처의 usesLandscapeEditingDensity: Bool을 EditorUIMode로 교체하면
      landscapeKeyboardEditingFrames* 테스트 5개 시그니처 break
    - 권고: EditorUIMode → Bool 변환 레이어를 얇게 추가하고 파라미터 유지

  [F5] VideoTimelinePanels 분리 위험 (MEDIUM):
    - shouldRouteSpecialPreviousNextToTextEditing: SubtitleSegmentsPanelView private member
      분리 시 중복 구현하면 조건 불일치 드리프트 위험
    - SubtitleSegmentsPanelLayoutMetrics: VideoTimelinePanels.swift L1047-1095 정의
      별도 파일 분리 시 import 관계 재정의 필요
    - trackpadLayoutMode 분기 string: 분리 시 로그 일관성 보존 필요

안전 분리 순서:
  1. EditorUIMode = computed property만 (새 stored state 금지)
  2. keyboardEditingFrames() usesLandscapeEditingDensity: Bool 파라미터 보존
  3. landscape 블록(L645-713) 원자적 단위로 이전
  4. SubtitleSegmentsPanelLayoutMetrics 별도 파일 추출, shouldRouteSpecial은 member 유지
  5. EditorWidgetKind 새 케이스 → widgetView switch 추가 → build 통과 확인

금지 패턴:
  - EditorUIMode stored state를 ContentViewModel에 두고 EditorCanvasView.editorMode와 동기화
  - landscape/portrait 분리 struct에서 shouldRouteSpecialPreviousNextToTextEditing 중복 구현
  - keyboardEditingFrames() landscape 분기 블록 partial copy

defer: 실제 분리 구현, 실기기 검증, ContentViewModel 변경

덱스 확인 포인트:
  1. EditorUIMode 설계 결정: computed vs stored — 반드시 computed 권고
  2. keyboardEditingFrames() 시그니처: usesLandscapeEditingDensity 파라미터 보존 결정
  3. 파일 분리 전 EditorWidgetLayoutTests 33개 전통과 확인 (현재 33/33)
  4. landscape 블록 L645-713 이전 시 cherry-pick diff 방식 권고

DEX_VERDICT: 미결 — 리팩터 전략 결정 후 실행, 기존 가로 편집 변경 보존 필수
