DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: Whisper C05 high-tier ensemble QA slice
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
결론: Whisper STT의 고사양 앙상블 모드(`STT1 + STT2 + VAD` 교차 어셈블리) 구현 전 발생할 수 있는 메모리 고갈(Jetsam) 크래시, 배터리/발열 스로틀링 시의 지연, 자막 싱크 지터 오진과 관련된 거짓 확신(False Confidence) 위험을 진단하고, 이를 방어하기 위한 최소 Proof Fields 및 3분 시뮬레이션 테스트 검증 요건을 확립했습니다.

findings:
1. False-Confidence Risks
  - **Dual-Model Concurrent OOM Trap**: 시뮬레이터 환경(macOS 호스트 메모리 공유)에서는 `STT1(Small)`과 `STT2(Medium/Large)`의 CoreML 모델을 동시 로드해도 크래시가 나지 않아 "성공"으로 오판됨. 그러나 실제 RAM이 4GB/6GB인 iPad/iPhone 기기에서는 두 모델 동시 로드 시점의 peak memory 부족으로 iOS Jetsam 킬이 즉각 발생함. (해결책: 순차적 로드-언로드 수명주기인 `staggered_execution`이 강제되는지 검증하고 메모리 피크를 감시해야 함.)
  - **Thermal/Battery Throttling Trap**: 전원이 연결되고 쿨링이 잘 되는 개발 PC에서는 배터리 저하(`30%` 이하) 및 Serious/Critical 온도 상승 시 발생하는 ANE 클럭 스로틀링에 의한 전사 지연이 재현되지 않아 "속도 적격"으로 오판됨. (해결책: mock thermal state를 주입하여 임계치 돌입 시 STT2 연산이 즉시 안전 취소(`cancelled`)되는지 가드 테스트가 선행되어야 함.)
  - **VAD Alignment Sync Jitter**: VAD의 시간 오프셋 경계(`VAD.json`)와 STT1/STT2 단어 타임스탬프 병합 시, 미세 정렬 오차로 인해 재생 시 자막 싱크가 미세하게 어긋나는 정렬 결함이 발생할 수 있음. 텍스트 파일(srt)은 정상 생성되므로 단순 빌드 합격으로는 탐지하기 불가능함.

2. 최소 Proof Fields
  - `ensemble_enabled` (앙상블 작동 여부)
  - `stt1_model_id` / `stt2_model_id` (사용된 듀얼 모델 정보)
  - `battery_level_at_start` / `thermal_state_at_start` (시작 시 디바이스 상태)
  - `staggered_execution` (동시 로드 방지 순차 실행 여부, Boolean)
  - `memory_bytes_peak_stt1` / `memory_bytes_peak_stt2` (각 단계 메모리 피크)
  - `stt1_elapsed_sec` / `stt2_elapsed_sec` / `vad_elapsed_sec` (파이프라인 단계별 시간)
  - `assembly_error` (결합 실패 시 디버깅 코드)

3. 3분 HeyDealer Clip에서의 테스트/로그 검토 요건
  - **Staggered Lifecycle Timeline**: 로그 타임라인에서 `stt1_transcription_completed` 기록 이후에만 `stt2_model_loaded`가 실행되는 순서의 엄격성 검증.
  - **Assembly Artifact Verification**: 로컬 샌드박스 내부 디렉터리에 `STT1.srt`, `STT2.srt`, `VAD.json`, `final_assembled.srt`, `ensemble_manifest.json` 파일이 유실 없이 정상 크기로 쓰였는지 확인.
  - **Thermal Boundary Defense**: 임의의 `.critical` thermal mock 신호 전송 시, 앙상블이 즉각 멈추고 기존 단일 모델 전사본 자막(`unchanged`)을 반환하는 안전 롤백 게이트 테스트 실행.

defer:
- VAD 침묵 판단과 STT1/STT2 타임스탬프 지오메트리를 보정하는 Ensemble Assembler 알고리즘의 미세 싱크 보정(Sync Alignment) 자동 테스트는 앙상블 실제 결합 구현 단계로 이관하여 보류합니다.

덱스 확인 포인트:
- 3분 클립 실행 시 `AutomationLogger`에서 `staggered_execution == true` 상태와 `memory_bytes_peak_stt2`를 실시간 검사하여 듀얼 모델 동시 적재 오버헤드가 발생하지 않는지 감시해야 합니다.
