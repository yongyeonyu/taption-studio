DEX_REVIEW_READY
역할: 서린
범위: STT installed Small prewarm proof scripts/docs only
읽은 파일:
- [analyze_beta_device_test.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_beta_device_test.py)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
`stt_installed_small_prewarm` 검증 흐름에서 prewarm 실패 시의 Fallback 로직 우회 문제로 인한 거짓 신뢰 리스크와 훅 누락 영역을 진단 완료했습니다.

findings:
1. **정확한 기존 훅 경로 (Exact Existing Hook Paths)**
   - **로깅 훅**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L754-L766) (prewarm 적중 시 `recognition_prepare_source: "prewarm_task"`, `recognition_prepare_cache_hit: true` 로깅) 및 [L780-L790](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L780-L790) (직접 모델 준비 시 `recognition_prepare_source: "direct_prepare"` 로깅).
   - **분석기 파서**: [analyze_beta_device_test.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_beta_device_test.py#L115-L135) 및 `--require-whisper-menu-prepare-proof` 파라미터 매칭.

2. **누락된 훅 경로 (Missing Hook Paths)**
   - `BetaDeviceTestRunner.swift` 테스트 하네스 자체에는 prewarm의 실제 성능 레이턴시(warm 웜업 시간)를 직접 측정하고 assert하는 임계값(latency threshold) 체크 훅이 누락되어 있습니다. 오직 `ContentViewModel` 수준에서 발생하는 자동화 로그에만 의존하고 있습니다.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **Fallback 무임승차**: prewarmTask 대기 중 오류가 발생하여 L768 `prewarm_await_fallback`으로 넘어가더라도, 아래 L778에서 `direct_prepare`를 통해 `status="ok"` 로그를 기록하게 되므로 **실제 prewarm이 기동되지 않았거나 오류로 우회되었음에도 전체 테스트가 성공(ok)으로 통과되는 리스크**.
   - **임계 성능 오탐**: 콜드 프리웜(약 5초)과 웜 프리웜(약 0.3초)의 소요 시간(prepare elapsed sec) 차이에 대한 엄격한 상한선 검증이 빠져 있어, 프리웜 캐시 히트가 매번 5초 이상의 지연을 유발해도 정상 작동으로 간주될 리스크.
   - **진행률 마스킹**: 시작 즉시 `0.08`로 진행률을 강제 노출하여 progress_visible을 증명하므로, Core ML 가속 기동 실패나 Neural Engine 크래시가 웜업 중간에 발생해도 이를 감지하지 못하는 리스크.

defer: (none)
덱스 확인 포인트:
- `prewarm_await_fallback` 발생 시 `recognition_prepare_completed` 내 `status` 필드를 `"fallback_ok"`로 변경하여 분석기가 순수 캐시 히트 prewarm 성공 경로만 필터링할 수 있도록 수정 검토.
- `BetaDeviceTestRunner` 단에서 `whisperkit_prepare_elapsed_sec` 가 0.5초 이하인지 검증하는 어설션 보완.
