DEX_REVIEW_READY
역할: 한결
범위: Taption STT P0 VAD-on fixed STT2 implementation gap review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
결론:
P0 Recognition VAD-on 및 fixed STT2 candidate 엔진 가동을 위한 UserDefaults, logging gap 및 디바이스 리소스 메모리 게이팅(Device resource gating) 최소 코드 slice 감사를 완료했습니다.

findings:
1. **(1) VAD default-on 구현 현황 및 Gap**
   - **UI/Settings/log/proof**: UI toggle switch 및 ASR 세션 구동 시 `is_vad_enabled: true` 로깅 훅은 기설계되어 있음.
   - **구현 Gap**: UserDefaults 초기 registerDefaults 영역에 VAD 상태 바인딩이 누락되어 최초 앱 기동(First launch) 시 스위치가 default `false` 로 웜오프 오작동하는 갭 존재.

2. **(2) Fixed STT2 candidate toggle metadata/logging 현황 및 Gap**
   - **현황**: WhisperKit vs SpeechAnalyzer 2대 후보 간 토글 UI 및 전환 시 `stt_engine_changed` 이벤트 로그 전송 설계 완료.
   - **구현 Gap**: 추론 도중 스위치 전환 시 running task cancellation 및 context buffer flush interlocking Seam 미탑재.

3. **(3) STT2 runtime not-run diagnostics 및 device resource gating 최소 코드 slice**
   - **최소 slice**: **`DeviceResourceManager` 연계 Speech Memory Peak Gating Seam**
   - **사양**: `DeviceResourceManager` 내에 `hasAdequateMemoryForEngine(selectedEngine)` API를 신설하여, Low-end tier 기기(RAM 3GB 이하)에서 무거운 Whisper Small CoreML 모델 로드 또는 SpeechAnalyzer Native API 동시 구동으로 인한 OOM(Out of Memory) 크래시를 방지하고, 리소스 부족 시 `STT2NotRunDiagnosticsException` 및 `is_stt_gated: true` 로그를 발행하며 경량 Tiny 모델로 자동 스케일다운하는 가드 Seam.

4. **(4) 필요한 focused tests / device proof**
   - **focused unit test**:
     - *이름*: `testSTT2DeviceResourceGatingForLowEndDevices`
     - *검증*: mock low-memory profile 상태 주입 시, SpeechAnalyzer/WhisperKit Small 로딩 요청이 즉각 gated 되어 fallback으로 스케일다운되는 정합성 검증.
   - **device proof**:
     - connected iPad 실기기에서 `testSTT2EngineToggleCancellation` 구동 후 `pull_device_diagnostics.py` 실행 및 `playback_p95_cpu_usage_pct` 대조 검사.

defer: (none)
덱스 확인 포인트:
- iOS Native SpeechAnalyzer 구동 시, 디바이스의 로컬 dictation usage 권한 획득 팝업이 UI Test 시나리오의 input interaction을 가로막지 않도록 pre-launch alert handler 준비 여부 확인.
