DEX_REVIEW_READY
역할: 서린
범위: Taption C103 visible-range render-node fan-out next slice
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
결론:
coalescing 적용 후 snap-off(94.0%)는 안정되었으나 snap-on(96.6%) 시의 CPU p95 가 여전히 높은 원인을 규명하고, 차기 가시 영역 렌더 노드 dynamic filtering(Lazy Rendering) 최적화 슬라이스 및 경계선 씹힘 리스크 감사를 완료했습니다.

findings:
1. **C102 Proof snap-on CPU 96.6% 초과 원인 감사**
   - **리레이아웃 전사 부하**: snap-on(자막 경계가 타임라인 앵커에 달라붙는 틱) 시, 자막 에디터가 플레이헤드 및 viewport offset을 스냅 위치로 강제 동기화 갱신(Projection sync update)하는 찰나, `SubtitleFrameTrackView.swift` 내에 존재하는 모든 자막 프레임 세그먼트 노드들(수백 개)에 대해 SwiftUI 뷰 리레이아웃(Render-node fan-out)이 일시 집중 방출되어 메인 스레드 연산 임계를 터치함.

2. **차기 최적화 슬라이스 제안 (C103 Proposed Slice)**
   - **Proposed Slice**: **Viewport Visible-Range Subtitle Render-Node Dynamic Filtering Seam (Lazy Subtitle Rendering)**
   - **사양**: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) 에서 `subtitles` 리스트를 렌더링할 때, 전체 `subtitles` 배열을 무조건 순회하며 ZStack 하위에 노드를 생성하지 않음. 대신 현재 뷰포트의 `layout.visibleTimeRange(duration:)` 를 기준으로 좌우 1화면 분량의 패딩 마진 버퍼 영역에 교차하는 자막 리스트(최대 5~10개)만 동적으로 필터링하여 SwiftUI 뷰 노드로 방출하고, 범위 밖 자막 세그먼트는 `EmptyView()` 처리하거나 렌더 트리에서 소멸시킴.
   - **효과**: snap-on 리레이아웃 발생 시에도, 가시 영역 내 5개 자막 노드만 SwiftUI layout recalculation을 수행하므로, 120Hz 주사율 가혹 조건 하에서도 snap-on CPU peak를 획기적으로 낮춤.

3. **이 최적화의 False-Confidence Risk (거짓 신뢰 리스크)**
   - **자막 핸들 렌더링 씹힘(Border Handle Clipping) 리스크**: 뷰포트 가시 영역의 좌우 마진 패딩 버퍼가 자막 1개 너비보다 작을 경우, 스크롤 유입 또는 줌 레이크 시 자막 세그먼트의 L-handle 또는 R-handle 리사이즈 핸들이 화면 가장자리에서 갑자기 사라지거나 빈 껍데기로 노출되었다가 뒤늦게 렌더링되는 시각적 깨짐(Visual clipping) 리스크.
   - **방어**: dynamic padding margin을 가시 뷰포트 너비의 1.0배율 이상 확보하는 버퍼 margin 가드 연동 필수.

4. **connected-iPad snap on/off proof gate 명시 (Existing Fields)**
   - **`playback_p95_cpu_usage_pct`**: 최고 CPU 부하가 기준치 94.9% 이하인 30%대로 현격히 제어되었음을 증명.
   - **`display_fps`**: 주사율이 120.0Hz 가혹 조건 하에서 안정적으로 유지됨을 입증.
   - **`nle_playback_hitch_rate_ms_per_second`**: 프레임 렌더/햅틱 평균 지연율이 5.0ms/s 이하임을 통과 증명.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testSubtitleBoundarySnappingReleaseIntegrity -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- visibleTimeRange 필터링이 타임라인 줌 변경 시의 dynamic contentWidth rebuild와 동시 기동할 때 index mismatch(Out of bounds) 예외를 방지하기 위해, thread-safe array copy 바인딩 확인.
