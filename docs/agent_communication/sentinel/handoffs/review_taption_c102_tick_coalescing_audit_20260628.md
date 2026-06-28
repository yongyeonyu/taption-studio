DEX_REVIEW_READY
역할: 한결
범위: Taption C102 playback tick coalescing implementation audit
읽은 파일:
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [PlaybackRefreshClockTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlaybackRefreshClockTests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
CALayer 수동 바인딩의 리스크를 피하고, 120Hz 주사율 하에서 메인 스레드 레이아웃 틱 방출 횟수를 안전하게 제어하기 위한 "Timeline Playback-tick Coalescing" 구현 감사 및 테스트 하니스 설계를 완료했습니다.

findings:
1. **구체적인 기존 구독자/상태 지점 (Subscriber & State Points)**
   - **상태 변수**: [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift) L471 ~ L472 에 선언된 `@Published private var interpolatedTime: TimeInterval`.
   - **구독자 지점**: L717 의 `playbackRenderClock.renderFrame(...)` 및 이에 바인딩되어 contentOffsetX / playheadScreenX geometry를 매 프레임 리빌드하는 `TimelineViewportLayout.make(...)` 리레이아웃 호출 스판.

2. **추가해야 할 가장 작고 안전한 카운터/로그 필드명 (C102 Diagnostics)**
   - **`is_playback_tick_coalescing_active`** (boolean): 재생 틱 병합 최적화 필터가 정상 웜온 활성화되었음을 증명.
   - **`playback_tick_skip_count`** (integer): coalescing threshold 이하여서 SwiftUI 뷰 리레이아웃을 스킵하고 바이패스(Bypass)한 누적 틱 개수.
   - **`render_frame_dispatch_count`** (integer): 실제 threshold 임계를 초과하여 SwiftUI 뷰 갱신으로 디스패치된 틱 개수.

3. **실제 존재하는 focused test 및 구체적인 신설 XCTest 사양**
   - **실제 존재하는 파일**: `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`
   - **새로 생성할 구체적인 테스트**:
     - *파일*: `ios/TaptionTests/UX/TimelinePlaybackRenderClockTests.swift` (신설)
     - *테스트명*: `testTimelinePlaybackRenderClockPublishCoalescingIntegrity`
     - *검증*: `TimelinePlaybackRenderClock` 의 threshold를 `0.05` (50ms)로 웜온 설정하고, 120Hz(8.3ms) 간격으로 10회 DisplayLink 틱을 모사 주입했을 때, `interpolatedTime` publisher의 value emission count 가 10회가 아닌 최대 2회 이하로 병합(Coalesced) 방출되는지 XCTAssert 검증.

4. **connected-iPad snap on/off proof gate 명시**
   - **`playback_p95_cpu_usage_pct`** (최고 CPU 부하: 기준 <= 94.9% 검사 통과)
   - **`display_fps`** (주사율: 120.0Hz 가혹 주사 유지 검사)
   - **`nle_playback_hitch_rate_ms_per_second`** (평균 Hitch 지연율: 목표 <= 5.0ms/s)

defer: (none)
덱스 확인 포인트:
- coalescing threshold(예: 50ms) 도입 시, 오디오 출력과의 시각적 립싱크(Lip-sync) 지연 괴리가 사용자 눈에 인지할 수 있는 수준(100ms 이상)으로 벌어지지 않도록 적정 threshold 상한선 감사.
