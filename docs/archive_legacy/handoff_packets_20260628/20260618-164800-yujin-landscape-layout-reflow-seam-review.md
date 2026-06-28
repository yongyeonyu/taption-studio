DEX_REVIEW_READY — Landscape Layout Reflow: Owner Seam & Regression Risk Review
역할: 유진 (editor workflow / interaction clarity)
범위: landscape edit 레이아웃 변경안 — waveform/segments 오른쪽 끝을 videoPlayer.minX에서 끊고 videoPlayer 오른쪽에 zoom/special controls 열 신설

owner seam (HIGH):
  1. EditorPadLandscapeLayout.specs (EditorWidgetLayout.swift L142-175)
     - waveform/subtitleSegments width: canvasSize.width → videoPlayerMinX로 교체 필수
     - 수정 없이 변경하면 waveform/segments가 전체 너비를 덮음
  2. makePadLandscapeLayout (L418-475)
     - specialColumnWidth 개념 없음. videoWidth 계산 공식도 변경 필요
     - 신규 computed property: specialColumnWidth, waveformAndSegmentsWidth 권고

secondary seam (MEDIUM):
  3. EditorCanvasView+Widgets.swift timelinePlayheadBridge
     - waveformFrame.minX가 0이 아닌 값으로 바뀌면 playhead xPosition 오차 위험
     - waveform.width == segments.width 동기화 필수
  4. VideoTimelinePanels.swift
     - touchpad/trackpad은 proxy.size.width로 자동 추종 (감도 변화 있음)
     - controlColumn squeeze 위험: minimumMainTrackpadWidth=72pt 보호 있으나 확인 필요

test break 위험 (MEDIUM):
  - padLandscapeLayoutUsesSeparateMovableWidgetSpecs: waveform.width==1200 assertion fail
  - padLandscapeLayoutClampsSavedPreferenceToMinimumPanelSizes: videoWidth==336 assertion fail
  - topBannerReservedHeightReducesWidgetCanvasWithoutOverflow: videoPlayer.maxX 불일치
  - landscape keyboardEditingFrames 테스트들: 픽스쳐 1200 하드코딩이라 pass 유지되나
    실제 앱 경로와 괴리 → false confidence

portrait 영향: NONE
  - EditorPadPortraitIntegratedLayout, EditorPhonePortraitLayout 모두 canvasSize.width 전체 사용
  - landscape 변경 범위 밖

권고:
  1. EditorPadLandscapeLayout에 specialColumnWidth, waveformAndSegmentsWidth computed property 추가
  2. specs.waveform/subtitleSegments.width = waveformAndSegmentsWidth로 교체
  3. waveform.width == segments.width single source of truth 유지 (playhead bridge 정합)
  4. landscape layout test fixture 너비 assertion 완화 또는 새 값으로 갱신
  5. 구현 후 감도 변화를 실기기로 확인 (자동 추종이지만 UX 체감 달라짐)

위험 등급 요약:
  EditorPadLandscapeLayout.specs 변경: HIGH (핵심 seam)
  specialColumnWidth 미정의: HIGH
  playhead bridge 불일치: MEDIUM
  test fixture 괴리: MEDIUM
  touchpad 감도 변화: MEDIUM (UX 체감)
  portrait/phone: LOW (범위 밖)

DEX_VERDICT: 미결 (이번 배치 범위 밖 — 사용자 레이아웃 변경 지시 시 실행)
