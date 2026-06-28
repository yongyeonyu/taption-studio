DEX_REVIEW_READY
역할: 한결
범위: AV1 transcode fallback + gap edit-mode ownership
읽은 파일:
- [AVAssetWriterFeasibility.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetWriterFeasibility.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

결론:
- AVAssetExportSession 실패를 대체하기 위해 프로젝트 내에 존재하는 가장 적합한 Reader-Writer 유틸리티 경로는 `AVAssetWriterFeasibility.swift` 입니다.
- 무음 영역(gap) 선택 시 자막 편집 모드가 강제 해제되는 정확한 시점은 `beginSubtitleTextEditingCommon` 내부의 `isGap` 즉시 complete 조건문 호출 위치입니다.
- 두 seam에 대한 분석 결과 및 리스크 요소를 아래와 같이 공유합니다.

---

## findings:

### 1. AV1->HEVC 임포트 대체 Reader/Writer 유틸리티 경로
- **최적의 후보 파일**: [AVAssetWriterFeasibility.swift:L52](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetWriterFeasibility.swift#L52)
  - `AVAssetWriterFeasibility.exportProof(asset:outputURL:cues:outputFileType:frameLimit:)`
- **구조적 장점**:
  - `AVAssetReader`로 원본 비디오 트랙을 직접 읽어 프레임 버퍼를 카피(`copyNextSampleBuffer` 및 `copyPixelBuffer`)하고, `AVAssetWriterInputPixelBufferAdaptor`를 사용해 H.265 비디오 파일로 인코딩 출력을 수행하는 완전한 픽셀 카피 루프가 정의되어 있습니다.
- **대체 가능성 (Fallback Seam)**:
  - 이 구조를 응용하면, AVAssetExportSession에서 디코더 미지원으로 변환이 즉시 막히는 문제를 우회하기 위해 프레임 디코딩 단계에서 VLC 소프트웨어 디코더의 아웃풋 프레임이나 supplemental software decoder를 펌핑받아 `AVAssetWriter`로 HEVC 트랙을 쓰도록 리다이렉트하는 최적의 접점이 될 수 있습니다.

### 2. Gap 선택 시 편집 모드 및 키보드 보존이 해제되는 정확한 위치 (Exact Place)
- **파일**: [EditorCanvasView+Keyboard.swift:L127-130](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift#L127-L130)
- **정확한 코드 지점**:
  ```swift
  let isGap = editorSubtitles.first(where: { $0.id == segmentID })?.isGap == true
  if isGap {
      textInputNavigationController.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
  }
  ```
- **해제 흐름 메커니즘**:
  1. gap row 선택 시 텍스트 뷰가 없으므로 `becomeFirstResponder()`가 불리지 않습니다.
  2. 동시에 위 `isGap` 분기가 즉시 동작하여 `completeSubtitleEditorTransferIfNeeded`를 호출하므로 `pendingSubtitleEditorTransferTargetID = nil`로 즉각 증발하며, `scheduleKeyboardRetentionReleaseIfNeeded()`가 구동되어 120ms 뒤 키보드 해제를 대기합니다.
  3. 직후 이전 텍스트 뷰의 비동기 `blur` 이벤트가 발생하며 `handleTextFocusChanged(focused: false)`를 호출할 때, 보존 전막(`pendingSubtitleEditorTransferTargetID`, `isKeyboardRetentionActive`)이 이미 모두 날아간 상태이므로 `isEditingTextInputMode` 분기 내에서 `editorMode = .normal`로 내려앉아 편집 모드가 최종 해제(teardown)됩니다.

---

## defer:
- **AV1 대체 인코더 설계**: `AVAssetWriterFeasibility` 구조를 바탕으로, AV1 하드웨어 디코딩 에러 발생 시 VLC 디코딩 픽셀 버퍼를 `AVAssetWriter`에 직접 밀어넣는 `AV1SoftwareTranscoder` 유틸리티의 설계 타당성 조사를 제안합니다.
- **Gap Teardown 패치**: `isGap`일 때 즉시 complete를 부르는 대신, timeline 편집 모드로의 전환 세션이 끝날 때까지 complete 호출을 연기하거나 가상 target ID를 홀딩하도록 해당 코드 블록을 격리하는 보완 작업을 권장합니다.

## 덱스 확인 포인트:
- `AVAssetWriterFeasibility`는 비디오 트랙만 재인코딩하고 오디오 트랙을 복사(Audio copy)하는 부분이 누락되어 있으므로, 실제 임포트 트랜스코딩 폴백으로 사용할 때 오디오 트랙을 `AVAssetReaderAudioTrackOutput`과 `AVAssetWriterInput`으로 패스스루(Pass-through) 복사하는 루프가 함께 확장되어야 함을 덱스에서 숙지바랍니다.
