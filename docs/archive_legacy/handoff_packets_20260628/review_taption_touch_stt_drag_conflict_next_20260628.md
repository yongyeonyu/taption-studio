DEX_REVIEW_READY
역할: 서린
범위: Taption touch real-drag proof and STT boundary-drag conflict audit
읽은 파일:
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Editor/TimelineTrackpadView.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
실기기/XCUI 터치 드래그 요약 로그 수합과 분석기 게이트 검증을 위한 인수들을 정의하고, 타임라인 드래그 도중 progressive ASR 결과물이 충돌 없이 유입될 수 있도록 제어하는 차단/플러시 버퍼(Interlocking Seam) 방어 구조와 QA 감사 리스크를 정의했습니다.

findings:
1. **current-session touch drag-summary real/XCUI proof 명령과 실제 analyzer 인자**
   - **XCUI Test Runner 명령**:
     실기기 상에서 드래그 제스처 및 drag-summary 생성을 강제 기동하는 UI automation 테스트 타겟 실행:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_ui_tests.sh --device --only TimelineUITests/TimelineDragTests
     ```
   - **실제 analyzer 인자**:
     `analyze_device_timeline_log.py`를 활용해 drag_summary 이벤트의 생성 여부와 지연(latency) 상한선을 강제 체크:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py \
       --latest ios/Reports/Automation/timeline-drag-input.jsonl \
       --require-fresh \
       --require-drag-summary-proof \
       --max-touch-latency-ms 8.3 \
       --assert-no-per-move-logs
     ```

2. **progressive STT/ASR 결과가 boundary drag 활성 중 subtitles를 갱신할 때의 충돌 가능성**
   - **드래그 데이터 증발 (ASR Overwrite)**: 사용자가 타임라인 세그먼트의 시작/종료 경계를 미세 드래그하여 `subtitles` 배열을 갱신하는 순간, 백그라운드 스레드의 STT ASR 디코더가 완성된 progressive snapshot을 뷰모델에 푸시하여 `subtitles` 배열 전체를 ASR 결과로 덮어씀. 이로 인해 사용자가 드래그 중이던 오프셋 정보가 즉시 증발하고 자막 경계가 강제로 원위치로 튕기는 드래그 점프(Drag jump) 발생.
   - **ASR 데이터 유실 (Drag Overwrite)**: 반대로 사용자가 드래그를 끝마치고 마우스/터치 업(`onEnded`)을 선언하여 드래그 가공본을 뷰모델에 덮어쓸 때, 드래그 도중에 백그라운드 ASR이 수집했던 새로운 텍스트 자막 청크 데이터들이 드래그 개시 시점 백업본에 의해 덮어씌워져 유실(Data loss)됨.
   - **방어 설계 (Interlocking Seam)**:
     - *ASR 유입 차단 버퍼*: 드래그 세션이 진행 중인 구간(`timelineDragSession != nil`)에는 `ContentViewModel+WhisperProgressiveRecognition.swift` 내의 ASR snapshot 반영 메소드 진입 시 즉시 `subtitles`를 변경하지 않고 임시 유입 큐(`incomingASRQueue`)에 안전하게 저장.
     - *트랜잭션 일괄 플러시*: `finishSubtitleBoundaryDrag` 또는 `cancelSubtitleBoundaryDrag` 가 끝나는 시점에, 드래그 최종 픽스 좌표와 `incomingASRQueue`에 누적되어 대기 중이던 ASR 시간 범위를 순차적으로 비교/보정하여 자막 상태를 일괄 갱신(Flush).

3. **로그 최소화 원칙을 유지하면서 증명해야 할 최소 필드**
   - `input_touch_trackpad_drag_summary` 내에 1KB 미만 크기를 준수하기 위해 포함해야 할 핵심 통계 필드:
     - `drag_duration_ms`: 터치 시작부터 릴리즈까지 총 드래그 진행 시간.
     - `total_move_count`: 세션 내 감지된 총 `onChanged` move 이벤트 수 (무브 틱 수).
     - `average_move_interval_ms`: move 이벤트 간 평균 인터벌.
     - `average_latency_ms`: touch move 수신부터 렌더링 갱신 완료까지의 평균 지연. (120Hz 준수 입증을 위해 target: <= 8.3ms)
     - `max_latency_ms`: 피크 지연 (target: <= 16.7ms).
     - `was_completed`: 정상 릴리즈 완료 여부 (Touch cancel 시 false).

4. **False-Confidence Risk 검토 (QA Auditor's perspective)**
   - **껍데기 latency 통계 리스크**: 드래그 세션 도중 드롭되는 FPS 프레임(Frame drop)이나 UI 블로킹이 실제로 발생했음에도, 단지 제스처 스레드의 `average_latency_ms` 계산값만 8.3ms 이하로 나와 "반응성이 우수하다"고 오진하는 리스크. (방어: CPU p95 metric 및 timeline frame drop 이벤트를 결합 검증해야 함)
   - **ASR 먹통 무반응 리스크**: 드래그 도중 ASR 데이터 유입 차단 락이 활성화된 상태에서, 드래그 세션이 비정상 종료(Touch crash 등)되어 `incomingASRQueue`가 영구적으로 flush 되지 않고 lock 상태로 굳어버려 그 이후의 모든 progressive ASR 갱신이 무시(ASR Freeze)되는 리스크. (방어: 드래그 세션 타임아웃 락 해제 룰 도입)

defer: (none)
덱스 확인 포인트:
- `incomingASRQueue` 내에 유보되어 있던 ASR segment 들 중, 드래그 조작으로 인해 경계가 밀려난 세그먼트 ID의 시작/종료 프레임을 merge할 때 타임라인 overlap 방지 snap constraint가 정상 작동하는지 확인 필요.
