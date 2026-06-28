DEX_REVIEW_READY
역할: 서린
범위: AV1 preload prompt seam and proof path
읽은 파일:
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)

결론:
- `isRunningTests()` 및 `AISS_PRELOAD_LOCAL_FIXTURE` 환경 변수 감지로 인해 테스트 실행 환경에서는 AV1 검출/트랜스코더 프롬프트가 강제 스킵(`openDirectVideo()`)됩니다.
- 이 바이패스 조건은 테스트 오버헤드를 막는 Seam 역할을 하지만, 실제 프롬프트 노출 및 HEVC 트랜스코드 세션의 완료성을 보증하는 테스트 수립을 방해하여 치명적인 "거짓 신뢰 위험(False-Confidence Risks)"을 유발합니다.

---

## findings:

### 1. 현재의 AV1 Prompt Bypass Seam 구조
- **스킵 가드**: [ContentViewModel+MediaOpen.swift:L57](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift#L57) 및 L123에서 `isRunningTests()`가 참이거나 `skipAV1Prompt`가 참인 경우 AV1 디바이스 검출 작업을 패스하고 직접 재생 세션(`openDirectVideo()`)으로 진입합니다.
- **감지 로직**: [ContentViewModel+Playback.swift:L26](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift#L26)의 `isRunningTests()`는 `XCTestConfigurationFilePath` 혹은 `AISS_PRELOAD_LOCAL_FIXTURE == "1"`이 활성화되어 있을 때 참을 반환합니다.

### 2. False-Confidence Risks (거짓 신뢰 위험)

#### 위험 1: 트랜스코더 진행 및 취소 상태 기계의 검증 공백
- **문제점**: `confirmAV1Transcoding()` 내부의 비동기 `AVAssetExportSession` 구동, 진행률(`av1TranscodingProgress`) 업데이트, 진행 문자열 변화, 그리고 트랜스코드 도중 취소(`cancelAV1TranscodingActive()`)에 따른 임시 파일 제거 로직이 테스트 코드에서 전혀 실행되지 않습니다.
- **영향**: 변환 상태나 취소 과정에서 메인 액터 격리 문제(data race)나 에러 핸들링 크래시가 있어도 모든 유닛 테스트는 100% 성공(Pass)을 보입니다.

#### 위험 2: UI 및 스냅샷 테스트에서 팝업 레이아웃 누락
- **문제점**: 시뮬레이터 수동/자동 스냅샷 빌드 및 UI 테스트 구동 시 `AISS_PRELOAD_LOCAL_FIXTURE="1"`이 적용되어 있으면 AV1 비디오 로드 시에도 프롬프트 팝업 UI(`AV1TranscodingPromptPopupView`)가 렌더링되지 않습니다.
- **영향**: 팝업 내 텍스트 정렬, 버튼 동작, 진행률 모달 등의 UI 결함을 스냅샷 검증이나 UI 테스트로 미리 감지할 수 없습니다.

#### 위험 3: AVAssetExportSession 프리셋 호환성 실패 은폐
- **문제점**: 테스트가 AV1 파일의 직접 HEVC 하드웨어 변환 적합성을 검사하지 않으므로, 기기의 실제 칩셋 환경이나 특정 디바이스 한계로 인해 `makeAV1HEVCExportSession`에서 호환 프리셋을 찾지 못해 실패하는 런타임 에러를 사전에 모니터링할 수 없습니다.

---

## defer:
- **개선안 1 (테스트 전용 스킵 제어)**: `Self.isRunningTests()` 감지에만 의존하지 말고, 테스트용 Mock Configuration 또는 주입 가능한 `skipAV1Prompt` 프로퍼티 설정을 통해 특정 유닛 테스트 내에서는 프롬프트 노출 및 export 세션의 껍데기(Mock) 검증이 명시적으로 실행되도록 변경해야 합니다.
- **개선안 2 (Transcoder Test Seam 모킹)**: `AVAssetExportSession` 동작을 가상 환경에서 Mocking할 수 있는 `AV1TranscoderSeam` 프로토콜을 분리하여, 테스트 시 실제 비디오를 인코딩하지 않고도 상태 기계의 흐름(waiting -> exporting -> completed/failed)과 취소 상태 연동성을 엄밀히 검증할 수 있는 통합 테스트 작성을 유도해야 합니다.

## 덱스 확인 포인트:
- `AISS_PRELOAD_LOCAL_FIXTURE` 환경 변수가 단순히 로컬 픽스처 프리로딩 목적을 넘어 AV1 팝업 강제 바이패스에 공용으로 사용되고 있어, 해당 환경 변수가 활성화되었을 때도 트랜스코드 UI 컴포넌트들을 수동 스냅샷 테스트용 Seam으로 어떻게 드러낼 것인지 덱스의 조율이 필요합니다.
