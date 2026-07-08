DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C107 diagnostics I/O budget QA packet only
읽은 파일:
- [nle-device-timeline-analysis-strict.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt)
- [nle-device-timeline-analysis.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis.txt)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C107(diagnostics I/O budget 최적화) 계획 검토 결과, 분석기 집계 수치가 가질 수 있는 오도 가능성(False-Confidence/Misleading) 및 오대상 스로틀링(Throttling) 리스크를 검증하고 proof gaps 및 open risk로 격리 정의했습니다.

findings:
1. **분석기 수치 과장 리스크 (Exaggerated Diagnostics Cause)**
   - `nle-device-timeline-analysis.txt` 로그 집계에서 `playback_position_publish_count` (269회), `timeline_playback_display_tick_dispatch_count` (350회) 등의 수치가 매우 높게 누적되어 노출됩니다.
   - **Skepticism**: 그러나 이 카운트는 재생 지속 시간(33초~107초) 전체에 걸쳐 누적된 단순 빈도일 뿐이며, 초당 빈도로 변환하면 8~10Hz 수준에 불과합니다. 로그 집계 결과의 누적 총량(total count)만 보고 "로깅 I/O 자체가 CPU p95 극대화의 핵심 주범"이라고 과장하여 결론짓는 것은 False Confidence의 우려가 있습니다. I/O 블로킹보다는 스레드 간 컨텐션이 근본 원인일 수 있습니다.

2. **오대상 Throttling 지정 우려 (Incorrect Throttling Target)**
   - `render_packet_sample_count` (17회)는 전체 재생 세션 동안 단 17번만 찍히도록 1.0초 주기로 이미 철저하게 디바운스/스로틀링(`lastRenderPacketSampleUptime` 가드)이 작동 중입니다.
   - 만약 C107에서 I/O 다이어트를 핑계로 `render_packet_sample` 이벤트를 추가로 스로틀링하거나 수집을 차단할 경우, 프레임 최적화 검증에 필수적인 viewport 정보(`visible_subtitle_render_node_count`, `skipped_count`)의 가시성(Visibility)만 상실하는 부작용이 생깁니다.

3. **진짜 High Event Sources 분리 (High Frequency Event Breakdown)**
   - 실제 메인 스레드 I/O 및 데이터 publish pressure를 유발하는 고빈도(High frequency) 이벤트 소스는 따로 있습니다:
     - `playhead_time_widget_placement_sample_count` (146회) - 플레이헤드 옆 시간 위젯의 실시간 배치 연산 및 위치 발행
     - `playback_active_subtitle_sync_event_count` (71회) - 플레이백 재생 진행 중 자막 동기화(Publish) 노출 갱신
   - 이러한 고빈도 데이터 스트림이 메인 스레드 레이아웃 갱신을 초당 수십 회 강제하며 I/O 및 CPU 부하를 유발하는 실제 원인입니다.

proof gaps:
- 런타임 성능 프로파일러(Time Profiler / Instruments) 상에서 File I/O 시스템 콜(write/sys-write)이 차지하는 CPU 점유율이 5% 미만인 상황에서 로깅 버젯 차단에만 집중하는 것은 Gap이 큽니다.
- 10초 이상의 연속 재생 중에 파일 로깅을 완전히 무력화(`usesSubtitleStaticRenderDiagnosticsLogging = false`)한 대조군 실험군을 두어 CPU p95의 하락폭을 수치적으로 입증(Proof)하는 과정이 생략되어 있습니다.

open risk:
- 로깅 I/O를 조급하게 batching/throttling하면, 현업에서 발생하는 크래시(Crash)나 레이아웃 붕괴 시점의 정확한 timeline state stack trace(인접 로그)가 유실되어 디버깅 난이도가 극도로 가중되는 오픈 리스크가 존재합니다.

DEX_REVIEW_DECISION_CONTEXT:
- **채택**: 고빈도 UI 위치/상태 발행 스트림(`playhead_time_widget_placement`)의 throttling 및 batching 최적화는 전적으로 동의 및 채택합니다.
- **수정채택**: `render_packet_sample` 같이 디버그/검증에 필수적인 1Hz 저빈도 로그 수집은 스로틀링 대상에서 제외해야 함을 명시하여 최적화를 수행해야 합니다.
