DEX_REVIEW_READY
역할: 한결
범위: AV1 transcode + gap edit mode
읽은 파일:
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
- AV1 H.265 트랜스코딩 시 발생하는 `-11838` (AVErrorDecoderTemporarilyUnavailable) 및 status 4 즉시 실패 에러는 A17 Pro / M3 미만 기기의 AVFoundation 하드웨어 AV1 디코더 부재에 기인합니다.
- 무음 영역(gap) 선택 시 자막 편집 모드가 강제 종료되는 것은 `isGap` 진입 순간 전이 타겟이 즉시 파괴되어 이전 셀의 비동기 blur를 가드하지 못하기 때문입니다.
- 두 문제에 대해 리스크가 가장 적은 안전 패치 설계안을 수립하여 보고합니다.

---

## findings:

### 1. AV1 H.265 Transcode 즉시 실패 (-11838 status 4) 분석

#### 원인 및 Seam
- **파일**: [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- **메커니즘**: `AVAssetExportSession`에 `videoComposition`을 주입하여 export를 실행할 때, iOS 시스템은 비디오 프레임을 디코딩하려 시도합니다. 그러나 Apple Silicon A17 Pro / M3 미만 기기에서는 AV1 하드웨어 디코더가 미지원되므로, AVFoundation 내부의 비디오 컴포지션 트랙 생성 과정에서 `AVErrorDecoderTemporarilyUnavailable` (-11838) 에러와 함께 status 4 (`.failed`)로 즉시 변환이 중단됩니다.

#### 안전 패치 제안
- **방향 1: 런타임 하드웨어 가용성 체크**:
  - `DeviceResourceManager`를 연동하여 기기의 하드웨어 사양을 런타임에 먼저 스캔하고, AV1 하드웨어 디코딩이 미지원되는 기기일 경우 Confirm 탭 진입 전에 명확한 미지원 경고 모달을 띄워 사용자 오퍼레이션을 사전 제한합니다.
- **방향 2: 친숙한 에러 피드백 및 복구 가이드**:
  - [ContentViewModel+AV1Transcoding.swift:L124](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift#L124)의 catch 블록에서 에러 코드가 `-11838` 인지 식별하여, 단순히 시스템 에러를 보여주는 대신 "Your device does not support hardware AV1 decoding. Please transcode using a compatible Apple Silicon device or desktop."과 같은 친숙한 복구 가이드 문구를 `statusMessage`에 세팅합니다.

### 2. Gap/Silence Segment 선택 시 Subtitle Edit Mode 종료 Teardown Risk 분석

#### 원인 및 Seam
- **파일**: [EditorCanvasView+Keyboard.swift:L127-130](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift#L127-L130)
  ```swift
  let isGap = editorSubtitles.first(where: { $0.id == segmentID })?.isGap == true
  if isGap {
      textInputNavigationController.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
  }
  ```
- **메커니즘**: gap 영역은 텍스트 입력 뷰가 없으므로 `becomeFirstResponder()`를 타지 못합니다. 이 상태에서 위 코드가 `pendingSubtitleEditorTransferTargetID = nil`로 세션을 즉시 해제해 버리면, 이전 텍스트 뷰의 blur 이벤트가 뒤늦게 들어올 때 `handleTextFocusChanged` 에서 키보드 보존 전막이 무력화되어 에디터 모드가 `.normal`로 강제 종료됩니다.

#### 안전 패치 제안
- **방향 1: `isGap` 강제 complete 제거**:
  - `beginSubtitleTextEditingCommon` 내부의 `isGap` 검사 시 즉시 `completeSubtitleEditorTransferIfNeeded`를 호출하지 않도록 처리합니다. 대신, timeline 편집 모드(`editorMode = .editingTimeline`)로의 모드 전환을 온전히 수립한 후 비동기적으로 전이를 해제하거나 유지하도록 유보합니다.
- **방향 2: 가상 Gap 포커스 세션 유지**:
  - `EditorTextInputNavigationController`에 가상의 gap 포커스 타겟 ID를 보존하게 하여, 텍스트 뷰가 없는 gap 상태에서도 `shouldPreserveKeyboardDuringSubtitleEditorTransfer`가 `true`를 반환하도록 설계하여 비동기 blur에 의한 teardown을 원천 차단합니다.

---

## defer:
- AV1 하드웨어 디코딩 가용 기기 리스트를 `DeviceResourceManager` 내에 명문화하고, 구형 iPad Pro 및 A-시리즈 기기에서의 안전한 트랜스코딩 폴백 경고 로직 테스트 케이스 추가를 권장합니다.

## 덱스 확인 포인트:
- `isGap` 일 때 `completeSubtitleEditorTransferIfNeeded`를 강제 호출하도록 한 이유가 timeline 편집 모드로의 완전한 전이를 보장하기 위함이었는지 덱스의 설계 의도 확인이 필요합니다.
