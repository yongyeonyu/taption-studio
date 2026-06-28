DEX_REVIEW_READY
역할: 서린
범위: AV1 transcode test seam
읽은 파일:
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)

결론:
- `/Users/u_mo_c/Downloads/2026 Hyundai Kona N Line.mp4` 파일은 실제 `av1` 코덱으로 확인되었으며, 현행 Taption의 AV1->HEVC 변환 파이프라인(`confirmAV1Transcoding`)을 거쳐 H.265 비디오로 성공적으로 변환될 수 있는 대상입니다.
- 이 경로를 가깝게 검증할 수 있는 핵심 Test Seams(검증 접점)와 실기기 vs 시뮬레이터 제약 요소를 아래와 같이 도출했습니다.

---

## findings:

### 1. AV1 코덱 감지 및 로드 경로
- **유입 경로**: [ContentViewModel+MediaOpen.swift:L70](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift#L70)의 `detectAV1Codec(in:)`을 거쳐, AV1 감지 시 `av1TranscodingPrompt` 구조체가 활성화됩니다.
- **트랜스코드 트리거**: 사용자가 Confirm 탭 시 [ContentViewModel+AV1Transcoding.swift:L39](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift#L39)의 `confirmAV1Transcoding()`이 실행되며 `AVAssetExportSession`을 통해 변환 프로세스가 시작됩니다.

### 2. 핵심 Test Seams (검증 접점)

#### Seam 1: Codec Detection (코덱 감지 테스트 심)
- **목적**: 대상 비디오 에셋이 AV1 코덱으로 올바르게 인식되는지 단독 검증.
- **검증 방식**:
  ```swift
  let asset = AVURLAsset(url: URL(fileURLWithPath: "/Users/u_mo_c/Downloads/2026 Hyundai Kona N Line.mp4"))
  let isAV1 = await model.detectAV1Codec(in: asset)
  #expect(isAV1 == true)
  ```

#### Seam 2: Export Session Configuration (세션 생성 테스트 심)
- **목적**: 비디오의 크기, 프레임 레이트, preferredTransform 속성을 토대로 `AVAssetExportSession` 및 `AVMutableVideoComposition`이 에러 없이 인스턴스화되는지 검증.
- **검증 방식**: `makeAV1HEVCExportSession(for:outputDirectory:)`를 노출 또는 내부 분리하여, 프리셋 후보군 매칭 및 출력 타입 설정이 정상적으로 반환되는지 테스트.
  ```swift
  // target preset candidates vs compatible presets sanity check
  ```

#### Seam 3: End-to-End Transcode Loop (통합 변환 테스트 심)
- **목적**: 비동기 `AVAssetExportSession.export()`가 백그라운드 스레드에서 시작되어 진행률(`av1TranscodingProgress`)을 메인 갱신하며 최종 `.completed` 상태에 도달하고, 변환된 H.265 임시 파일이 디렉토리에 정상 생성되는지 검증.

---

## 3. 실기기 (Device) vs 시뮬레이터 (Simulator) 제약

### 하드웨어 디코더 가용성 및 디코딩 오버헤드
- **실기기 (Device)**:
  - Apple Silicon M3/A17 Pro 이상 칩셋을 탑재한 최신 기기는 AV1 하드웨어 디코더를 내장하고 있으나, 이전 칩셋 기기는 AV1 비디오를 내장 AVPlayer로 직접 렌더링하지 못합니다.
  - 하지만, `AVAssetExportSession`을 통한 트랜스코딩 시에는 iOS 시스템이 AV1 포맷 프레임을 디코딩한 뒤 HEVC 하드웨어 인코더를 활용하여 변환을 수행하므로, 디코딩 연산 오버헤드(소프트웨어 폴백 등) 외에는 변환 파이프라인 자체는 정상 작동합니다.
- **시뮬레이터 (Simulator)**:
  - 호스트 macOS 기기가 M-시리즈 Apple Silicon인 경우 호스트의 하드웨어 디코더/인코더에 접근하여 빠르게 동작하지만, Intel Mac 호스트 등인 경우 소프트웨어 디코딩으로 인한 성능 병목이 생길 수 있습니다.

### 인코딩 프리셋 및 샌드박스 파일 접근 제약
- **인코딩 프리셋 호환성**:
  - `AVAssetExportSession.exportPresets(compatibleWith:)`가 반환하는 가용 프리셋 리스트는 기기와 시뮬레이터(호스트 OS)에 따라 상이할 수 있습니다. 특히 `AVAssetExportPresetHEVCHighestQuality` 가용성 여부를 런타임에 확인해야 합니다.
- **보안 권한 제약**:
  - 시뮬레이터에서는 `/Users/u_mo_c/Downloads/...` 등의 외부 경로를 `AVURLAsset`으로 즉시 읽어들일 수 있으나, 실제 기기에서는 앱 샌드박스 외부 경로이므로 파일 앱을 통해 Document Picker나 Security-Scoped URL을 받아와 `startAccessingSecurityScopedResource()` 권한 취득을 해야만 변환이 가능합니다.

---

## defer:
- `/Users/u_mo_c/Downloads/2026 Hyundai Kona N Line.mp4` 에셋을 `Bundle`이나 로컬 테스트 템플릿용 `Fixture` 디렉토리에 복사하여, `ContentViewModelTests+Import.swift` 내에 독립적인 비동기 코덱 감지 및 트랜스코드 세션 설정 테스트 케이스를 구축하는 것을 권장합니다.

## 덱스 확인 포인트:
- `makeAV1HEVCExportSession` 내 `compatiblePresets` 후보 필터링 시 시뮬레이터와 실기기 간의 공통 지원 프리셋(`AVAssetExportPresetHEVC1920x1080` 혹은 `AVAssetExportPresetMediumQuality` 등)의 안전성(폴백 구조)이 정상적으로 동작하는지 덱스의 확인이 필요합니다.
