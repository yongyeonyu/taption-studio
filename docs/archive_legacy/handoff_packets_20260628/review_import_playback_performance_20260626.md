# DEX_REVIEW_READY

## 역할
유진 (Editor workflow / Interaction clarity)

## 범위
import and playback performance risk audit

## 읽은 파일
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [docs/project_reference/CODEMAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/CODEMAP.md)

## 결론
파일 열기(임포트), 앨범(사진 라이브러리) 열기, 그리고 비디오 재생 시작 경로에서 발생할 수 있는 잠재적 런타임 성능 병목과 지연 원인을 규명했습니다. 이를 바탕으로 구현 세부 코드가 아닌 **정량적인 성능 검증 계획(Proof Plan)**을 수립하여 위험 요소가 완전히 해소되었음을 입증할 수 있도록 지원합니다.

---

## findings

### 1. 경로별 지연 원인 및 점검 포인트 (Bottleneck Diagnosis)
* **파일 열기 경로 (File Import Path)**:
  * **원인**: `loadVideoDirectlyIfAllowed`에서 AV1 코덱 감지를 위해 비동기 Task(`detectAV1Codec`)를 띄웁니다. 이 과정에서 `AVURLAsset`의 Tracks 및 FormatDescriptions를 비동기 로딩(`track.load(.formatDescriptions)`)하는 동안 유저 인터페이스가 대기 상태에 직면합니다.
  * **원인 2**: `startMetadataLoad`에서 메타데이터를 로딩할 때 `VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds` 만큼 강제 지연(`Task.sleep`)이 적용됩니다. 지연 파라미터가 비정상적으로 높게 세팅될 경우 열기 반응성이 직접적으로 퇴행합니다.
  * **점검 포인트**: 메타데이터 로드 지연 상수(Nanoseconds) 설정 값 점검, AV1 감지 시 `options` 로드 최적화 여부.
* **앨범 열기 경로 (Photos Album Open Path)**:
  * **원인**: 앨범 비디오 리졸브(`openPhotoLibraryVideoDirectlyIfAllowed`) 시 iCloud에 저장된 원본 에셋의 동기화가 미완료되었을 경우, `AVAsset` 생성 및 파형 로드(`scheduleWaveformLoad`)가 백그라운드 다운로드 대기로 인해 무기한 중단(Stall)될 수 있습니다.
  * **점검 포인트**: iCloud 동기화 비디오 로드 시의 타임아웃 예외 처리, 비디오 로딩 스피너 및 에러 메시지 노출 시점.
* **재생 시작 경로 (Playback Start Path)**:
  * **원인**: `seek(toFrame:exact:clearsSelection:)` 시 `exact = true` 옵션이 주어지면, AVPlayer가 가장 가까운 I-Frame 디코딩에 머무르지 않고 정확한 프레임 픽셀을 복원하기 위해 무거운 소프트웨어/하드웨어 디코딩 연산을 강제하므로 재생 첫 프레임 렌더링에 심각한 지터(Hitch)가 발생합니다.
  * **원인 2**: 재생 개시 시점(`setPlaybackActive(true)`)에 `playbackPerformanceMonitor` 수집 및 `logPlaybackPerformanceEvent` 로깅 오버헤드가 발생하여 메인 스레드 프레임 틱을 일시 점유합니다.
  * **점검 포인트**: 스크럽 드래그 중에는 tolerance를 무조건 넓게 열어두고(Exact seek 배제), 드래그 릴리즈 시에만 Exact seek를 수행하는 Coalescing 메커니즘의 정상 작동 여부.

---

## Proof Plan (성능 검증 계획)

### 1단계: 임포트 타임라인 트레이스 검증 (Import Latency Proof)
* **목표**: 비디오 파일 선택부터 타임라인 로드 및 메타데이터 반영이 끝날 때까지의 총 소요 시간을 측정하여 `1.2초` 이하로 보장합니다.
* **검증 방법**:
  * 테스트 기기에서 미디어 임포트 동작을 실행하고, 콘솔에 출력되는 아래 두 로그의 타임스탬프 차이를 기록합니다.
  * 시작 지점: `logAutomation("file_open_completed")`
  * 완료 지점: `logAutomation("media_codec_route_diagnostic")`

### 2단계: 드래그-재생 전환 지터 프로파일링 (Seek & Playback Performance Proof)
* **목표**: 자막 경계 조정(스크럽) 후 재생 버튼을 누르는 순간의 프레임 드랍(Hitch)이 `0회`이고, CPU p95 <= 65% 한계를 사수하는지 검증합니다.
* **검증 방법**:
  * Xcode Instruments (Animation hitches & Time Profiler)를 실기기 iPad에 연결합니다.
  * 자막 트랙에서 10회 고속 스크럽 제스처를 취한 직후 Play 버튼을 입력하여 재생을 시작합니다.
  * Instruments 타임라인 상에서 `AVPlayer` seek 오퍼레이션 소요 시간 및 `swiftui_playback_publish_budget` 로그에 기록된 SwiftUI Publish Count가 1초 이내에 0으로 복귀하는지 모니터링합니다.

### 3단계: iCloud 비디오 예외 복구 검증 (iCloud Recovery Verification)
* **목표**: 오프라인 또는 iCloud 동기화 대기 중인 사진 앨범 에셋 오픈 시 런타임 Crash가 발생하지 않고, 사용자에게 정합성 메시지를 정상 표시하는지 확인합니다.
* **검증 방법**:
  * 네트워크 연결을 3G 수준으로 제한하거나 끊은 상태에서, 기기 로컬에 저장되지 않은 Photos 에셋을 선택하여 로드합니다.
  * `photo_video_load_failed` 로깅이 적절히 유도되며 스피너가 무한 루프 돌지 않는지 검증합니다.
