DEX_REVIEW_READY
역할: 한결
범위: AVAssetExportSessionFeasibility async AVFoundation modernization
읽은 파일:
- [AVAssetExportSessionFeasibility.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetExportSessionFeasibility.swift)

결론:
`AVAssetExportSessionFeasibility` 내의 deprecated 동기 API(`exportAsynchronously`, track geometry 프로퍼티 등)를 비동기 API로 전환할 때의 리스크 분석 및 최소 안전 Seam 설계 보고서입니다.

findings:
1. **AVAssetTrack Geometry 비동기 로딩 Seam**:
   - `makeExportComposition` (162라인) 및 `makeSubtitleOverlayVideoComposition` (191, 211, 212라인) 내에서 `preferredTransform`, `naturalSize`, `nominalFrameRate` 프로퍼티에 동기 접근하여 컴파일 경고가 뜹니다.
   - **해결 Seam**: 각 async 메서드 진입 시점에 `let (naturalSize, transform) = try await videoTrack.load(.naturalSize, .preferredTransform)` 형태로 한 번에 비동기 로드하여 로컬 변수로 할당한 후, `normalizedRenderSize` 등의 헬퍼 인자로 전달하여 중복 I/O를 방지하는 설계가 가장 안전합니다.
2. **exportCompatibilityProof 내 Cancellation 및 Failure Semantics 리스크**:
   - `session.exportAsynchronously { ... }` (132라인)를 비동기 `await session.export()`로 전환하면 CheckedContinuation 오버헤드가 해소됩니다.
   - 만약 `try await session.export(to:as:)` 최신 API를 적용하여 마이그레이션할 경우, 이 API는 throws를 유발하므로 기존 `exportCompatibilityProof`가 에러를 던지지 않고 `.exportFailed` 리포트를 안전하게 반환하던 규격이 깨질 위험이 있습니다.
   - **대책**: export 호출부를 `do-catch` 블록으로 안전하게 감싸서, 에러 발생 시 `.exportFailed` 리포트를 롤백 리턴하도록 설계해야 예외 모델의 정합성이 유지됩니다.

defer:
- 시뮬레이터 환경에서 CoreAnimation subtitle composition과 AVAssetExportSession 결합 시 VideoToolbox 프로세스 오버플로우 재부팅 이슈 분석은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- `exportCompatibilityProof`에서 `do-catch` 방어막을 씌워 `export(to:as:)`의 raw exception 전파를 차단하고 feasibility report 반환 규격을 유지하는 설계안이 유효한지 검토 바랍니다.
