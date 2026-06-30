DEX_REVIEW_READY
역할: 서린
범위: Large STT iPad runtime logs/model lifecycle
읽은 파일:
- `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`
- `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift`
- `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`

결론:
Whisper STT 모델의 생명주기(다운로드/삭제/prewarm), 재다운로드 유발 조건, VAD 및 Progressive Window 로그 필드, 그리고 Medium 모델 Fallback 게이트의 핵심 로직 분석을 완료함.

findings:
1. **모델 재다운로드 루프 유발 조건**:
   - `ensureWhisperMenuModelDownloaded`는 `installedWhisperMenuModelURL`이 `nil`을 반환하면 즉시 모델 다운로드를 실행함.
   - `installedWhisperMenuModelURL`은 해당 모델 디렉토리에 **`MelSpectrogram.mlmodelc`** 디렉토리가 존재하는지 여부(`isCompleteWhisperMenuModelDirectory` 검사)를 기준으로 설치 상태를 판단함.
   - 따라서 다운로드 도중 강제 종료되거나 컴파일 에러로 인해 불완전한 폴더가 남은 경우, 또는 해당 컴파일 아티팩트가 훼손된 경우 디렉토리가 존재하더라도 매번 다운로드를 재시도하게 됨.
2. **실제 iPad Large STT 재현 시 모니터링해야 할 로그 필드**:
   - **`whisper_menu_model_download_completed`**: `checksum`, `whisperkit_prepare_elapsed_sec`, `whisperkit_cache_hit` 필드를 확인하여 컴파일 캐시 정상 작동 여부 판단.
   - **`whisper_menu_model_recognition_prepare_completed`**: `recognition_prepare_source` ("prewarm_task" vs "direct_prepare"), `recognition_prepare_wait_elapsed_sec` 필드를 확인하여 UI block 시간 분석.
   - **`whisper_menu_recognition_started`**: `worker_count`, `device_performance_tier`, `thermal_state`, `battery_level` 필드를 통해 기기 상태 확인.
   - **`whisper_progressive_review_snapshot`**: `runtime_audio_extraction_elapsed_sec` (VAD/전처리), `runtime_transcription_elapsed_sec` (추론 속도), `whisper_real_time_factor` 확인.
3. **Medium STT Gate 및 Fallback Path**:
   - `mediumMultilingual` 모델은 `isRuntimeDownloadSupported`가 `false`로 지정되어 있어 UI에서 일반적인 방법으로는 다운로드할 수 없음.
   - `WhisperRecognitionModelExpansionGate.decision(for: .mediumMultilingual)`에 따라, Taption이 통제하는 매니페스트(`WhisperRecognitionModelManifest`)와 해당 매니페스트를 통과한 다운로드 증적(`WhisperRecognitionModelDownloadProof`)이 로컬에 확보되어야만 다운로드 및 사용 권한이 해제됨.

defer:
- 오프라인 동작 보장을 위한 Storage Flag 추가 설정 및 iCloud 백업 대상 제외 설정(Application Support 보존).
- `mediumMultilingual` 사용을 위한 Manifest 파일 배포 인프라 및 로컬 검증 체계 구현.

덱스 확인 포인트:
- `isCompleteWhisperMenuModelDirectory` 검사 시 `MelSpectrogram.mlmodelc` 파일만 체크하고 있어, 다른 하위 모델 구성 요소의 손상을 온전히 감지하지 못하거나 불완전한 상태에서 다운로드를 루프 도는 문제에 대응하는 validation 강화 방안.
- `largeMultilingual` 모델의 경우 Small pipeline proof 완료 후 `isExpansionEligible`은 활성화되나 `isDownloadEnabled`가 `false`로 지정되어 런타임 다운로드가 유예(`deferred`)되는 흐름에 대한 UI 가이드라인 조율.
