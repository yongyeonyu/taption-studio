DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: Whisper C03 window strategy QA slice
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론: Window strategy(`whole_file`, `window_180s`, `window_600s`, `adaptive_window`) 선택에 따른 모바일 환경의 OOM(Jetsam), UI 반응성 데드락, 경계 절단(context loss)에 대한 심각한 거짓 확신(False Confidence) 위험을 분석하고, 이를 차단하기 위한 3분 시뮬레이션 로그 필드 및 기기 증거 요건을 기획했습니다.

findings:
1. whole_file 전략
  - **위험**: 180초 이상의 오디오를 통째로 WhisperKit에 전사 요청하여 최종 완료 전까지 UI progress가 0%에 머물며 앱 먹통(Responsiveness Drop)을 유발함. 또한 메모리 피크(Memory Peak)가 비례 누적되어 iOS Jetsam 킬 위기가 오나, 호스트 자원을 공유하는 시뮬레이터 XCTest 환경에서는 "가볍게 통과(False Confidence)"함.
  - **증거 요건**: transcription RTF(Real Time Factor) 메트릭 및 메모리 할당량 변화.

2. window_180s 전략
  - **위험**: 윈도우 경계(3분 지점) 전후에서 발화되던 어절이 윈도우 스플릿에 의해 중간에 잘리는 Boundary Truncation / Context Loss 위험. 단순 자막 개수 통과 검증 시에는 텍스트 소실을 감지하지 못해 합격 오진을 만듦.
  - **증거 요건**: 윈도우 연결점(180s 부근) 자막 단어의 Ground Truth 일치율.

3. window_600s 전략
  - **위험**: 모바일 baseline 180s 제한을 초과하는 10분 단위 통전사. Low/Medium 기기에서는 실기기 메모리 고갈로 무조건 Jetsam 크래시가 나지만, macOS 시뮬레이터에서는 자원이 넉넉하여 에러 없이 성공으로 기록됨.
  - **증거 요건**: dirty memory peak bytes 실기기 모니터링 로그 및 Jetsam 재현성 검증.

4. adaptive_window 전략
  - **위험**: VAD(음성구간감지) 결과에 따라 윈도우 크기를 동적으로 최적화하려 하나, VAD 감지 에러(노이즈, 묵음판정 등)로 인해 윈도우가 너무 짧게(예: 1~2초) 쪼개질 경우 GPU/CPU 스레드 스위칭 Churn이 일어나고, 너무 길어지면 OOM 크래시로 빠짐. 경계면 어절 절단으로 인한 Whisper Context 누락 가능성 존재.
  - **증거 요건**: VAD 오프셋 경계 분할 지점의 overlap buffer 유지량 및 윈도우 분할 변위 로그.

defer:
- VAD 침묵 감지 로직의 dynamic overlap buffer parameter 및 context cache state 복구 연동 검증은 덱스의 adaptive_window 실제 draft 구현 단계로 이관하여 보류합니다.

덱스 확인 포인트:
- 3분(180초) 실제 영상 시뮬레이션 시 `AutomationLogger` 및 JSONL에서 반드시 확인하고 검증해야 할 핵심 로그 필드:
  - `window_sec` / `window_sequence` / `window_start` / `window_end` (전략별 윈도우 크기 및 분할 변위의 동적 검증)
  - `is_final` (스트림 최종 종료 플래그)
  - `stable_publish_interval_sec` (진행 갱신 주기 확보로 UI 데드락 차단)
  - `audio_preprocessing_mode` (C02 전처리 적용 여부 연계)
  - `stable_row_count` (최종 복구 모델 정합성)
  - `memory_bytes_peak` (Jetsam 예방을 위한 dirty memory limit 모니터링)
