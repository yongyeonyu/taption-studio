DEX_REVIEW_READY
역할: 한결
범위: ContentViewModel playback sync + EditorCanvasView text focus transfer
읽은 파일: ios/Taption/UI/Release/ContentViewModel+Playback.swift, ios/Taption/UI/Release/EditorCanvasView.swift
결론:
- 편집 모드 재생(playback) 중 재생 시간 진행에 맞춰 `selected subtitle`이 바뀔 때 `editing target` 및 `text cursor`를 실시간으로 이동시키는 최소 owner-path는 **`ContentViewModel+Playback.swift`에서 갱신한 `selectedSubtitleID` 변화를 `EditorCanvasView.swift`의 `onChange` 관찰자가 수신했을 때, 재생 상태(`isPlaying == true`)로 인해 텍스트 전송이 억제(`shouldSuppressTextTransfer`)되던 뷰 레벨의 차단 조건을 우회하여 `prepareTextEditingTransferIfNeeded(to:)`가 호출되도록 제안하는 경로**입니다.

findings:
1. **재생 중 selectedSubtitleID 갱신 주체 (`ContentViewModel+Playback.swift`)**
   - `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` 내에서 `selectedSubtitleID = selectionID` 업데이트를 통해 뷰로 최신 자막 선택 상태를 발행합니다.
2. **커서 및 편집 대상 이전 차단 지점 (`EditorCanvasView.swift`)**
   - `.onChange(of: selectedSubtitleID)` 관찰자에서 `let isPlaybackSelection = isPlaying` 이 설정되어 `shouldSuppressTextTransfer`가 `true`가 되고 포커스 전송이 차단(`return`)됩니다.
   - **우회 패치 제안**: 재생 중에도 커서와 에디팅 대상을 동기화하기 위해 `isPlaybackSelection = false`로 우회하면, 기존의 `prepareTextEditingTransferIfNeeded(to: id)`가 동작하여 커서와 텍스트 포커스를 자동으로 다음 자막으로 이전시킵니다.

defer:
- 포커스가 다음 자막 텍스트 뷰로 물리적으로 이동할 때 일시적인 blur로 인해 키보드가 닫히지 않도록 `preserveKeyboardForLockedEditingIfNeeded()` 와의 연동 보완이 필수적입니다.
- 고속/단일 프레임 자막 구간에서 포커스가 너무 빠르게 갱신될 때의 깜빡임 현상을 방지하기 위해 디바운스(Debounce) 로직의 병행 적용을 덱스(Dex)에서 보완 검토해야 합니다.
