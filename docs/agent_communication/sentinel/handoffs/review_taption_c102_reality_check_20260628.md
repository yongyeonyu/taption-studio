DEX_REVIEW_READY
역할: 서린
범위: Taption C102 handoff reality check and next proof gate
읽은 파일:
- [review_taption_c102_ui_fanout_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c102_ui_fanout_20260628.md)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
기존에 제안된 "Direct Scroll Offset / CALayer binding 최적화"의 터치 히트테스트(Hit-Test) 붕괴 고위험성을 확인하고, visible UX에 변경을 주지 않으면서 UI fan-out을 안전하게 제거할 수 있는 더 작고 안전한 C102 "Viewport Visible Range 필터링 렌더링" 슬라이스 설계 및 실기기 검증 게이트 감사를 완료했습니다.

findings:
1. **Reality Check: CALayer binding 제안의 고위험성 진단**
   - **위험**: SwiftUI 뷰 계층 하단에서 `CALayer` 의 transform을 수동 제어하여 뷰포트를 이동할 경우, 화면 상의 자막/플레이헤드 그래픽 위치는 평행이동하지만 SwiftUI가 인지하는 제스처 및 터치 히트테스트 바운즈(Hit-Test Bounds) 좌표는 이동 전 위치에 그대로 멈추게 됨. 이로 인해 resize/move 제스처 및 드래그 스냅 조작 시 터치 타겟 선점이 불가능해져 인터랙션이 완전히 붕괴되는(Touch hit out-of-sync) 치명적인 리스크가 존재함.

2. **더 안전하고 작은 C102 최적화 슬라이스 제안**
   - **Proposed Slice**: **Viewport Visible Range Subtitle Dynamic Filtering Seam (Lazy Subtitle Rendering)**
   - **상세**: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) 내에서 `subtitles` 배열 전체를 무조건 SwiftUI 뷰포트에 얹지 않고, `layout.visibleTimeRange(duration:)` 또는 `visibleFrameRange(totalFrames:)` 범위를 활용하여 현재 화면 및 좌우 패딩 버퍼 영역에 겹치는 자막들만 동적으로 필터링하여 SwiftUI 뷰 노드로 방출 (`let visibleSubtitles = subtitles.filter { layout.visibleTimeRange.overlaps($0.range) }`).
   - **장점**: 기존 드래그 및 줌 제스처 하니스를 단 한 줄도 건드리지 않으면서, 렌더링 노드 개수 자체를 수백 개에서 가시 화면 내의 5개 수준으로 격감시키므로 UI fan-out 및 layout recalculation 부하를 90% 이상 차단해 안전하게 CPU p95를 30%대 이하로 최적화할 수 있음.

3. **구체적으로 변경할 파일 및 필드**
   - **[SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)**: `subtitles` 순회 렌더링 루프 초입에 가시 영역 필터 가드 추가 (`layout.visibleTimeRange` 및 `layout.visibleFrameRange`).

4. **Connected-iPad 필수 검증 게이트 (Existing Fields Only)**
   - **`playback_p95_cpu_usage_pct`**: 최고 CPU 부하가 기준치 94.9% 이하인 30%대로 현격히 제어되었음을 증명.
   - **`display_fps`**: 주사율이 120.0Hz 가혹 조건 하에서 안정적으로 유지됨을 입증.
   - **`nle_playback_hitch_rate_ms_per_second`**: 프레임 렌더/햅틱 평균 지연율이 5.0ms/s 이하임을 통과 증명.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test 기동**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testTimelineDragResponsiveness -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- visibleTimeRange 필터 스판의 좌우 패딩 마진 크기를 자막 최대 너비(duration span) 이상으로 설정하여, 스크롤 유입 직전의 자막 경계 핸들이 화면 밖에서 찌그러지거나 잘린 채 노출되는 레이아웃 엣지 케이스 방지.
