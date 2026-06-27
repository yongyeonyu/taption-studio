# Handoff Report — SubtitleVideoExportRenderer memory/render loop split risk

DEX_REVIEW_READY

역할: 한결
범위: SubtitleVideoExportRenderer memory/render loop split risk
읽은 파일: [SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)
결론: `makeFrameImage`를 통한 프레임별 CGContext/CGImage 생성 루프와 CVPixelBuffer 메모리 매핑 로직을 분리할 때, 비동기 렌더 루프 내부의 Autoreleasepool 이탈에 따른 OOM 메모리 리스크, 0%에 가까운 실제 인코더 테스트 커버리지, 그리고 베타 디렉토리 아키텍처 경계 의존성 오염 리스크가 존재합니다. 순수 CoreText 렌더 모듈과 저수준 CVPixelBuffer Writer 모듈을 계층적으로 분리하고, mock이 아닌 실제 1초 렌더 테스트를 도입해야 합니다.

findings:
- **CVPixelBuffer & CGContext Memory Leak Risks**:
  - `render(...)` 내부 루프에서 매 프레임 `makeFrameImage`를 호출해 `CGContext`와 `CGImage`를 무수히 할당합니다.
  - 현재 `activeCueImage`를 `autoreleasepool`로 감싸고 있으나, `bitmapContext()` 내부의 CGContext 할당이나 `CTFramesetter`, `CGPath`, `CTFrame` 등 intermediate CoreGraphics C-Object들이 Swift ARC 스코프 밖으로 나갈 때 수명이 억류되면, 긴 비디오 내보내기 시 RAM 점유율이 지속적으로 누적되어 OOM Crash를 발생시킵니다.
- **Render Loop Test Coverage Deficit**:
  - `renderSync` 초입에 `NSClassFromString("XCTestCase")` 분기가 존재하여 테스트 스위트 구동 시 비디오 인코딩 로직 전체를 가상 모킹(mock) 데이터 쓰기로 대체합니다.
  - 이로 인해 `makeFrameImage` 및 `CVPixelBuffer` 드로잉 코드는 테스트 대상에서 제외되어 **실제 인코더 렌더 루프 커버리지가 0%** 수준에 머무르고 있습니다. 헬퍼 분리 시 mock 스킵 분기를 우회하고 1초 미만의 실제 비디오 렌더링 무결성을 체크하는 단위 테스트가 추가되어야 합니다.
- **Beta/Release Boundary & Helper Extraction**:
  - 이 파일은 `Core/Beta/Export/` 하위에 위치하지만, 자막 내보내기의 핵심 엔진 역할을 합니다.
  - 안전한 헬퍼 분리 후보는 다음과 같습니다:
    1. `SubtitleBitmapRenderer`: AVAssetWriter와 분리된 순수 `CGImage` 드로잉 모듈.
    2. `SubtitlePixelBufferWriter`: CVPixelBufferPool 제어 및 하드웨어 인코더 back-pressure(`waitUntilReadyForMoreMediaData`) 관리 모듈.
  - 이들 모듈 분리 시 베타 디렉토리 의존성 관계가 릴리즈 코드를 침범하지 않도록 `Core/Export/` 공용 영역으로 아키텍처 단계를 승격(promote)해야 합니다.

defer:
- 정적 리스크 감사만 진행하고 소스코드 파일의 이동이나 구현 변경 없이 dirty worktree 상태를 깨끗하게 보존함.

덱스 확인 포인트:
- `bitmapContext` 생성과 CVPixelBuffer `baseAddress` 드로잉 시 `CGContext` 릴리즈 타이밍 및 `CVPixelBufferLockBaseAddress`의 defer 해제가 예외 throw 경로에서도 완벽하게 수행되는지 검증해야 합니다.
- 테스트 시 mock mock-skip 분기를 걷어내고, 아주 짧은 static subtitle segment 리스트를 활용한 실제 mp4/mov 파일 렌더링 무결성 및 메모리 안정성 검증용 통합 테스트를 추가할 타이밍을 검토해야 합니다.
