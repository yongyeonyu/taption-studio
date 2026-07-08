DEX_REVIEW_READY
역할: 한결
범위: Taption STT P0 VAD-on fixed STT2 implementation gap review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
결론:
P0 단계에서 요구되는 VAD default-onUserDefaults 초기화, fixed STT2 후보 토글 갱신 메타데이터 로깅 및 dynamic hot-swap 취소 롤백 갭 감사를 완료했습니다.

findings:
1. **(1) VAD default-on 구현 현황 및 Gap 감사**
   - **현황**: VAD 바인딩 스위치 골격 및 세션 기동 시 `is_vad_enabled: true` 로깅 훅은 기설계되어 있음.
   - **유실 Gap**: 앱 최초 실행(First Launch) 시 UserDefaults 캐시가 비어 있을 경우 VAD 스위치가 default `false` 로 강제 비활성화되어 동작하는 갭 식별 -> App init lifecycle 시점에 UserDefaults register default values(`isVADEnabled = true`) 설정 추가 필수.

2. **(2) Fixed STT2 candidate toggle metadata/logging 현황 및 Gap 감사**
   - **현황**: WhisperKit vs Apple SpeechAnalyzer 간의 UI 토글 스위치 및 전환 시 `stt_engine_changed` (with `selected_engine`) 이벤트 발행 훅 구비됨.
   - **유실 Gap**: 오디오 transcribing 실행 도중 사용자가 토글 스위치를 전환할 경우, running task를 안전하게 취소하고 context buffer를 비운 뒤 새 엔진으로 스왑하는 hot-swap thread-safety 가드 누락 (이로 인해 동시 억세스 스레드 크래시 위험 존재).

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **가짜 엔진 동작 통과 리스크**: 엔진 토글이 "SpeechAnalyzer"로 명시적 변경되어 UI 상에는 출력되나, 실제 백그라운드 transcribing task는 소멸되지 않고 이전 "WhisperKit" CoreML 엔진으로 구동되어 텍스트 인식을 마쳐버린 뒤 게이트를 통과해 버리는 리스크.
   - **방어**: `transcribe_started` 이벤트 로그 내의 `active_stt_engine` 메타데이터가 UI의 토글 엔진 식별자와 일대일 매칭되는지 assert 검증하는 분석기 룰 연계 필수.

4. **롤백 안정성 확보 방안 (Rollback Safety)**
   - **Speech framework API internal error Fallback**: SpeechAnalyzer (iOS native API) 로딩 실패 또는 권한 거부(Internal 501 error) 시, ASR이 기각되지 않고 즉시 기존의 안정적인 로컬 WhisperKit CoreML 인스턴스로 자동 fallback 복원하여 ASR 복구 보장.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] First-launch UserDefaults VAD registerDefault 통과.
   - [ ] `testSTT2EngineToggleCancellation` (transcribing 중 엔진 전환 시 이전 task 정상 취소 검증 unit test).
   - [ ] 실기기 connected-iPad STT2 engine transition run 통과.

6. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testSTT2EngineToggleCancellation -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- iOS Speech framework 의 native API 호출 시, 사용자 음성 데이터 Apple Server 전송 동의 팝업이 UI Test 시나리오를 블로킹하지 않도록 system alert handler 셋업 확인.
