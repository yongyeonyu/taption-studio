DEX_REVIEW_READY
역할: 서린 (QA & False-Confidence 방지)
범위: landscape subtitle edit 10% waveform height trim 회귀 위험 + test gap
커밋 배경: 30aaf426 (EditorWidgetLayout), cf87b189 (VideoTimelinePanels, EditorCanvasView+Widgets)

결론:
  landscape density 모드 진입 조건이 3개 AND guard로 portrait/non-editing 차단됨.
  위험은 낮으나 waveformVerticalScale() 헬퍼와 editorWidgetOverlay 인라인 조건의 구조 중복이
  드리프트 위험을 만든다. 기존 30개 테스트 break 없음. portrait/non-editing 명시 assertion gap 존재.

findings:
  R1 (LOW): portrait false-positive density 활성화 — 3중 AND guard로 차단, 추가 조치 불필요
  R2 (MEDIUM): liftedSegmentsFrame.height 극소값에서 trackpadHeight < 120pt 가능성 — G3 테스트 필요
  R3 (MEDIUM): editorWidgetOverlay 인라인 조건 vs waveformVerticalScale() 조건 드리프트
    - waveformVerticalScale: usesLandscapeKeyboardEditingDensity() 경유 (bottomMenuFrame.width 포함)
    - overlay 인라인: keyboardHeight > 80 && editingTimelineSubtitleID != nil && waveformFrame.width > containerHeight
    - bottomMenuFrame.width <= containerHeight < waveformFrame.width edge case에서 두 경로 불일치 가능
  R4 (LOW-MEDIUM): portrait 회귀 명시 assertion 미존재 — G1, G2 테스트 추가 권고
  R5 (LOW): minimumTopPanelHeight=44 극단 케이스 — max()로 안전, 주의만

test gap:
  G1: portrait keyboard editing에서 waveform scale=1.0 명시 assertion 없음
  G2: topReservedHeight>0(배너) + landscape density 조합의 topPanelHeight >= 44 검증 없음
  G3: liftedSegmentsFrame.height < 150pt 극단 케이스에서 trackpadHeight >= 0 보장 테스트 없음
  G4: waveformVerticalScale() vs 인라인 조건 동일 입력 동일 결과 cross-check 없음
  G5: bottomMenuFrame.width <= containerHeight < waveformFrame.width edge case 단위 테스트 없음

권고 테스트:
  T1 (G1): portrait edit에서 adjustedWaveform.height == waveformFrame.height * 1.0 명시
  T2 (G2): topReservedHeight=84 + landscape density에서 frames[.subtitleEditor]?.height >= 44
  T3 (G3): liftedSegmentsFrame.height=100pt에서 trackpadHeight >= 0
  T4 (G4/G5): waveformVerticalScale()과 인라인 조건 동일 scale 반환 unit test

defer:
  R3 조건 통합 리팩터 — 구현 변경, Dex 직접 판단
  실기기 iPad landscape 실측 레이아웃 proof

DEX_VERDICT: 미결 (Dex 채택 판정 대기)
