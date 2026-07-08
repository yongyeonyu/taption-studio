DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C107b publish coalescing QA packet only
읽은 파일:
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C107b(고빈도 publish coalescing 병합) 최적화 설계 시, UI 반응속도 회귀 및 시각적 프레임 지터(Jitter) 문제를 예방하기 위한 검증 가이드와 False-Confidence 방지용 런타임 제약 조건을 식별 완료했습니다.

findings:
1. **`display_fps=120` 주사율 보존 및 분리 (Smooth Playhead vs Idle Widget)**
   - **리스크**: 플레이헤드 디스패치 전체를 일괄적으로 병합/스로틀링하면, 지원 기기에서의 부드러운 120Hz 플레이헤드 전진 모션이 끊기고 stutters가 시각적으로 체감됩니다.
   - **해결**: 플레이헤드 드로잉 라인(Line X)의 이동 갱신은 120Hz/Display Link cadence로 온전히 보존하되, 무거운 UI 레이아웃 재구성을 동반하는 **시간/프레임 위젯의 위치 재배치(`time-widget placement`) 및 자막 동기화 스트림만 10Hz~15Hz 수준으로 스로틀링**하도록 격리 제어해야 합니다.

2. **Scrubbing/Editing Semantics 오동작 방지 (Immediate vs Coalesced)**
   - **리스크**: 재생 중에 동작하는 coalescing(디바운스/지연) 정책이 타임라인 스크러빙(Scrubbing drag)이나 자막 클릭 편집 상태(`editingSubtitleID` 진입)에까지 일률 적용될 경우, 사용자가 느끼는 터치 반응성 레이턴시가 극도로 굼떠지는 UX 퇴행이 발생합니다.
   - **해결**: 재생 중(`isPlaying == true`)에만 coalesce를 활성화하고, 재생이 정지되었거나 스크러빙 드래그가 시작되면 즉시 버퍼를 비워 상태를 즉각 반영(Immediate flush)하는 동적 가드 분기가 필수적입니다.

3. **Render Packet Diagnostics 지표 무결성 유지 (Log Proof Preservation)**
   - 이벤트 발행 빈도가 조절되더라도 `render_packet_sample` 로깅 및 내부에 축적되는 C103/C104/C105 핵심 검증 진단 필드(retained window hit/miss 등)의 정밀도 및 수집 수치가 왜곡되거나 상실되지 않아야 합니다.

proof gaps:
- 스로틀링 수치 하락만으로 최적화가 끝났다고 가짜 안도하는 False Confidence의 리스크.
- 재생 중 시간 위젯과 플레이헤드 헤드가 미세하게 어긋나 떨려 보이는 visual jittering 검증을 위한 스크린샷 비교 및 화면 녹화 정성적 QA 검사 과정이 기획에 누락되어 있습니다.

open risk:
- 재생 중 active-subtitle sync 지연 시간이 100ms(인지 한계)를 넘어가면, 소리와 자막 하이라이트가 미묘하게 밀려 싱크가 안 맞는 느낌을 유저에게 줄 수 있어 최대 coalescence window는 **최대 60ms ~ 80ms 이하**로 조율해야 하는 마진 제약 조건이 존재합니다.

iPad screenshot/log proof 필요조건 (Acceptance Criteria):
1. **120Hz Cadence**: `display_fps_max`가 실기기 재생 및 스크롤 시 **120.0**을 유지할 것.
2. **Zero Drops**: `dropped_video_frames_total` 및 `frame_drop_count`가 **0**으로 유지될 것.
3. **Coalesced Count**: 재생 중 `playhead_time_widget_placement_sample_count` 가 초당 15회 이하로 억제됨을 로그에서 입증.
4. **Low Touch Latency**: `isPlaying == false` 상태의 드래그 scrub input log 내에서 `touch_move_to_visual_ms` 의 p95 수치가 **50ms 이하**로 민첩하게 반응할 것.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: `isPlaying` 플래그에 따른 동적 Immediate-Flush 가드 조건을 코드에 명시적으로 가미하는 형태로 구현 방향을 보완 채택합니다.
