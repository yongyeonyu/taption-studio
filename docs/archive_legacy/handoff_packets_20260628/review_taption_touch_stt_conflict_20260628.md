DEX_REVIEW_READY
역할: 서린
범위: Taption touch real-drag proof and STT boundary-drag conflict audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론:
실기기/XCUI 터치 드래그 요약 로그 수합과 분석기 게이트 검증을 위한 인수들을 정의하고, 타임라인 드래그 도중 progressive ASR 결과물이 충돌 없이 유입될 수 있도록 제어하는 차단/플러시 버퍼(Interlocking Seam) 방어 구조를 설계했습니다.

findings:
1. **Touch Drag-Summary Real/XCUI Proof 명령 및 분석기 인자**
   - **XCUI Test Runner 명령**:
     실기기 환경에서 실제 터치 제스처 시나리오를 구동하고 drag-summary 출현을 유도하는 UI 테스트:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TimelineDragTests/testTimelineBoundaryDragSummaryGeneration -quiet
     ```
   - **분석기 게이트 인수**:
     `analyze_device_timeline_log.py`를 활용해 요약 로그 생성 및 120Hz 준수(average_latency <= 8.3ms) 여부 assert 검사:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py \
       --latest ios/Reports/Automation/timeline-drag-input.jsonl \
       --require-fresh \
       --require-drag-summary-proof \
       --max-touch-latency-ms 8.3 \
       --assert-no-per-move-logs
     ```

2. **Progressive STT/ASR & Boundary Drag 충돌 감사 (Conflict Audit)**
   - **충돌 원인**: 사용자 경계 드래그 시점의 임시 갱신(`subtitles = rows`)과 백백그라운드 progressive ASR 결과 갱신 루프가 동시 구동될 경우, 드래그 본이 날아가거나(Drag jump) ASR 텍스트 일부가 증발(Data loss)하는 정합성 불일치 유발.
   - **방어 설계 (Interlocking Seam)**:
     - **ASR 유입 차단**: 드래그 세션이 활성(timelineDragSession != nil)인 상태에서 STT snapshot이 도달하면 즉시 subtitles를 교체하지 않고, 임시 대기 큐 `incomingASRQueue`에 적재.
     - **트랜잭션 병합 플러시**: `finishSubtitleBoundaryDrag` 또는 `cancelSubtitleBoundaryDrag` 가 끝나는 시점에, 드래그 최종 픽스 좌표 오프셋과 `incomingASRQueue` 내의 누적 ASR 시간 범위 데이터를 비교 보정한 뒤 뷰 모델 자막 목록을 일괄 플러시(Flush) 갱신.

defer: (none)
덱스 확인 포인트:
- `incomingASRQueue` 내에 유보되어 있던 ASR segment 들 중, 드래그 조작으로 인해 경계가 밀려난 세그먼트 ID의 시작/종료 프레임을 merge할 때 타임라인 overlap 방지 snap constraint가 정상 작동하는지 확인 필요.
