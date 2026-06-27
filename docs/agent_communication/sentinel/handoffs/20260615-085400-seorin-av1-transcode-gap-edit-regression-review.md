DEX_REVIEW_READY
역할: 서린
범위: AV1 transcode + gap edit regression
읽은 파일:
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
- 무음 영역(gap) 및 나중 자막(later subtitle) 선택 시 자막 편집 모드가 강제 해제(.normal 복귀)되는 근본 원인은 텍스트 입력창 부재에 따른 포커스 획득 이벤트 결여 및 비동기 렌더링 지연 시 포커스 보존/전이 세션(Transfer Target)이 조기에 파괴되기 때문입니다.
- AV1 트랜스코딩 진행 및 자막 포커스 전이 시의 취약성과 리스크를 좁은 seam 수준에서 규명하여 아래와 같이 리포트를 작성했습니다.

---

## findings:

### 1. AV1 Transcode Progress / Import Seams 리스크
- **진행 상태 유실 리스크**:
  - `confirmAV1Transcoding()` 비동기 Task 루프에서 진행 상태 갱신이 100ms 주기로 MainActor를 거쳐 업데이트되지만, 미디어 파싱 에러나 export 세션 오동작 시 `.failed` 상태 감지 즉시 `clearAV1TranscodingProgressState()`가 돌며 진행률이 0으로 초기화됩니다. 이 과정에서 변환 오류 문자열(`statusMessage`)이 Published 바인딩을 통해 SwiftUI 뷰에 반영되기 전에 모달이 소멸하여 에러 가시성이 묻힐 위험이 있습니다.

### 2. Gap 및 Later Subtitle 선택 시 편집 모드 강제 해제 원인 (Risk-first)

#### 원인 A: 무음 영역(gap row) 선택 시의 포커스 홀딩 실패
- **구조적 문제**: [EditorCanvasView+Keyboard.swift:L127](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift#L127)
  ```swift
  let isGap = editorSubtitles.first(where: { $0.id == segmentID })?.isGap == true
  if isGap {
      textInputNavigationController.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
  }
  ```
- **리스크 메커니즘**:
  1. gap row는 텍스트 입력 창이 존재하지 않아 UIKit 레벨의 `becomeFirstResponder()`를 획득할 텍스트 뷰가 없습니다.
  2. 따라서 `handleTextFocusChanged(focused: true)`가 전혀 발생하지 않는 상태에서, 위 코드로 인해 `pendingSubtitleEditorTransferTargetID` 가 즉각 `nil`로 리셋됩니다.
  3. 이어서 이전 텍스트 뷰가 blur 되면서 `handleTextFocusChanged(focused: false)`가 최종 도달하는데, 이 시점에 포커스 유지막(`pendingSubtitleEditorTransferTargetID` 및 `isKeyboardRetentionActive`)이 이미 파괴된 상태이므로 `editorMode = .normal` 분기로 강제 진입하여 편집창이 닫힙니다.

#### 원인 B: 원거리 자막(later subtitle) 이동 시의 포커스 취득 지연
- **구조적 문제**:
  - 자막 에디터 리스트 상에서 멀리 떨어진 자막 세그먼트를 클릭 시 스크롤 애니메이션 및 해당 셀의 비동기 지연 렌더링이 발생합니다.
- **리스크 메커니즘**:
  - [EditorTextInputNavigationController.swift:L8](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift#L8)의 `focusAcquisitionShieldReleaseDelayNanoseconds`는 520ms로 하드코딩되어 있습니다.
  - 타겟 텍스트 뷰가 520ms 내에 뷰 계층에 로드되어 `becomeFirstResponder`를 완전히 획득하지 못하면, 쉴드가 유실되면서 이전 텍스트 뷰의 비동기 `blur` 처리가 유입될 때 키보드 보존 전이가 끊어지고 에디터 편집 상태가 강제 이탈하게 됩니다.

---

## defer:
- **Gap 편집 상태 보존을 위한 헬퍼 설계**: gap row를 선택하거나 gap을 경유하더라도 편집 상태 유지용 가상 포커스 홀더(예: `activeMode = .timeline` 혹은 가상 포커스 ID)를 등록하게 하여, 텍스트 뷰 유무와 상관없이 키보드 보존 상태가 유지되도록 예외 처리가 가미되어야 합니다.
- **Acquisition Shield 유연화**: 스크롤 거리나 뷰의 생성 속도에 대응할 수 있도록 비동기 렌더링이 완료되어 포커스가 닿을 때까지 Shield를 안전하게 잠금해줄 수 있는 양방향 핸드셰이크(Handshake) 포커스 잠금 상태 설계가 필요합니다.

## 덱스 확인 포인트:
- `beginSubtitleTextEditingCommon` 내부에서 `isGap`인 경우 강제로 `completeSubtitleEditorTransferIfNeeded`를 호출하는 설계의 최초 의도가 무엇이었는지 검토하고, gap 이동 시에도 텍스트 에디터의 키보드가 꺼지지 않아야 하는 요구사항과 모순되지 않는지 덱스의 확인이 필요합니다.
