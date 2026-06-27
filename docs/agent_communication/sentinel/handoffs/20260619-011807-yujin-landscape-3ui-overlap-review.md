DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: landscape editing 3가지 UI 변경안 UX/frame overlap 위험

결론:
  F1 red-box: 미구현, 신설 시 zIndex/hit-test 설계 필수
  F2 special button 확대: zoom 버튼 동반 + minimumMainTrackpadWidth 상향 필요
  F3 ㄴ handle: X축 전용 안전, 시각적 padding 디자인 확인 권고
  F4 동시 hit-test: special 확대 + UIKit handle 38×38pt 영역 비교 필수

findings:

  [F1] red-box slot (HIGH):
    - 현재 미존재. active 세그먼트 강조는 SegmentTimelineChromeStyleResolver.resolve()의 stroke 색상만
    - 별도 overlay 신설 시: zIndex 80(playhead overlay)보다 낮으면 묻힘, 높으면 터치 이벤트 경쟁
    - allowsHitTesting(false) 없으면 세그먼트 터치 흡수 위험
    - 권고: 기존 active stroke 색상 교체 방식으로 구현, 별도 overlay 신설 금지

  [F2] enlarged special buttons (MEDIUM):
    - controlColumnWidth = 148.2pt 고정 수식 (TimelineTrackpadSurfaceLayout.swift L18-21)
    - 버튼 확대 시 zoom 툴바 4개(+/-/triangle/rectangle)도 동일 열 → 동반 검토 필요
    - total panel width < 220.2pt 시 trackpad 메인 영역이 72pt까지 압축
    - 권고: minimumMainTrackpadWidth 72pt → 88pt 상향, zoom 버튼 사이즈 동반 조정

  [F3] ㄴ handle drag (LOW):
    - EditorLayoutEditingBottomLeftHandleView: .bottomLeading, padding(.bottom, 52)
    - UISlider 기반 X축 전용 — Y축(topHeight) 변화 없음
    - transport bar / zoom 버튼과 y-band 겹침 없음
    - cornerHandle(isEditing=false)과 편집 handle(landscapeEditing)은 상호 배타적 — 동시 활성 없음
    - 주의: topHeight 최솟값(220pt) 경계에서 handle이 waveform row에 시각적으로 근접 → 디자인 확인 필요

  [F4] 3가지 동시 hit-test (MEDIUM):
    zIndex 계층: SplitHandle=160 > FloatingNav=120 > PlayheadOverlay=80 > ControlColumn=0(별도 ZStack)
    UIKit UISlider(handle)는 SwiftUI zIndex 무관하게 hitTest 최우선
    충돌 조건:
      - special button column x-band와 video panel leftmost x-band 교차 시 handle UISlider가 버튼 터치 흡수
      - red-box overlay 추가 시 allowsHitTesting(false) 없으면 세그먼트 터치 흡수
      - handle 38×38pt 영역 내 special button + red-box 동시 존재 금지

덱스 확인 포인트:
  1. F1: red-box를 overlay 신설 vs 기존 stroke 교체 결정 (권고: stroke 교체)
  2. F2: controlColumnWidth 목표 크기 결정 → minimumMainTrackpadWidth 동반 상향 여부
  3. F4: special button 확대 px 결정 후 handle x-band 교차 여부 재검토

DEX_VERDICT: 미결 — F1/F2 구현 방식 결정 후 실행
