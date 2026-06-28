DEX_REVIEW_READY
역할: 한결
범위: BurnedSubtitleVideoExportRenderer async AVFoundation modernization
읽은 파일:
- [BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift)

결론:
`BurnedSubtitleVideoExportRenderer` 내의 deprecated AVFoundation API들을 iOS 16+ async load API로 리팩토링할 때의 안전 경로, Progress Polling 유지 방안 및 `makeVideoComposition` 비동기 전환 범위 분석 보고서입니다.

findings:
1. **AVFoundation Deprecations 대상 및 정리 Seam**:
   - `videoTrack.nominalFrameRate` (179, 455라인), `videoTrack.naturalSize` 및 `preferredTransform` (465, 466라인), `asset.duration` (458라인) 동기 프로퍼티가 경고 대상입니다.
   - `makePlan()`은 이미 `async` 메서드이므로 내부에 `try await videoTrack.load(...)` 비동기 로딩을 손쉽게 적용할 수 있습니다.
   - `session.exportAsynchronously { ... }` (287라인)는 `await session.export()` 비동기 API로 안전하게 치환하여 CheckedContinuation 래핑을 제거할 수 있습니다.
2. **makeVideoComposition의 async 전환 범위**:
   - `makeVideoComposition`은 현재 `private` 메서드로 선언되어 있어 오직 `render()` (227라인) 한 곳에서만 호출됩니다.
   - 따라서 이 함수를 `async`로 전환하고 `naturalSize`와 `preferredTransform`을 비동기로 로드하도록 변경하더라도, 외부 공용 API(예: `prepareAndRender`)나 타 클래스 구조를 흔들지 않고 내부 `render()` 본문 한 곳만 `await`를 추가하여 안전하게 수정할 수 있습니다.
3. **export(to:as:) 마이그레이션과 Progress Polling 유지 방안**:
   - `session.export(to:as:)` 비동기 메서드로 전환하더라도 백그라운드로 띄워둔 `progressTask` 내의 `session.progress` 및 `status` polling 루프는 동일하게 동작하므로 progress reporting을 그대로 유효하게 유지할 수 있습니다.
   - **순서**: `progressTask 실행 -> try await session.export(to:as:) -> progressTask.cancel()` 순으로 조율하여 cancellation 및 progress UI 업데이트 주기를 누수 없이 완수할 수 있습니다.

defer:
- 자막 스타일 이미지 렌더링 시 CALayer CoreAnimation 하드웨어 가속 최적화 및 multi-pass 인코딩 프로파일 매핑 튜닝은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- `makeVideoComposition` 내의 `naturalSize` / `preferredTransform` 비동기 갱신을 위해 메서드 시그니처에 `async`를 추가하고, `render()` 본문에서 `await`로 조율하는 설계 방식의 정합성을 검토해 주십시오.
