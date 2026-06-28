DEX_REVIEW_READY
역할: 서린
범위: Taption C103 visible-range render-node fan-out next slice
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
coalescing 적용으로 snap-off(94.0%)는 패스하였으나 snap-on(96.6%) 시 여전히 CPU p95 가 기준치를 상회하여 실패하는 병목 원인과, 이를 안전하게 해소하는 차기 C103 가시 영역 렌더 노드 필터링 슬라이스 및 오프스크린 핸들 유실 경계 조건 감사를 완료했습니다.

findings:
1. **snap-on 96.6% 실패 원인 감사**
   - 스냅이 들어맞는 찰나(snap-on) 타임라인 뷰포트가 스냅된 앵커 프레임 위치로 플레이헤드 및 viewport offset을 동기화 갱신(Projection sync update)하는 시점에, `SubtitleFrameTrackView.swift` 내의 모든 자막 세그먼트 노드들(수백 개)에 대해 SwiftUI 뷰 리레이아웃(Render-node fan-out)이 프레임 내 무제한 폭발적으로 방출되어 메인 스레드 연산 임계를 터치함.

2. **차기 최소 저위험 최적화 슬라이스 제안**
   - **Proposed Next Slice**: **Viewport Visible-Range Subtitle Render-Node Dynamic Filtering Seam**
   - **구현 지점 (Render Block Owner Points)**: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) 내의 `ForEach(subtitles)` 자막 트랙 렌더링 블록.
   - **사양**: `layout.visibleFrameRange(totalFrames:)` 또는 `layout.visibleTimeRange(duration:)` 범위를 기반으로, 가시 화면 영역 앞뒤로 1화면 분량의 프레임 패딩 마진 버퍼(`paddedRange = (visibleLower - buffer)...(visibleUpper + buffer)`)를 획득. 이 `paddedRange` 에 시작/종료 프레임이 일부라도 교차하는 자막 리스트(최대 5~10개)만 동적으로 필터링하여 ForEach에 바인딩하고, 범위 밖 자막 노드는 SwiftUI 렌더 트리에서 완전히 소멸시킴.

3. **오프스크린 패딩/핸들 경계 리스크 (Off-screen Padding & Handle Edge Risks)**
   - **리스크**: 자막 캐싱 마진 버퍼가 자막 1개 너비보다 작을 경우, 스크롤 유입 또는 줌 레이크 시 자막 세그먼트의 L-handle 또는 R-handle 리사이즈 핸들이 화면 가장자리 경계면에서 갑자기 사라지거나 빈 껍데기로 노출되었다가 뒤늦게 렌더링되는 시각적 깨짐(Visual clipping) 리스크.
   - **방어**: dynamic padding margin을 최소 뷰포트 너비의 1.0배율 이상 넉넉히 확보하여 화면 경계에서의 시각적 무결성을 철저히 보장.

4. **최소 Diagnostics 로깅 필드 (Minimal Diagnostics)**
   - **`is_c103_visible_range_filtering_active: true`** (최적화 웜온 활성화 증명)
   - **`visible_subtitle_render_node_count`** (현재 SwiftUI 뷰 트리에 올라간 active 자막 노드 개수 - int. 전체 subtitles가 200개일 때 이 값은 5개 전후로 줄어있어야 정상 입증)

5. **focused tests 및 connected-iPad snap on/off proof gates 명시**
   - **신설할 XCTest**:
     - *파일*: `ios/TaptionTests/UX/SubtitleFrameTrackViewTests.swift` (신설)
     - *테스트명*: `testVisibleRangeSubtitleFilteringIntegrity`
     - *검증*: 뷰포트 너비가 320포인트이고 자막이 100개일 때, 가시 영역 `visibleFrameRange`에 속하지 않는 90개의 자막 노드가 뷰 트리(children count)에서 소멸되고 가시 영역 내의 10개 노드만 잔존해 렌더링 부하가 90% 차단됨을 assert 검사.
   - **connected-iPad snap on/off proof gates**:
     - `playback_p95_cpu_usage_pct` (최고 CPU 부하: 기준 <= 94.9% 검사 통과)
     - `display_fps` (주사율: 120.0Hz 유지 검사)
     - `nle_playback_hitch_rate_ms_per_second` (평균 Hitch 지연율: 목표 <= 5.0ms/s)

defer: (none)
덱스 확인 포인트:
- visibleTimeRange 필터링이 타임라인 줌 변경 시의 dynamic contentWidth rebuild와 동시 기동할 때 index mismatch(Out of bounds) 예외를 방지하기 위해, thread-safe array copy 바인딩 확인.
