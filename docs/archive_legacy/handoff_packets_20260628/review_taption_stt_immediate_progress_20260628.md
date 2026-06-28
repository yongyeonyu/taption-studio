DEX_REVIEW_READY
역할: 서린
범위: Taption STT Start immediate progress proof C95
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
ASR 기동 즉시 progress fraction 및 live 임시 자막(`.recognizing`) 노출 시의 렌더링 무결성, 취소/실패 롤백 복원력 및 수합 검증 체크리스트를 감사 완료했습니다.

findings:
1. **STT 시작 즉시 progress 및 live subtitle 피드백 가용성**
   - **현황**: `ContentViewModel+WhisperProgressiveRecognition.swift` 의 `subtitleSegments` 에서 이미 임시 인식 중인 `.recognizing` 상태 세그먼트를 필터 없이 뷰 리스트에 전파하는 구조가 마련되어 있음.
   - **지연 목표**: 웜스타트(prewarm) 및 Stride(10s Stride) 세팅 하에서, ASR 개시 후 첫 progress 및 live subtitle 노출 지연인 `first_visible_draft_latency_sec` 가 5.0초 미만에 안착함을 계량 검증할 하니스 구비 가능.

2. **이 패치의 False-Confidence Risk (거짓 신뢰 리스크)**
   - **임시 자막의 Visual Jitter 리스크**: 실시간으로 보정되는 `.recognizing` 자막이 화면 상에 튀거나 떨리는 현상이 발생함.
   - **방어**: 사용자가 편집/드래그 중인 영역과 임시 자막이 중첩되지 않도록 하는 `whisperProgressiveProtectedRanges` 락 제어가 정상적으로 가동되어 터치 제스처에 의한 파괴적인 오버라이트를 차단하는지 입증 필요.

3. **ASR 취소/실패 시 롤백 및 복원력 방안 (Rollback Safety)**
   - **리스크**: ASR 추론이 도중에 취소(`cancelWhisperRecognition`)되거나 에러로 멈췄을 때, 화면에 임시 `.recognizing` 찌꺼기 자막이 소멸하지 않고 에디터에 영구 잔존하는 렌더링 오염 리스크.
   - **대책**: cancellation/failed 이벤트 감지 즉시 `subtitles` 리스트를 스캔하여 `source == whisperProgressiveRecognitionSourceLabel` 인 임시 인식 자막을 일괄 소멸시키는 복구 Seam 필수 적용.

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `ContentViewModelTests+WhisperProgressiveTests` (cancellation 시 임시 자막 정상 소멸 unit test).
   - [ ] `analyze_device_timeline_log.py` 에 의한 `first_visible_draft_latency_sec` 10초 이하 돌파 검증.
   - [ ] 실기기 connected-iPad ASR test `latest.jsonl` 로그 수합.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperProgressiveCancellationClearsRecognizingSegments -quiet
     ```
   - **분석기 검증 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `.recognizing` 상태 자막이 화면에 깜빡임(Blinking)을 초래하여 visual frame drop을 가중하지 않는지 UI 스레드 오프셋 갱신 주기 감사.
