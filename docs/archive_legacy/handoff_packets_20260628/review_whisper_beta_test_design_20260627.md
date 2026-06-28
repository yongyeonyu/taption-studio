DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: STT beta-device action proof design
읽은 파일:
- [ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
실기기 자동화 테스트(Beta-device Test Plan) 시, 네트워크 타임아웃 위험 없이 **Whisper STT 제어 라이프사이클(선택/다운로드-취소/삭제/인식 시작-정지)을 E2E 검증하기 위한 모의(Simulation) 테스트 시퀀스**와 **합동 증거 증명 로그 필드(evidence fields)**를 정의했습니다.

findings:
1. **베타 기기 테스트 시 Whisper ASR E2E 검증 전략**
   - **실 다운로드 바이패스 가드**: 네트워크 대역폭 제한 및 다운로드 지연으로 인한 테스트 타임아웃을 막기 위해, 테스트 환경(`isBetaTest == true`) 감지 시 실제 외부 CDN 연결 대신 로컬 테스트 번들에 내장된 1MB 미만 Tiny-mockup Whisper 모델 리소스를 즉각 할당하여 가동하는 Mock-wiring이 필요합니다.
   - **E2E 흐름 점검**: `ContentViewModel` 액션을 통해 `selectModel` -> `downloadSelectedModel` -> `cancel` -> `downloadSelectedModel` (완료) -> `startWhisperRecognition` (임포트 영상 대상) -> `stop` 까지의 전체 라이프사이클 스텝을 기기상에서 자동 수행하도록 시나리오를 고정합니다.

2. **합동 증거 증명 로그 필드 (Evidence Fields) 설계**
   - 테스트 성공 여부를 머신러닝/자동화 파이프라인에서 수집 및 증명하기 위해, 자동화 로그(`latest.jsonl`)에 반드시 명시해야 할 필수 필드를 정의했습니다.
   - **필수 로깅 스키마**:
     - `whisper_model_action`: `action_type` (select/download/cancel/delete), `model_id`, `status` (success/failed)
     - `whisper_recognition_started`: `model_id`, `media_duration_sec`, `worker_count`
     - `whisper_recognition_completed`: `output_segment_count`, `duration_elapsed_ms`, `recognized_source`
     - `whisper_disk_cleanup_verified`: `freed_bytes`, `remaining_files_in_cache`

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - 베타 테스트 실행 시 자동화 로그 파일에 위의 `whisper_model_action` 및 `whisper_recognition_completed` JSON 레코드를 key-value 포맷으로 고정 출력하는 로깅 인터페이스 보강.
- **Hold (보류)**:
  - 다운로드 속도를 모킹하기 위한 네트워크 대역폭 스로틀링 시뮬레이션(Slow Network Simulation) 테스트는 인프라 복잡도를 늘리므로 post-v1으로 보류(defer)합니다.

덱스 확인 포인트:
- **실제 다운로드 테스트 포함 여부**: TestFlight 내부 베타 테스팅 또는 staging 배포 파이프라인 최종 확인 시에는 1회 한정으로 mock-download가 아닌 200MB 분량의 실제 Small 모델을 전체 다운로드받아 Checksum까지 완벽히 검증하는 물리 다운로드 테스트 케이스(Full Integration Test)를 수동/반자동으로 남겨둘지 여부 조율 필요.
