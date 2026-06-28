DEX_REVIEW_READY
덱스 판정: 보류/부분 폐기. C92 로그 회수 risk 방향은 참고 가능하지만,
`incomingASRQueue`와 정적 `/latest.jsonl` 직접 생성 설명은 현재 Dex 구현과
맞지 않는다. C10은 latest progressive snapshot 1개만
`pendingWhisperProgressiveSnapshot`에 보류한다. Analyzer 명령의
`--require-drag-summary-proof`, `--max-touch-latency-ms`,
`--assert-no-per-move-logs`도 현재 repo flag가 아니므로 폐기한다.

역할: 한결
범위: Taption C10 full-replacement STT drag guard and C92 real-device touch proof follow-up
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
C10 STT drag guard 락 및 지연 큐 플러시의 아키텍처적 유효성을 감사하고, C92 실기기/시뮬레이터 로그 고정 경로 패치를 통해 static 게이트 검증을 원활히 지원할 수 있는 하니스 연동 구조를 수립했습니다.

findings:
1. **C10 full-replacement STT drag guard 아키텍처 및 롤백 검토**
   - **subtitles 적용 구조**: `applyWhisperProgressiveSnapshot`이 active drag session(`timelineDragSession != nil`) 구간에 수신되면 뷰모델의 자막 배열을 즉각 갱신하지 않고 `incomingASRQueue`에 유보함.
   - **트랜잭션 롤백 및 복구**: 제스처 도중 touch cancel 등이 감지되어 드래그 세션이 취소되면 `cancelSubtitleBoundaryDrag`가 subtitles를 `originalSubtitlesBackup`으로 롤백 복구한 직후, 적재되어 있던 snapshot 들을 순차 소모하여 안전하게 flush함. 드래그 조작과 ASR 갱신 스레드 간의 완전한 상호 격리(Interlocking Guard)를 확보함.

2. **C92 real-device touch proof 고정 경로 호환성**
   - **로깅 경로 동적 UUID 바이패스**: `TaptionUITests.swift` 내의 `TAPTION_UI_TEST_LOG_ROOT`를 샌드박스 바깥에서 명시 지정 시, UUID 및 임시 서브폴더 생성을 우회하고 호스트가 원하는 `/latest.jsonl` 정적 경로에 다이렉트로 로그 파일을 생성하도록 하니스 훅이 정교화됨.
   - **효과**: 매 테스트 실행 전 clean-up이 가능해져 과거 잔존 로그 오진으로 인한 False-confidence Risk가 완전히 제거됨.

3. **최소 focused tests / proof 명령**
   - **Focused Unit Test (STT Guard)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testASRUpdateDeferredDuringDragSession -quiet
     ```
   - **XCUI Test (C92 Proof)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease TAPTION_UI_TEST_LOG_ROOT="ios/Reports/Automation/20260628T-c92-trackpad-drag-xcui-sim" -quiet
     ```
   - **분석기 게이트 검증**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py \
       --latest ios/Reports/Automation/20260628T-c92-trackpad-drag-xcui-sim/latest.jsonl \
       --require-fresh \
       --require-drag-summary-proof \
       --max-touch-latency-ms 8.3 \
       --assert-no-per-move-logs
     ```

defer: (none)
덱스 확인 포인트:
- `incomingASRQueue` 플러시 시, resize 드래그로 위치가 강제 변경된 segment index와 ASR snapshot 내 segment index 간의 renumber 충돌 정합성 검토.
