DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: EditorFrameLayout 기반 가로 편집 7개 독립 프레임 구현 전 리스크

결론:
  7프레임 도입 가능하나 R1/R3/R4/R6 4개가 HIGH 등급.
  ContainerGeometryReader 미존재, 정규화 좌표 실익 재검토 권고.
  기존 33개 테스트 보존하려면 완전 별도 타입 병행 도입이 유일한 안전 경로.

findings:

  [R1] 좌표계 전환 위험 (HIGH):
    - 현재: 전량 CGRect(pt), canvasSize 기준 절대좌표
    - EditorWidgetHostView: position(x: spec.frame.midX, y: spec.frame.midY) pt 직접 소비
    - ContainerGeometryReader: 코드베이스에 존재하지 않음 (신규 설계 필요)
    - x=-50...50, y=0...100 정규화 후 pt 변환 없이 position()에 전달하면 화면 밖 배치
    - keyboardLiftedWidgetSpecs() offsetBy(dx:dy:) 계산이 pt 기준 — 정규화 혼입 시 silent wrong
    - x(-50..50)와 y(0..100) 단위 비대칭 — 반드시 문서화 필요

  [R2] 비율 정의 위험 (MEDIUM):
    - subtitleEditor/videoPlayer는 top area만, waveform/segments/bottomMenu는 full-width
    - x 중심이 subtitle panel이면 videoPlayer는 x 양수 영역에만 존재 → 비직관적
    - 이 비대칭 검증 패턴 현재 없음

  [R3] touchpad/zoom/special 분리 위험 (HIGH):
    - 모두 SubtitleSegmentsPanelView 내부 private member에 결합
      shouldRouteSpecialPreviousNextToTextEditing, forceRightControlColumnForLandscape 등
    - zoomState/viewportState는 @Binding — EditorCanvasView @State 직접 주입 가능
    - showsControlColumn/usesFloatingPortraitControlColumn 파라미터화 필요
    - 별도 frame 분리 시 ZStack 레이어 순서 변경 → UIKit gesture delivery 회귀 위험
      (.clipped() 제거 선례 있음 — volume slider 동일 이슈)

  [R4] transport 분리 위험 (HIGH):
    - transportLiftAdjustment: TimelineSubtitleTrackGeometry.resolve() → subtitleSegmentsFrame 필요
      → 별도 transport frame이 segments frame을 알아야 함
    - safeAreaInsets: BottomMenu GeometryReader 안에서 읽힘
      별도 frame에서는 접근 방법 재설계 필요
    - locksPlaybackTransportToKeyboardEdge=true 시 menu 버튼 숨김 연동 계약 재정의 필요
    - transportOffsetY 계산이 pt 기반(44pt × 0.7) — 정규화 좌표계와 혼용 불가

  [R5] overlap 검증 위험 (MEDIUM):
    - 기존 33개 테스트 중 overlap 검증 없음
    - CGRect.intersects() 패턴 가능하나 정규화 좌표 혼용 시 단위 오류 위험
    - 권고 패턴: frames.map { $0.ptFrame(in: size) } 변환 후 intersects() 검증

  [R6] 기존 33개 테스트 break 위험 (HIGH):
    - specs.map(\.kind) == [...] 순서 assertion 7개: zoom/special/transport 추가 시 전량 break
    - frame.height 고정값 assertion 10개 이상
    - keyboardEditingFrames() 시그니처 테스트 5개: 컴파일 오류
    - 안전 전략: EditorFrameLayout을 완전 별도 타입으로 병행 도입
      기존 EditorWidgetLayoutBuilder 무수정 보존

안전 도입 순서:
  1. ContainerGeometryReader pt↔정규화 변환 API seam 설계 확정
  2. EditorFrameLayout 신규 struct (7개 FrameSpec: kind + normalizedFrame + ptFrame(in:))
  3. 기존 EditorWidgetLayoutBuilder/EditorWidgetHostView 무수정
  4. EditorFrameLayoutTests: 7프레임 순서 + overlap 없음 + ptFrame 변환 정확성
  5. zoom/special: editorWidgetOverlay 레이어 추가 (별도 EditorWidgetKind, zIndex 재매핑)
  6. transport: BottomMenuBarView 두 레이어 분리 (메뉴 버튼 + transport)
  7. overlap 검증 테스트 추가

금지 패턴:
  - 기존 EditorWidgetLayoutBuilder.specs() 반환값 변경 (33개 테스트 즉시 break)
  - 정규화 좌표를 pt 변환 없이 EditorWidgetHostView.position()에 전달
  - transportLiftAdjustment 계산 로직을 transport frame 내부에서 재구현
  - shouldRouteSpecialPreviousNextToTextEditing을 touchpad/special frame 양쪽에 복제
  - x=-50...50 정규화와 pt를 같은 CGRect에 혼용

덱스 확인 포인트:
  1. ContainerGeometryReader 신규 설계 vs 외부 도입 결정
  2. 정규화 좌표계 실익 재검토 — pt 기반 7개 FrameSpec 병행이 더 안전
  3. 기존 33개 테스트 보존: 새 타입 병행 vs 기존 타입 확장 선택
  4. transport safeAreaInsets 접근 방법 결정 (GeometryReader 소유권)
  5. touchpad/zoom/special UIKit gesture delivery 회귀 검증 계획

DEX_VERDICT: 미결 — ContainerGeometryReader 설계 확정 + 정규화 좌표 실익 재검토 후 실행
