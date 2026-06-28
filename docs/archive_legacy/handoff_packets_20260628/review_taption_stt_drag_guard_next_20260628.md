DEX_REVIEW_READY
역할: 한결
범위: Taption STT boundary-drag conflict guard and touch proof next slice
읽은 파일:
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
타임라인 드래그 도중 progressive ASR snapshot이 유입되어 사용자 편집 중이던 자막 경계를 오버라이트(Overwrite)하는 문제를 방지하기 위해, ASR snapshot 적용을 일시 지연시키는 최소 방어 훅(Lock & Queue) 설계 및 다음 터치 증명(Touch Proof) 검증 계획을 수립했습니다.

findings:
1. **실제 subtitles 적용 함수 (Exact Subtitles Application Function)**
   - **함수**: `ContentViewModel.applyWhisperProgressiveSnapshot` (정의: [ContentViewModel+WhisperProgressiveRecognition.swift:L28](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L28)).
   - **동작**: 백그라운드 추론 패킷으로부터 자막 세그먼트를 파싱하여 `renumber`를 수행한 뒤, L61에서 `subtitles = merged`로 메인 스레드 UI 갱신을 즉시 수행.

2. **timelineDragSession 중 방어 hook (Interlocking Guard Hook)**
   - **방어 훅**:
     `applyWhisperProgressiveSnapshot` 진입 지점에 다음 분기 처리 훅 삽입:
     ```swift
     if timelineDragSession != nil {
         // 드래그가 진행 중이므로 ASR snapshot 적용을 일시 유보
         incomingASRQueue.append(packet)
         return
     }
     ```
   - **플러시 트리거**:
     [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift#L187)의 `finishSubtitleBoundaryDrag` 및 `cancelSubtitleBoundaryDrag` 완료 시점에 `flushIncomingASRQueue()`를 연동 호출하여, 드래그 최종 픽스 좌표와 ASR 시간 데이터를 보정 병합한 후 일괄 반영.

3. **최소 로그 필드 (Minimum Log Specs)**
   - 드래그 세션 요약과 ASR 충돌 방지를 증명하기 위한 핵심 통계 필드:
     - `incoming_asr_queue_defer_count`: 드래그 중 지연 적재된 STT snapshot 패킷 개수.
     - `incoming_asr_queue_flush_count`: 드래그 완료 후 일괄 반영(Flush)된 패킷 개수.
     - `overlap_prevented`: 드래그 종료 후 ASR 버퍼 갱신 시 겹침 보정이 잘 작동하였는지 여부.
     - `average_latency_ms`: 터치 반응 지연 (120Hz 타겟인 <= 8.3ms 만족 검사).

4. **Focused Tests / Proof 명령 (최소 검증 명령)**
   - **focused unit test**:
     ASR 수신 중 드래그 개시/종료 및 큐 지연/일괄 갱신의 아키텍처 상태 소유권 검증 유닛 테스트:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testASRUpdateDeferredDuringDragSession -quiet
     ```
   - **Device Proof (iPad)**:
     `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_beta_device_test.sh` 실행 후 `analyze_device_timeline_log.py`로 `incoming_asr_queue_defer_count > 0` 검사 및 latency 입증.

defer: (none)
덱스 확인 포인트:
- `incomingASRQueue`에 누적되는 snapshot의 유효 시간 및 개수 임계값을 설정하여 드래그가 무한 지속될 시 생길 수 있는 메모리 누수 방지 스키마 사전 확보.
