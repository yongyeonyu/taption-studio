DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: AV1 software codec release gate audit
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
- [AV1HEVCTranscodeConfigurations.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodeConfigurations.swift)
- [AV1HEVCAVFoundationExportSupport.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCAVFoundationExportSupport.swift)
- [AV1VLCVideoOnlyHEVCTranscoder.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift)
- [AV1ImageGeneratorHEVCTranscoder.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1ImageGeneratorHEVCTranscoder.swift)
- [AV1ReaderWriterHEVCTranscoder.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1ReaderWriterHEVCTranscoder.swift)
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [docs/project_reference/COMPATIBLE_DEVICES.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/COMPATIBLE_DEVICES.md)
- [DeviceResourceManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift)

결론:
현재 Taption의 AV1 처리 모델은 Native AVPlayer 직접 재생이 아닌, AV1 포맷 감지 후 H.265(HEVC) 호환 파일로 변환하여 로드하는 방식입니다. 이를 구동하는 5단계 Fallback 체인(`avFoundationDirect` -> `avFoundationComposition` -> `assetReaderWriter` -> `imageGenerator` -> `vlcFrameStream`)의 설계상 병목과 아키텍처적 위험 요소를 규명하고, `optimize.md` 상의 AV1/소프트웨어 코덱 레인(Lane) 요구사항을 완결짓기 위한 최소 기능 검증 단위(Narrowest Implementation/Proof Slice)를 수립했습니다.

findings:
### 1. App Store 심사 및 라이선스 게이트 (VLC License & Binary Size)
- **LGPL 규정 및 아카이빙 이슈**: `libVLC`를 바인딩하는 `CLibVLC` 모듈은 LGPL v2.1+의 동적 링크 규칙을 준수하기 위해 dynamic framework 형태로 포함되어야 하나, 이는 앱 번들 크기를 최소 20~30MB 이상 증대시킵니다.
- **심사 거절 가능성**: 비표준 외부 바이너리 및 코덱 디코더 탑재 시 App Store Review 가이드라인(보안 정책 및 비공개 API 위반 오탐)에 의해 거절 위험이 존재하므로, VLC 모듈을 사용하되 컴파일러 지시자(`#if CAN_USE_VLC`) 등으로 격리하여 App Store 배포 빌드 시 VLC 경로를 안전하게 차단/우회할 수 있는 게이트가 마련되어야 합니다.

### 2. 하드웨어 가속 여부에 따른 지능형 라우팅 (Route Table Extensibility)
- **비효율적인 일렬 순차Fallback**: 현재는 최신 기기(M3/M4 등 AV1 하드웨어 디코더 탑재)와 구형 기기를 막론하고 무조건 `avFoundationDirect`부터 순차적으로 실패해 내려갑니다.
- **라우트 테이블 분리**: 기기의 칩셋 사양(`DeviceResourceManager` 기반) 및 AVFoundation 자체의 AV1 지원 가용성을 쿼리하여, 하드웨어 디코더가 미지원되는 경우 direct/composition Export 단계를 건너뛰고 소프트웨어 기반 리더/라이터(`assetReaderWriter`) 혹은 VLC 스트림으로 즉시 직접 진입하는 가변형 라우트 테이블(e.g., `MediaCodecRouteTable`) 도입이 요구됩니다.

### 3. 실기기 발열 및 스로틀링 억제 (Thermal/Performance Control)
- **디코딩 제동 장치 부재**: `AV1VLCVideoOnlyHEVCTranscoder` 및 `AV1ImageGeneratorHEVCTranscoder` 루프는 프레임 단위 쓰기 작업을 수행할 때 쓰기 입력 큐 상태(`isReadyForMoreMediaData`)만 볼 뿐, 하드웨어의 물리적 써멀 상태를 반영하지 않습니다.
- **써멀 모니터링 가교**: `DeviceResourceManager`를 통해 디바이스 써멀이 `.serious` 또는 `.critical` 단계로 상승하면 트랜스코더 루프 내의 `Task.sleep` 대기 시간을 2ms에서 20ms 이상으로 확대(Throttle)하거나 일시정지 시킬 수 있는 써멀 틱 제어 장치를 각 루프의 `throwIfCancelled()` 인접 구간에 연동해야 합니다.

### 4. 취소 및 중단 복구 계약의 안전성 (Cancellation/Leak Proof)
- **불완전한 cancellation**: `ContentViewModel.cancelAV1TranscodingActive()`가 동작할 때 서비스 레벨의 `cancel()`은 `AVAssetExportSession`만 cancel을 요청하며, C레벨 VLC 스레드나 백그라운드 태스크에서 비동기로 돌고 있는 개별 트랜스코더 루프는 즉각 중단되지 못하고 잔여 프레임 처리를 완료하기까지 오버헤드가 누적되거나 임시 출력 파일 디스크 찌꺼기를 남길 여지가 큽니다.
- **가비지 정리 보장**: Task cancel 발생 시 `activeOutputURL` 및 VLC 인스턴스 해제(`libvlc_release`), 픽셀 버퍼 풀의 `clearDecodePool()` 등이 lock 상태에서 경합(Race Condition) 없이 확실히 해제되는지에 대한 실기기 누수 진단 시나리오 검증이 필요합니다.

defer:
### 구체적인 차기 검증/구현 슬라이스 (Narrowest Next Action Items)
1. **[NEW] `CodecTranscodingRegistry` 구축 (Extensibility)**
   - `ios/Taption/Core/Codecs/` (미생성 디렉터리)에 라우터 테이블 명세를 구현하고, `AV1TranscodeStrategy` 선택을 기기 프로필(`DevicePerformanceTier`)과 연계.
2. **써멀 연동형 프레임 지연 스케줄러 설계 (Thermal)**
   - `throwIfCancelled()` 내부에 `ProcessInfo.processInfo.thermalState` 모니터링을 동반하도록 개선.
3. **cancellation & Quiescence 통합 테스트 시나리오 작성 (Cancellation)**
   - `BetaDeviceTestRunner.swift`에 `testAV1TranscodingCancellationOnProgress` 시나리오를 구성하여 25%, 50%, 75% 진척도 시점 취소 시의 메모리 덤프 검증.
4. **App Store 제출용 가벼운 릴리즈 스키마 (App Store Risk)**
   - 빌드 환경설정 파라미터(`USE_VLC_FALLBACK`)를 분리해 dynamic library 링크를 완전히 배제하는 빌드 세팅 정리.

덱스 확인 포인트:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift#L99) 내 `cancel()`이 단순 ExportSession만을 취소하고 있으므로, 하위 비동기 트랜스코더들과의 라이프사이클 캔슬 토큰 연동이 아키텍처 상 추가되어야 하는 점.
- [AV1VLCVideoOnlyHEVCTranscoder.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift#L208)에서 프레임이 아예 생산되지 않을 때 12초 타임아웃을 강제하고 있으나 구형 단말의 써멀 상태에 맞춰 이 임계값을 유연하게 가변화할 수 있어야 한다는 점.
