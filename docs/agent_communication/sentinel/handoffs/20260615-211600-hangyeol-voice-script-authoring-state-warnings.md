DEX_REVIEW_READY
역할: 한결
범위: VoiceScriptAuthoringState AVFoundation warning/resource seam
읽은 파일:
- [VoiceScriptAuthoringState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VoiceScriptAuthoringState.swift)

결론:
`VoiceScriptAuthoringState` 내에서 대형 미디어 내보내기/믹스다운 시 사용되는 AVFoundation의 동기식 API(duration/exportAsynchronously) Deprecation 경고, 클로저 내 Non-Sendable 객체 캡처 경고, 그리고 실패 시 임시 수출 폴더 cleanup 누수 리스크 분석 및 최소 리팩토링 설계 보고서입니다.

findings:
1. **AVAsset 동기 API 및 exportAsynchronously Deprecation 경고**:
   - 310, 314, 407라인에서 `asset.duration` 및 `asset.tracks`를 동기식으로 조회하고 있습니다. iOS 16+ 에서는 컴파일러 경고를 방지하기 위해 `try await asset.load(.duration)` 및 `load(.tracks)` 비동기 조회를 적용해야 합니다.
   - 384라인의 `exportSession.exportAsynchronously { ... }` 또한 iOS 16+ 에서 Deprecated 되었습니다.
2. **CheckedContinuation 내 Non-Sendable 캡처 경고 (Data Race)**:
   - 383~392라인의 `withCheckedThrowingContinuation` 블록 내에서 `exportAsynchronously` 백그라운드 콜백을 실행할 때, Sendable을 위반하는 `fileManager`, `outputURL` 및 `continuation`이 캡처되고 동기 코드를 실행하여 concurrency warning을 유발합니다.
   - **대안**: `await exportSession.export()` 구조로 리팩토링하면 Continuation 래핑 및 클로저 캡처 구조가 제거되어 경고가 원천 해제됩니다.
3. **내보내기 중간 실패 시 Temp Output Cleanup 롤백 미흡**:
   - `exportRecordings()` 루프 실행 중 `fileManager.copyItem`이 실패하여 throw되거나, `exportMixdown()` 내부에서 에러가 발생해 전체 메서드가 throw로 탈출할 경우, 227라인에서 생성해 두었던 `outputDirectory`와 그 내부에 복사된 고아 파일(orphan file)들이 롤백 삭제되지 않고 그대로 누수(leak)됩니다.

안전한 최소 리팩토링 제안:
- **AVAsset 비동기 로드 적용**:
  ```swift
  // (310-311라인)
  let tracks = try await asset.load(.tracks)
  guard let assetAudioTrack = tracks.first(where: { $0.mediaType == .audio }) else { ... }
  // (314라인)
  let audioDuration = try await asset.load(.duration)
  ```
- **exportSession 비동기 API 도입 (Continuation 제거)**:
  ```swift
  // (383-392라인 대체)
  await exportSession.export()
  guard exportSession.status == .completed,
        fileManager.fileExists(atPath: outputURL.path) else {
      throw VoiceScriptRecordingExportFailure.mixdownExportFailed
  }
  ```
- **Cleanup 롤백 보강**:
  ```swift
  // exportRecordings 내부 body를 do-catch로 감싸 에러 발생 시 outputDirectory 정리
  catch {
      try? fileManager.removeItem(at: outputDirectory)
      throw error
  }
  ```

defer:
- 믹스다운 시 다중 오디오 트랙의 볼륨/오디오 이펙트 믹싱 및 다이내믹 컴프레서 체인 세부 가속 튜닝은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- `exportSession.export()`와 `asset.load(...)` 비동기 API 적용은 iOS 16+ 권장 사양이므로 컴파일 경고 정리에 즉각적인 효과가 있습니다. 제안된 최소 변경 리팩토링 설계가 타당한지 검토 바랍니다.
