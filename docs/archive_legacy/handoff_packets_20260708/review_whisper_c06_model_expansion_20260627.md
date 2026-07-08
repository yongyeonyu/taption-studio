DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: Whisper C06 model expansion QA slice
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
결론: Whisper STT 모델 확장(`Medium`, `Large` 신규 모델 활성화) 전, 개발 머신의 사전 다운로드 캐시 오진, 대용량 모델 로드 시의 기기별 ANE 실패 및 CPU Fallback, 불완전 다운로드로 인한 크래시에 대한 거짓 확신(False Confidence) 위험을 분석하고, 3분 시뮬레이션 및 Checksum 검증 필드를 기획했습니다.

findings:
1. False-Confidence Risks
  - **Pre-downloaded Local Cache Trap**: 개발 PC 시뮬레이터에서는 이미 HuggingFace 레포의 모델(Medium/Large)이 로컬 홈 캐시에 저장되어 있어, 인터넷 차단 상황이나 Checksum Manifest 비교 로직이 망가졌음에도 캐시에서 직접 불러와 "성공"으로 검증을 우회 오진(False Confidence)함. (해결책: 테스트 전에 sandbox download 디렉토리를 물리적으로 강제 제거하고 dynamic check해야 함.)
  - **Memory-triggered ANE Fallback Trap**: Medium(~760MB) 및 Large(~1.5GB) 모델은 디바이스 RAM 용량 임계치에 다다르면 CoreML이 ANE(Neural Engine) 칩셋 가속 할당에 실패하여 CPU Fallback으로 조용히 후퇴(Silent Fallback)함. 시뮬레이터에서는 넉넉한 RAM과 CPU로 정상 속도로 통과되나, 실기기(특히 low/medium tier)에서는 RTF가 2.0배 이상 지연되어 배터리 광탈 및 발열 셧다운을 유발함. (해결책: `acceleration` 로그 필드가 `core_ml`인지 explicitly 검증해야 함.)
  - **Partial Download Corruption Trap**: 다운로드 도중 패킷 유실로 인해 `.mlmodelc` 디렉토리 내 일부 가중치(weights) 파일이 유실/오염되었음에도 단순 `directoryExists` 체크로 통과시킬 경우, WhisperKit 로드 시점(`makeWhisperKit`)에서 즉각 EXC_BAD_ACCESS 메모리 크래시가 유발됨.

2. 필요한 Manifest/Checksum/Download Proof Fields
  - `model_id` (Medium/Large 규격 판별)
  - `downloads_executable_code` (심사 거부 방어용 항상 false 검증)
  - `checksum_algorithm` (`sha256-directory-v1` 고정)
  - `checksum` (실제 로컬 설치 디렉토리 해시 서명)
  - `gate_state` (`blocked_until_small_proof` / `blocked_until_manifest_proof`)
  - `download_retry_count` / `download_duration_sec`
  - `resolved_local_url` (App Sandbox applicationSupport 하위 경로 안착 증명)

3. Same 3-minute HeyDealer Clip에서의 테스트/로그 검토 요건
  - **Fresh Sandbox Recovery**: 다운로드 실행 전 sandbox model 폴더를 강제 청소하고 `whisper_menu_model_download_started`와 `download_pass == 1`을 통과하는지 확인.
  - **Checksum Flakiness Guard**: 인위적으로 손상되거나 빈 해시 체크섬을 manifests에 주입하여 로드 요청 시, `markInstalled` 상태가 `.failed`로 전이되고 `WhisperKitRecognitionRuntimeError.unsupportedModel`을 명확하게 던지는지 확인.
  - **ANE Clamping Bench**: 3분 비디오 전사 중 로그에 찍히는 `acceleration == .coreML` 여부와 `real_time_factor <= 0.5` 임계를 실기기 테스트 로그 프로파일과 대조 검사.

defer:
- dynamic manifest CDN 배포망 구축 및 네트워크 오프라인 상태에서의 복구 스파이크 검증은 덱스의 Medium 모델 실제 catalog switch 구현 시점으로 이관하여 보류합니다.

덱스 확인 포인트:
- Medium/Large 모델 활성화 테스트 실행 시 `AutomationLogger`에서 `acceleration == "core_ml"`이 아닐 경우 테스트를 강제 failure 시켜 CPU Fallback 상태가 조용히 넘어가지 않도록 Assert를 강결합해두어야 합니다.
