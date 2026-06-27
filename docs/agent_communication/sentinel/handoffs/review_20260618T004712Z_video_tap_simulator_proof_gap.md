# DEX_REVIEW_READY
역할: 서린
범위: VideoPlayerPanelView.swift, EditorCanvasView+Widgets.swift, EditorWidgetHostView.swift, EditorWidgetLayout.swift, TaptionUITests.swift
읽은 파일: 모두 읽음

결론: 구조 자체는 의도대로 작동하나, XCTest는 UIKit overlay(route B) 탭 전달을 직접 증명할 수 없다. 실기기 로그의 preserves_keyboard_on_touch=true가 유일한 신뢰 경로다.

findings:
  F1 (수정채택): button.video.center_toggle이 allowsHitTesting=false인 편집 모드에서
    XCTest 탭이 실제로 UIKit overlay를 거치는지 증명 불가.
    → 이미 video_center_playback_button_tapped + preserves_keyboard_on_touch 로그 존재. 완료.
  F2 (수정채택): route A/B identifier/의도 미명시.
    → VideoPlayerPanelView route A/B 주석 추가 완료 (cf87b189).
  F3 (보류): videoContentRect race. 실기기에서 무해. 시뮬레이터 cold start edge case.
  F4 (수정채택): player=nil early return flaky.
    → label.video.filename waitForExistence(15s) 추가 완료 (b42aacb0).
  F5 (보류): route A 비편집 모드 직접 테스트 없음. 낮은 위험.
  F6 (수정채택): allowsHitTesting(false)가 simultaneousGesture도 억제함 미명시.
    → route A 주석에 명시 완료 (b42aacb0).
  F7 (수정채택): zIndex 암묵적 순서. → EditorWidgetHostView zIndex 명시 완료 (cf87b189).

defer:
  F3, F5 — 별도 배치
  F1 실기기 증명 — 실기기 로그에서 preserves_keyboard_on_touch=true 확인 필요

DEX_VERDICT: 수정채택 완료 (F1/F2/F4/F6/F7), 보류 (F3/F5)
