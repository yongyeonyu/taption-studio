DEX_REVIEW_READY
역할: 한결
범위: playback + keyboard retention owner path
읽은 파일: ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift, ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
결론:
- 편집 모드 재생 시 키보드가 내려가고 편집 세션이 끊어지는 주원인은 **재생 시작 시 `selectedSubtitleID`가 `nil`로 강제 초기화되고, 재생 상태(`isPlaying == true`)일 때 키보드를 강제 유지해 주는 Retention 정책이 누락되었기 때문**입니다.

findings:
1. **재생 토글 시 selectedSubtitleID 강제 제거 (`ContentViewModel+PlaybackTimeline.swift`)**
   - `togglePlayback()` 실행 시 재생 시작(`else` 블록) 부분에서 `selectedSubtitleID = nil`로 설정됩니다.
     ```swift
     } else {
         activeTimelineScrubPreviewFrame = nil
         preservesSelectedSubtitleDuringPlaybackSync = false
         preservesSelectedSubtitleAfterPlaybackStopsUntil = 0
         pendingPlaybackSelectionOverride = nil
         selectedSubtitleID = nil // 이 설정이 뷰 바인딩 포커스를 즉시 파괴함
         playbackController.play()
         setPlaybackActive(true)
     }
     ```
   - 이로 인해 뷰 계층에서 포커스 대상 자막 정보가 사라져 텍스트 입력창이 `blur` 되고 키보드 닫힘 시퀀스가 유발됩니다.

2. **포커스 전이 억제 분기와 nil 포커스 고착 (`EditorCanvasView.swift`)**
   - `.onChange(of: selectedSubtitleID)` 관찰자에서 재생 중(`isPlaying == true`)에는 `shouldSuppressTextTransfer`가 `true`가 되어 편집 대상 전이(`prepareTextEditingTransferIfNeeded`)를 억제하여 재생 중 텍스트 깜빡임을 막습니다.
   - 그러나 재생 시작 시 이미 `selectedSubtitleID`가 `nil`로 유실되었으므로, `newValue = nil`이 되어 `if let id = newValue` 분기를 타지 못하고 포커스 해제 상태가 고정됩니다.

3. **재생 상태 키보드 Retention 정책 누락 (`KeyboardNavigationOverlayPolicy.swift`)**
   - `shouldDismissEditingOnSoftwareKeyboardHide` 등의 키보드 닫힘 판단 함수와 `EditorCanvasView+Keyboard.swift`에 비디오 재생 상태(`isPlaying`) 시 키보드 및 편집 모드를 명시적으로 Lock(유지)해 주는 Retention 예외 코드가 부재합니다. 포커스가 `nil`이 됨에 따라 `isSubtitleEditorTextFocused` 등이 `false`가 되어 최종적으로 에디팅 세션이 종료(`.normal` 모드로 강등)됩니다.

수정 제안 (최소 patch 방향):
1. **selectedSubtitleID 보존**:
   - `ContentViewModel+PlaybackTimeline.swift` 의 `togglePlayback()` 에서 재생 시작 시 `selectedSubtitleID = nil` 설정을 제거하거나, 현재 편집 모드(`isEditing`)가 활성 상태일 때는 이 초기화를 건너뛰도록 분기 처리합니다.
2. **Playback Keyboard Retention 추가**:
   - `KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide` 또는 `EditorCanvasView+Keyboard.swift` 내의 `preserveKeyboardForLockedEditingIfNeeded()`에 `isPlaying && (editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil)` 조건을 추가하여, 재생이 돌더라도 편집 세션이 살아있는 한 키보드가 물리적으로 내려가지 않도록 차단(Retention)합니다.
