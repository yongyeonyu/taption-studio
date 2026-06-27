DEX_REVIEW_READY
역할: 서린
범위: AV1 transcode failure-context review
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)

결론:
`AV1HEVCTranscodingService` 내의 소프트웨어 폴백 트랜스코더(assetReaderWriter, imageGenerator, vlcFrameStream) 실패 시 에러 콘텍스트의 갱신이 누락되어, `ContentViewModel` 최종 실패 로그(`av1_transcode_completed` - status: error)에 실제 실패 원인이 유실되고 이전 Direct/Composition 단계의 **stale AVFoundation error**가 덮어써져 기록되는 정적 분석 결과 보고서입니다.

findings:
1. **소프트웨어 폴백 단계의 captureFailureContext() 갱신 누락**:
   - `AV1HEVCTranscodingService.swift` 내 `transcodeAV1ToHEVC()`에서 direct 및 composition 단계 실패 시에는 `captureFailureContext()`를 호출하여 `lastFailureContext`를 갱신하지만, `assetReaderWriter` 및 `imageGenerator` 실패 시에는 `captureFailureContext()`를 호출하지 않고 `emit(.retrying(...))`만 수행합니다.
   - 마지막 `vlcFrameStream` 실패 시에는 아예 catch 블록 없이 호출부로 에러를 직접 rethrow하므로 `lastFailureContext`를 갱신할 기회가 없습니다.
2. **ContentViewModel에서의 Stale Error 로깅**:
   - `ContentViewModel+AV1Transcoding.swift` 78라인의 catch 블록은 `transcodeService.lastFailureContext`를 조회하여 최종 실패 정보(`reason`, `status_raw`, `error_domain`, `error_code`)를 로깅합니다.
   - 만약 소프트웨어 폴백 단계에서 최종 실패하더라도 `lastFailureContext`가 갱신되지 않았기 때문에, direct/composition 단계에서 캡처되었던 과거의 `lastFailureContext` 값이 그대로 읽히게 됩니다.
   - 결과적으로 실제 최종 실패 원인(VLC 디코딩 에러, ReaderWriter 에러 등)이 마스킹되고 stale AVFoundation error로 최종 기록되는 오류 진단 유실 현상이 발생합니다.

defer:
- `lastFailureContext` 외의 UI 상 에러 상세 정보 표시 형식 튜닝 및 다국어 에러 스트링 대응은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- `AV1HEVCTranscodingService.swift` 내에 `AVAssetExportSession`뿐만 아니라 일반 `Error`도 전달받아 `lastFailureContext`를 생성할 수 있도록 `captureFailureContext(for error: Error)` 형태로 일반화하는 설계가 필요합니다.
- 소프트웨어 폴백 단계의 catch 블록과 최종 VLC 단계의 throw 직전에 이 갱신 헬퍼를 명시적으로 호출하여, `ContentViewModel`이 항상 가장 마지막에 발생한 실제 에러를 로그에 남길 수 있도록 보정하는 설계 방향을 검토해 주십시오.
