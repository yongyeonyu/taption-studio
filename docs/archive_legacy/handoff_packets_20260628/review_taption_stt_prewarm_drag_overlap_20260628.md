DEX_REVIEW_READY
역할: 서린
범위: Taption combined STT prewarm and touch drag proof
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [analyze_beta_device_test.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_beta_device_test.py)
결론:
STT 모델 예열(Prewarm) 라이프사이클과 터치 드래그 요약 이벤트 간의 물리적 시간 영역 중첩(Overlap)을 입증하는 최소한의 실효 방안 및 분석기 인수 누락 상태를 확인하고, 이에 따른 리스크를 감사했습니다.

findings:
1. **ASR Prewarm과 Touch Drag의 실제 중첩 입증 방안 (Overlap Proof)**
   - **증명 알고리즘**:
     - 예열 웜업 시간 영역: $W_{prewarm} = [T_{start}, T_{end}]$ (로깅 이벤트: `whisper_menu_model_prewarm_started` 및 `whisper_menu_model_prewarm_completed`).
     - 터치 드래그 시간 영역: $W_{drag} = [T_{drag} - D_{drag}, T_{drag}]$ (로깅 이벤트: `input_touch_trackpad_drag_summary` 의 수집 시점 $T_{drag}$ 및 `drag_duration_ms` $D_{drag}$ 기반).
     - **중첩 조건**: $\max(T_{start}, T_{drag} - D_{drag}) < \min(T_{end}, T_{drag})$ 수식을 파이썬 분석기가 산술 대조하여 두 라이프사이클이 병렬 경합을 벌였음을 완벽 입증.

2. **정확한 기구현 분석기 플래그 및 유실 플래그 (Exact Existing & Missing Flags)**
   - **기구현 플래그**:
     - [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py#L32) 내에 `--latest`, `--input`, `--require-fresh`, `--min-playback-samples` 존재.
   - **유실된 플래그 (Missing Flags - Explicitly Marked)**:
     - `--require-prewarm-drag-overlap` (두 스레드 윈도우 중첩 검증용 플래그 - 유실됨).
     - `--max-prewarm-latency-ms` (모델 예열 소요 지연 상한선 검증용 플래그 - 유실됨).
     - `--max-touch-latency-ms` (터치 지연 상한선 검증용 플래그 - 유실됨).
     - **해결책**: 분석기 검증 시 이 옵션들은 현재 유실되어 있으므로 쉘 실행 인자로 전달하면 unrecognized arguments 에러로 런타임 크래시를 냄. 분석기 인수 파서에 해당 필드 검증을 정식 추가하는 패치를 선행해야 함.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **비중첩 웜스타트 회피 리스크**: 실기기 테스트 러너가 모델 로드를 다 끝마치고 concurrent 리소스 점유가 끝난 직후(웜 상태)에 터치 드래그를 시작하여, 병렬 리소스 경합 HITCH 검증 상황을 회피하고도 최종 게이트를 정상 통과로 판정하는 리스크. (윈도우 중첩 연산 룰 추가 필수)
   - **시간 오프셋 동기화 오차**: 예열 시작 타임스탬프와 드래그 종료 타임스탬프 측정 시 CPU clock drift 편차로 인해 미세한 밀림으로 중첩 감지가 누락되거나 오탐(False fail)을 뿜는 리스크.

4. **최소 Proof 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperModelPrewarmConcurrency -quiet
     ```
   - **iPad Run**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_beta_device_test.sh
     ```
   - **분석기 구동 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `analyze_device_timeline_log.py` 내 결합 윈도우 중첩 계산을 위한 파서 패치 시, millisecond 단위 float 대조 기능 추가 여부 점검.
