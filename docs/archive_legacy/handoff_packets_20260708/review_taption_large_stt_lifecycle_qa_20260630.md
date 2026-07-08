DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 실제 iPad Large STT 재현 로그 필드 / 모델 재다운로드 원인 가설 / Medium 모델 활성화 게이트 검토

## 1. 좁은 작업 범위
- **목표**: 실제 iPad 환경에서 Large STT 동작 검증 및 재현 시 관측해야 할 핵심 로그 필드 정의, 모델 재다운로드 현상 발생 원인 진단, 그리고 Medium 모델 활성화 경로(gate/path) 제한 분석을 수행합니다.
- **분석 파일**:
  - [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
  - [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
  - [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)

## 3. 결론
- **판단**: **수정채택 (Adopt with modifications)**
- **재다운로드 원인**: 현재 설치 여부를 확인하는 `isCompleteWhisperMenuModelDirectory` 검증기가 `MelSpectrogram.mlmodelc` 하나의 파일 존재유무만 체크하기 때문입니다. 다운로드 중단 또는 파일 깨짐으로 `TextDecoder` 등 실제 실행에 필요한 코어 파일들이 빠져 있어도 설치된 것으로 보고되고, 이후 로드 단계에서 에러가 발생해 모델 폴더를 통째로 지우고 재다운로드하는 루프가 반복됩니다.
- **Medium 게이트 한계**: Medium 모델은 카탈로그 정책상 런타임 다운로드 지원이 차단(`isRuntimeDownloadSupported = false`)되어 있으며, 이를 해제하기 위해 요구되는 manifest 제어 구조 및 `downloadProof` 체크 구조가 현재 앱 런타임에는 구현되어 있지 않고 단위 테스트 내에만 시뮬레이션 형태로 갇혀 있습니다.

## 4. findings

### 4.1 실제 iPad Large STT 재현 시 확인해야 할 로그 필드
Large STT 준비 및 다운로드 실패 원인을 물리 장비 로그(`.jsonl` 혹은 iCloud 로그)에서 필터링하고 추적하기 위한 핵심 이벤트 명세는 다음과 같습니다:

1. **`whisper_menu_model_prepare_started`** (모델 로드 시작 시점 계측)
   - 주요 필드: `model_id` (예: `"large_multilingual"`), `model_folder`, `trigger` (예: `"model_selected"`, `"editor_ready"`), `status`
2. **`whisper_menu_model_download_completed`** (성공 시 캐시 히트 확인)
   - 주요 필드: `model_id`, `model_folder`, `checksum`, `whisperkit_prepare_elapsed_sec` (준비 소요 시간), `whisperkit_cache_hit` (캐시 정상 재사용 여부)
3. **`whisper_menu_model_download_failed`** (다운로드 및 코어 엔진 로드 실패 검출)
   - 주요 필드: `model_id`, `runtime_variant`, `error` (실패 원인 스택), `status`
4. **`whisper_menu_model_download_cancelled`** (네트워크 차단 또는 사용자 이탈 검출)
   - 주요 필드: `model_id`, `status`

### 4.2 모델 재다운로드(Redownload) 현상의 구체적 기술 원인 후보
1. **설치 완료 검증 필터의 사각지대 (Completeness Filter Gap)**:
   - `ContentViewModel+WhisperProgressiveRecognition.swift` 의 `isCompleteWhisperMenuModelDirectory`는 아래와 같이 구현되어 있습니다:
     ```swift
     private static func isCompleteWhisperMenuModelDirectory(_ modelURL: URL, fileManager: FileManager) -> Bool {
         guard fileManager.fileExists(atPath: modelURL.path) else { return false }
         let requiredArtifactURL = modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
         return fileManager.fileExists(atPath: requiredArtifactURL.path)
     }
     ```
   - WhisperKit 모델은 `MelSpectrogram.mlmodelc` 외에도 `AudioEncoder.mlmodelc`, `TextDecoder.mlmodelc`, `vocab.json` 등 다수의 모델 아티팩트로 구성됩니다.
   - 네트워크 오류 등으로 MelSpectrogram만 써지고 나머지가 안 써진 상태에서 중단되었을 경우, 다음 앱 구동 시 "이미 완벽히 설치됨"으로 오인해 다운로드를 패스합니다. 그러나 실제 로딩 시 CoreML 모델 유효성 예외(`WhisperKit.download` 내부 또는 `load` 시점)를 던지고 실패로 끝납니다. 이 실패 핸들러가 발생하면 로컬 폴더를 삭제하고 다시 다운로드 과정을 밟아 무한 재다운로드 루프에 빠집니다.
2. **`WhisperRecognitionModelStore` 인스턴스 휘발성**:
   - 다운로드 완료 레코드 상태를 추적하는 `records` 사전 구조가 파일 디바이스가 아닌 순수 인메모리 `actor` 멤버 사전에 보관됩니다. 
   - 앱이 콜드 부팅될 때마다 디스크 상에서 폴더 체크(`installedWhisperMenuModelURL`)를 복구하는데, 위 1번 사각지대와 결합할 경우 불완전한 상태의 폴더를 복구하여 오류의 순환 고리를 만듭니다.

### 4.3 Medium Gate/Path 확인 포인트
- `WhisperRecognitionModelCatalog` 에서 `mediumMultilingual` ID에 대해 하드코딩된 값은 다음과 같습니다:
  - `gate: .blockedUntilManifestProof`
  - `isRuntimeDownloadSupported: false`
- `WhisperRecognitionModelExpansionGate.decision(for:manifest:...)` 에 의해, manifest 정보가 없는 경우 무조건 `medium_manifest_missing` 혹은 `medium_download_proof_missing` 사유로 블록 상태를 반환합니다.
- 현재 앱 내에는 원격 Taption 통제 하의 `WhisperRecognitionModelManifest` JSON 데이터를 로드하거나 파싱하여 `decision` 매개변수로 공급해 주는 인프라가 작성되어 있지 않으며, 오직 `WhisperRecognitionSkeletonTests.swift` 유닛 테스트 코드 내부에서 Mock Manifest 인스턴스를 조립하여 테스트하는 수준에 머물러 있습니다. 
- 결론적으로, Medium 모델은 Manifest 원격 구성 파이프라인이 구현되기 전까지는 UI 단에서 다운로드 및 선택 시도가 하드코딩 차단됩니다.

## 5. Defer (보류 사항)
- Large STT를 런타임에 다운로드한 후, 기기 메모리나 발열 등 디바이스 상태 프로필과 대조하여 성능 제한을 적용하는 `large.memoryThermalBenchmark` 실측 지표 수집 기능은 향후 기기 테스트가 완전히 끝난 뒤로 보류합니다.

## 6. 덱스 확인 포인트
- `isCompleteWhisperMenuModelDirectory` 검사 메서드에서 `MelSpectrogram.mlmodelc` 단일 파일 외에 실제 WhisperKit 작동에 필수적인 `TextDecoder.mlmodelc` 및 `vocab.json` 경로까지 동시 검증하는 구조로 보안 가드를 보완하는 방안을 고려하십시오.
- 네트워크가 빈번히 끊길 수 있는 모바일 환경을 고려하여 다운로드 중 에러 발생 시 부분 다운로드 디렉토리를 깨끗하게 와이프아웃해 주는 `cleanupWhisperMenuPartialDownload` 라이프사이클의 정확한 도달 시점을 다시 한 번 확보해 주시기 바랍니다.
