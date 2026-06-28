DEX_REVIEW_READY
역할: 한결
범위: playback pause 후 timeline double-tap 재편집 진입
읽은 파일: ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UX/Release/EditorTextInputNavigationController.swift, ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UI/Release/ContentViewModel+Playback.swift
결론:
- 편집 모드에서 재생(Playback)을 정지(Pause)한 직후, 타임라인 세그먼트를 더블 탭하여 편집/키보드 재진입을 시도할 때 차단되는 원인은 **`hasPendingExplicitKeyboardHide` 상태가 Playback Cleanup 시점에 초기화되지 않은 채 잔존하기 때문**입니다.
- 재생 실행 시 트리거된 키보드 명시적 숨김 예약(Lifetime: 0.6초~0.8초)이 재생 정지 직후 수동으로 더블 탭하는 시점까지 살아남아, 수동 편집 진입 시도의 포커스 획득(`text_focus`)을 `suppressed_refocus_for_explicit_hide`로 판단해 강제로 `.normal` 모드로 강등시킵니다.

findings:
1. **Explicit Hide 예약의 잔존 문제 (`hasPendingExplicitKeyboardHide`)**
   - 재생 시작 시 키보드를 닫으면서 `beginExplicitKeyboardHideRequest`가 실행되어 `pendingExplicitKeyboardHideSegmentID`와 `pendingExplicitKeyboardHideUptime`이 기록됩니다.
   - 재생이 정지(`pause`)되더라도, 해당 설정이 자동으로 초기화되지 않고 시스템 업타임 기준 `explicitKeyboardHideIntentLifetime` 이내에 사용자가 편집 재진입을 시도하면 `hasPendingExplicitKeyboardHide`가 `true`로 리턴됩니다.

2. **Focus Transfer 차단 로직 (`EditorCanvasView+Keyboard.swift`)**
   - 텍스트 포커스 변경 핸들러 내에서 아래와 같이 명시적 숨김 예약이 펜딩된 상태에서는 포커스 획득 시도를 차단하고 편집 모드를 강제로 해제합니다.
     ```swift
     } else if textInputNavigationController.hasPendingExplicitKeyboardHide {
         cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
         if isEditingTextInputMode(mode, segmentID: segmentID) {
             editorMode = .normal(selectedID: selectedSubtitleID)
         }
         logEditorInteractionTrace(
             action: "text_focus",
             phase: "suppressed_refocus_for_explicit_hide",
             ...
         )
         return // 포커스 획득 차단
     }
     ```

3. **Playback Cleanup 경로 상의 누락**
   - `ContentViewModel+Playback.swift` 등에서 비디오 재생을 일시정지(`pausePlayback`)할 때 비디오 클럭 상태는 정상 정리되지만, `textInputNavigationController.clearExplicitKeyboardHideRequest()`를 호출하여 키보드 예약 상태를 즉시 무력화시키는 클린업 로직이 누락되어 있습니다.

defer:
- 덱스가 패치를 검토할 때, `onBeginTextEditing` (수동 더블 탭에 의한 편집 시작 진입점) 시점이나 `playbackController.pause()`가 호출되는 시점에 `textInputNavigationController.clearExplicitKeyboardHideRequest()`를 명시적으로 실행하는 두 가지 해결책이 있습니다.
- 안전성 측면에서는 사용자의 더블 탭이나 명시적인 UI 인터랙션이 들어오는 시점에 `clearExplicitKeyboardHideRequest()`를 소급 클리어해주는 것이 재생/정지 타이밍 갭을 완전히 방어하는 방법입니다.

덱스 확인 포인트:
- `EditorTextInputNavigationController.swift` 내부의 `clearExplicitKeyboardHideRequest()`가 `private`이 아닌 `internal` 범위이므로 `EditorCanvasView`나 `ContentViewModel`에서 직접 호출이 가능합니다. 이 호출을 `onBeginTextEditing`과 `pausePlayback` 양쪽에 추가할지, 혹은 라이프사이클을 일원화할지 덱스(Dex)의 아키텍처 의사결정이 필요합니다.
