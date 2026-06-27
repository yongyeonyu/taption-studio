DEX_REVIEW_READY
역할: 한결 (Architecture / State Ownership / Rollback Risk)
범위: UIKit input overlay playhead routing
읽은 파일:
- [TimelineContexts.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineContexts.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
`TimelineInputOverlayView`의 캡처된 입력을 `SubtitleFrameTrackView`를 통해 기존 플레이헤드 스크럽 콜백으로 라우팅할 때, SwiftUI의 비동기 상태 전파 속도로 인해 **재생 튕김(Jitter), 프레임 드랍(Hitch), 편집 포커스 훼손(Focus Destruct)** 등의 3대 회귀 위험이 있습니다.
이를 예방하기 위해, 스크러빙 진행 중(Drag-in-progress)에는 디코더 부하를 줄이기 위해 `finished = false`인 경량 seek를 사용하고 터치 릴리즈 시에만 `finished = true`를 1회 호출하도록 보장해야 하며, 편집 모드 중 스크러빙 시작 시 키보드/에디터 포커스 해제(`dismissPortraitEditing`)를 동기화 채널로 일관되게 처리해 주어야 합니다.

findings:

### 1. State Ownership 및 재생 튕김(Scrub Jitter) 위험
*   **원인**: 비디오의 현재 프레임 상태(`currentFrame`)는 `ContentViewModel` 및 AVPlayer/VLC 내부 디코더 재생 시계가 소유합니다. UIKit Overlay에서 계산한 임의의 프레임이 `@Published` 퍼블리시 채널을 타고 뷰에 돌아오는 시간차(1~2프레임 지연)가 발생할 때, 재생 엔진이 여전히 작동 중(isPlaying)이거나 뷰가 스크럽 입력과 실시간 프레임을 동시에 수신하면 플레이헤드가 손가락 위치에서 앞뒤로 튕기는 Jitter 현상이 일어납니다.
*   **해결책**: 스크러빙 시작 신호인 `onTrackpadPlayheadMovementModeChanged(true)`가 수신되는 즉시 비디오 재생을 일시정지(pause) 상태로 강제 전환하고, 재생 스크럽 상태 플래그를 두어 바인딩 루프를 단방향으로 차단해야 합니다.

### 2. 중복 Scrub 및 디코더 병목 (Redundant Frame Commit)
*   **원인**: `touchesMoved` 이벤트는 ProMotion 기기에서 초당 120회 이상 발생합니다. 이때 매번 `finished = true`로 프레임 커밋을 요청하거나, 중복된 프레임(예: 드래그 거리가 미세하여 프레임 번호의 변화가 없는 상태)에 대해 콜백을 중복 트리거하면 비디오 디코더가 seek 큐를 처리하지 못해 UI 스레드가 멈추는 데드락이나 심각한 프레임 유실이 유발됩니다.
*   **해결책**:
    *   *프레임 중복 제거*: 이전 `touchesMoved`에서 발송한 프레임 번호와 동일한 번호는 퍼블리시를 생략하는 중복 필터링을 오버레이 단에서 수행합니다.
    *   *생명주기 매핑*: `touchesBegan` 시 `onTrackpadPlayheadMovementModeChanged(true)`, `touchesMoved` 시 `onTrackpadPlayheadScrubToFrame(frame, false)`, `touchesEnded` 및 `touchesCancelled` 시 `onTrackpadPlayheadScrubToFrame(frame, true)`와 `onTrackpadPlayheadMovementModeChanged(false)`를 엄격히 짝지어 발송합니다.

### 3. Normal / Edit Mode 전환 및 에디터 포커스 파괴 위험
*   **원인**: 사용자가 자막 편집(Edit Mode) 중에 텍스트 키보드를 띄워둔 채 플레이헤드를 드래그하여 다른 구간으로 Seek할 경우, 적절한 편집 종료 처리(`dismissPortraitEditingForTouchpadInput()`)가 누락되면 키보드는 열려 있는 채로 텍스트 데이터의 세그먼트 매핑과 뷰의 포커스 인덱스가 불일치해져 텍스트 소실 또는 앱 오작동으로 이어집니다.
*   **해결책**: UIKit Overlay에서 `.playhead` 드래그 동작이 시작되는 즉시 `dismissPortraitEditingForTouchpadInput()`에 상당하는 에디터 포커스 해제 및 키보드 resign 처리를 먼저 명시적으로 트리거한 후, 스크러빙 세션을 개시해야 합니다.

---

### 2. 패치 라우팅 세부 아키텍처 (제안)

```
[UIKit TimelineInputOverlayUIView]
     │
     ├─► touchesBegan (Playhead Target)
     │     └─► onCapturedInput(.began, targetFrame)
     │           └─► callbacks.onTrackpadPlayheadMovementModeChanged(true)
     │
     ├─► touchesMoved (Playhead Target)
     │     └─► (Frame changed? Yes)
     │           └─► onCapturedInput(.moved, targetFrame)
     │                 └─► (If edit mode: dismissPortraitEditing)
     │                 └─► callbacks.onTrackpadPlayheadScrubToFrame(targetFrame, false)
     │
     └─► touchesEnded / touchesCancelled (Playhead Target)
           └─► onCapturedInput(.ended, targetFrame)
                 └─► callbacks.onTrackpadPlayheadScrubToFrame(targetFrame, true)
                 └─► callbacks.onTrackpadPlayheadMovementModeChanged(false)
```

defer:
*   플레이헤드가 아닌 자막 경계 핸들(`.boundaryHandle`) 드래그 시에는 trim/grow 자막 조절을 위한 전용 콜백(`onBeginSubtitleSegmentMove`, `onFinishSubtitleSegmentMove` 등)으로 우회 처리해야 하므로, 본 패킷의 플레이헤드 스크럽 라우팅 채널과 물리적으로 분리해서 설계되어야 합니다.

덱스 확인 포인트:
*   `SubtitleFrameTrackView`에서 overlay의 onCapturedInput 콜백을 가로채서 `callbacks`로 보낼 때, `dismissPortraitEditingForTouchpadInput()`가 누락되어 포커스 일관성이 파괴되지 않는지 검사하는 것이 최우선 검증 포인트입니다.
