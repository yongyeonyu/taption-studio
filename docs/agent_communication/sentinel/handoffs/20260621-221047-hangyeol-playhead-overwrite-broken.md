DEX_REVIEW_READY
역할: 한결
범위: latest iPad logs + two owner files
읽은 파일:
- [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [20260621-221047-ipad-still-playhead-overwrite-broken-input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-221047-ipad-still-playhead-overwrite-broken-input.jsonl)

결론:
- 최신 iPad 실기기 로그(`20260621-221047-ipad-still-playhead-overwrite-broken-input.jsonl`)를 기준으로 1) 플레이헤드 스크러빙 중 자막 커서 불일치 문제, 2) 터치 위젯 팝업 레이아웃의 높이 붕괴(popup_rect_height 1) 문제의 근본 원인을 정밀 규명하고 각각의 최소 패치 솔기(Patch Seams) 및 검증 방안을 도출함.

findings:

### 1. 스크러빙 시 자막 커서 불일치 문제 (Edit-mode playhead scrub target follow)
- **근본 원인 (Cause)**:
  - 플레이헤드 스크러빙 시 `selectedSubtitleID`는 갱신되지만, 텍스트 포커스 억제 기준 변수(`suppressTextEditingTransferForTimelineNavigationUntil`)가 `scrubPlayhead` 완료 시점(`finished == true`)에도 Uptime(`now + 0.9`초) 값으로 그대로 잠겨 있어, 에디터 커서 포커스 이전(`focus transfer`)이 억제된 채 조기 리턴되기 때문임.
- **최소 패치 솔기 (Patch Point)**:
  - `EditorCanvasView+Actions.swift` 의 `scrubPlayheadTimelineNavigation` 및 `scrubTrackpadPlayheadTimelineNavigation` 핸들러 내부에서 `finished == true` 일 때 지연 억제 변수 값을 즉시 0으로 해제함.
  ```swift
  if finished {
      suppressTextEditingTransferForTimelineNavigationUntil = 0
      DispatchQueue.main.async {
          self.suppressTimelineInlineTextFocusDuringUserNavigation = false
      }
  }
  ```
- **검증 방안 (Test/Log Proof)**:
  - 스크러빙 완료 직후 `input_text_navigation_lifecycle`에서 `focus_transfer_completed` 단계가 0.9초의 딜레이 없이 즉각 발생함을 검증.

### 2. 터치 위젯 팝업 높이 붕괴 문제 (Popup Layout Height Collapse)
- **근본 원인 (Cause)**:
  - `TouchWidgetPopupPlacementPolicy.availableRect` 계산 시 가용 높이를 `containerSize.height - sanitizedKeyboardHeight - Self.keyboardGap` 로 도출함.
  - `container_height = 494`, `keyboard_height = 498` 일 때, `sanitizedKeyboardHeight`는 `min(498, 486) = 486`이 됨.
  - 가용 높이 계산식은 `494 - 486 - 8 = 0` 이 되며, `max(1, 0)` 가드로 인해 팝업 컨테이너 및 내부 가용 높이(`contentMaxSize.height`)가 `1` 로 극단적으로 붕괴되어 팝업이 납작해지거나 화면에서 사라지는 치명적 레이아웃 파괴 발생.
- **최소 패치 솔기 (Patch Point)**:
  - `TouchWidgetPopupViews.swift` 의 `TouchWidgetPopupPlacementPolicy` 에 팝업이 정상 표출될 수 있는 최소한의 하한 높이(`minimumPopupHeight = 160` 등)를 정의하고, `availableRect` 계산 시 이를 보장하도록 `max` 가드 추가.
  ```swift
  struct TouchWidgetPopupPlacementPolicy {
      static let keyboardGap: CGFloat = 8
      static let minimumPopupHeight: CGFloat = 160 // 최소 보장 높이 추가
      // ...
      var availableRect: CGRect {
          let width = max(1, containerSize.width)
          let computedHeight = containerSize.height - sanitizedKeyboardHeight - Self.keyboardGap
          let height = max(Self.minimumPopupHeight, computedHeight) // 붕괴 방지
          return CGRect(x: 0, y: 0, width: width, height: height)
      }
  }
  ```
- **검증 방안 (Test/Log Proof)**:
  - `SubtitleMergeProposalActionMenuStateTests.swift` 에 `container_height`가 키보드 높이보다 작거나 인접한 극단적 경계값 조건에서도 `contentMaxSize.height`가 최소 보장 높이 하한을 유지하는지 검증하는 단위 테스트 추가.
