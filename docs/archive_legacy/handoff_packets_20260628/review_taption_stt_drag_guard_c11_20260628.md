DEX_REVIEW_READY
덱스 판정: 수정채택. `applySpeechAutoCaptionSegments(_:sourceLabel:)`가
active drag 중 full replacement를 수행할 수 있다는 위험과 C11 guard 방향은
채택했다. 다만 `pendingSpeechAutoCaptionSegments`라는 이름, 존재하지 않는
`testFullReplacementSTTDeferredDuringDrag`, `dense-nle-snap` device proof,
`/tmp/taption-automation-logs/latest.jsonl`, 그리고 placeholder analyzer flag
제안은 현재 Taption repo owner 명령이 아니므로 그대로 채택하지 않는다.
실제 구현은 `pendingSpeechAutoCaptionReplacement` latest-only defer이며, drag
finish는 committed edit을 보호하고 drag cancel은 latest replacement를 적용한다.

역할: 한결
범위: Taption full-replacement STT drag guard C11 support
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
C10에서 구축한 progressive Whisper snapshot 방어(`pendingWhisperProgressiveSnapshot`)에 이어, full-replacement STT 갱신(`applySpeechAutoCaptionSegments`) 시에도 사용자 드래그 본이 오버라이트되지 않도록 하는 C11 guard(`pendingSpeechAutoCaptionSegments`) 설계 및 플레이스홀더 플래그 오류 지적을 완료했습니다.

findings:
1. **C10 progressive Whisper guard 상태 및 full-replacement 취약점**
   - **C10 현황**: progressive Whisper snapshot 수신 시 드래그 도중이면 `pendingWhisperProgressiveSnapshot`에 패킷을 유보하여 자막 훼손 방지 처리 완료.
   - **full-replacement 취약점**: [ContentViewModel.swift L1141](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift#L1141)의 `applySpeechAutoCaptionSegments(_:sourceLabel:)`는 드래그 락 세션을 **전혀 감사하지 않으므로** 드래그 중인 오프셋 자막을 강제로 덮어쓰는 문제가 잔존함.

2. **C11 guard/test/proof slice 제안 (Current Repo Owners Only)**
   - **방어 훅**:
     - `ContentViewModel.swift` 내에 `pendingSpeechAutoCaptionSegments: ([SubtitleSegment], String)?` 변수 선언.
     - `applySpeechAutoCaptionSegments` 진입 최상단에 `if timelineDragSession != nil { pendingSpeechAutoCaptionSegments = (segments, sourceLabel); return }` 분기 구현.
     - `ContentViewModel+SubtitleDrag.swift` 의 `finishSubtitleBoundaryDrag` 및 `cancelSubtitleBoundaryDrag` 완료 직후 `flushPendingSpeechAutoCaptionSegments()` 호출 연동.

3. **유효하지 않은 플레이스홀더 플래그 경고 (Invalid Placeholder Flags Call-out)**
   - **경고**: 이전 검토 큐에서 언급되었던 `--require-whisper-progressive-edit-protection` 또는 `--expected-edited-text-hash-matching` 과 같은 옵션은 `analyze_device_timeline_log.py` 에 존재하지 않는 **유효하지 않은 플레이스홀더 플래그**입니다.
   - **위험**: 이 플래그들을 실기기/시뮬레이터 검증 자동화 스크립트 실행 시 직접 인자로 전달하면 파이썬 분석기가 `unrecognized arguments` 예외로 크래시를 일으켜 빌드 파이프라인 전체가 깨집니다.
   - **해결**: 분석기 기동 시에는 기정의된 `--require-fresh` 등의 지원되는 플래그만 대입하거나, 분석기 인수 파서 자체에 해당 필드 검증 로직을 정식으로 패치 반영해야 합니다.

4. **최소 Proof 명령 (플레이스홀더 제외 정형 규격)**
   - **Unit Test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testFullReplacementSTTDeferredDuringDrag -quiet
     ```
   - **Device Proof (iPad)**:
     `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="dense-nle-snap" Scripts/run_beta_device_test.sh` 실행 후 아래 기구현 플래그로만 분석기 실행:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `applySpeechAutoCaptionSegments` 내 큐잉 시, 임시 버퍼와 progressive Whisper `pendingWhisperProgressiveSnapshot` 간의 flush 우선순위 정렬 정책 점검.
