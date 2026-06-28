DEX_REVIEW_READY
역할: 한결
범위: ContentViewModel+Playback*.swift, EditorCanvasView.swift, edit-mode playback focus sync
읽은 파일: ios/Taption/UI/Release/ContentViewModel+Playback.swift, ios/Taption/UI/Release/EditorCanvasView.swift
결론:
- edit-mode playback에서 재생 위치에 따라 `selected subtitle`이 바뀔 때 텍스트 커서와 에디팅 타겟이 함께 따라가도록 구현하는 최소 owner-path는 **`ContentViewModel`의 `syncPlaybackActiveSubtitleIfNeeded`에서 유입된 `selectedSubtitleID` 변화를 `EditorCanvasView`의 `onChange` 관찰자에서 차단(Suppress)하지 않고 포커스 전이(`prepareTextEditingTransferIfNeeded`)로 흘려보내도록 우회하는 경로**입니다.

findings:
1. **재생 중 selectedSubtitleID 갱신 경로 (`ContentViewModel+Playback.swift`)**
   - `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` 내에서 현재 재생 프레임에 해당하는 자막 ID를 주기적으로 계산하여 `selectedSubtitleID`를 갱신합니다.
     ```swift
     let selectionID = selectionIDForPlaybackSync(nextID: nextID, currentFrame: currentFrame)
     if selectedSubtitleID != selectionID {
         selectedSubtitleID = selectionID // 이 갱신이 뷰 관찰자로 유입됨
     }
     ```

2. **텍스트 커서 전이 차단 및 억제 해제 지점 (`EditorCanvasView.swift`)**
   - `.onChange(of: selectedSubtitleID)` 관찰자 내부에서 재생 중(`isPlaying == true`)일 때는 포커스가 깜빡거리는 것을 막기 위해 `isPlaybackSelection = isPlaying`으로 설정되어 포커스 전이 시도를 강제로 억제(조기 return)합니다.
     ```swift
     let isPlaybackSelection = isPlaying
     let shouldSuppressTextTransfer = isTimelineNavigationSelection || isPlaybackSelection
     ...
     guard !shouldSuppressTextTransfer else {
         // applied_without_text_transfer 로그만 찍고 return하여 포커스 전이가 차단됨
         return
     }
     ```
   - **해결을 위한 최소 제안**: 재생 중에도 커서와 에디팅 타겟이 따라가려면 `isPlaybackSelection`에 의한 억제 조건을 해제하거나 완화하여, `guard !shouldSuppressTextTransfer`를 통과한 후 아래의 포커스 전이 로직이 실행될 수 있도록 허용해야 합니다.
     ```swift
     if !isFastNavigationFocusTarget && !isExistingEditingTarget {
         prepareTextEditingTransferIfNeeded(to: id) // 새 편집 타겟으로 커서와 텍스트 포커스를 이전함
     }
     ```

defer:
- 재생 중 자막 간의 포커스 전이가 일어날 때, 이전 자막 텍스트 뷰가 화면에서 사라지고 새 자막 텍스트 뷰가 렌더링되면서 순간적으로 포커스가 상실(blur)될 수 있습니다.
- 이때 키보드가 내려가지 않도록 `EditorCanvasView+Keyboard.swift` 내의 `preserveKeyboardForLockedEditingIfNeeded()`나 `isKeyboardRetentionActive` 정책이 재생 중 포커스 전이 찰나의 순간에도 작동할 수 있도록 `activeTextEditingTransferTargetID` 및 키보드 유지 정책의 타이밍 정렬이 동반 검증되어야 합니다.

덱스 확인 포인트:
- 재생 속도가 빠를 때(예: 배속 재생) 혹은 자막 세그먼트 길이가 극도로 짧을 때 포커스 전이(`prepareTextEditingTransferIfNeeded`)가 매 프레임 연속해서 일어나면 iOS 시뮬레이터와 실기기에서 키보드가 심하게 깜빡이거나 텍스트 입력 성능 저하가 발생할 수 있습니다. 덱스(Dex)는 디바이스 성능 스펙에 맞춰 최소 재생 유지 시간(Interval) 동안 포커스 전이를 디바운스(Debounce)할지 여부를 함께 검토해야 합니다.
