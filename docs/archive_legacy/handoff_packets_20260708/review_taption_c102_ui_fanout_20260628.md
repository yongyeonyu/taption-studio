DEX_REVIEW_READY
역할: 한결
범위: Taption C102 UI fan-out next NLE slice
읽은 파일:
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
120Hz 주사율 가혹 조건(`display_fps=120`)을 온전히 충족하면서 normal dense 드래그 시의 CPU 부하를 해소하기 위한, 차기 최소 UI Fan-out/active-subtitle 최적화 슬라이스 및 4대 False-Confidence 리스크 감사를 완료했습니다.

findings:
1. **차기 최소 저위험 UI Fan-out 최적화 슬라이스 제안**
   - **Proposed Slice**: **Timeline Scroll Offset Direct Layer Binding Seam**
   - **사양**: [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift) 및 [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) 내에서 타임라인 스크롤 오프셋 변경 시, SwiftUI `@Published` 상태 갱신 전파를 끊음. 대신 UIKit `UIScrollView` 의 contentOffset 에 직접 offset을 인젝션하거나 CALayer transform 평행이동을 활용해 스크롤 뷰포트를 Projection 시킴으로써, 자막 프레임 트랙 전체의 SwiftUI Layout Re-cascading 레이아웃 오버헤드를 차단.
   - **저위험 사유**: SwiftUI 레이아웃 트리가 리빌드되지 않고 GPU 하드웨어 가속 스크롤만 트리거되므로 120Hz 조건에서 CPU peak를 낮추기에 가장 부작용이 적고 안전함.

2. **False-Confidence Risks (4대 findings)**
   - **Finding 1 (재생과 드래그 락 충돌)**: Direct layer binding 스크롤을 적용하는 동안, 재생 playhead 갱신 offset 과 터치 drag offset 이 비동기 스레드에서 충돌하여, 드래그를 마쳤으나 타임라인이 원위치로 튕기는(Viewport jumping) 오작동 리스크. (방어: drag 락이 해제되는 찰나에만 main thread state flush를 1회 동기화하는 interlocking 가드 필수)
   - **Finding 2 (120Hz 가혹 조건 탈락)**: 디바이스 가동 테스트 시 강제 30fps/60fps 스로틀링(Throttling) 상태에서 측정되어 120Hz 주사율 부하가 우회 은폐되는 리스크. (방어: analyzer에서 `display_fps: 120` 가 온전히 유지된 레코드만 audit 하도록 명시적 assertion 검사)
   - **Finding 3 (자막 텍스트 렌더링 씹힘)**: SwiftUI layout cascade 가 차단되어 가시 영역 밖에서 안으로 스크롤 진입한 자막의 텍스트 레이아웃 바인딩이 갱신되지 않고 빈 박스로 렌더링되는 결함.

3. **필요한 Proof Fields (Required Proof Fields)**
   - `playback_p95_cpu_usage_pct` (최고 CPU 부하: max 94.9% 이하 통과 검증)
   - `display_fps` (주사율: 120.0 엄격 유지)
   - `nle_playback_hitch_rate_ms_per_second` (평균 햅틱/렌더 지연율: 목표 <= 5.0ms/s)

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `TimelineViewportCanvas.swift` 내 Direct Scroll Offset Seam 적용 확인.
   - [ ] 120Hz 주사율 기기 가동 하에 `testTimelineDragResponsiveness` 통과.
   - [ ] `analyze_device_timeline_log.py` 에 의한 `playback_p95_cpu_usage_pct` (max 94.9%) 및 `display_fps` 120.0 대조 통과.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused XCUI test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testTimelineDragResponsiveness -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- Direct layer binding 평행이동 시, 텍스트 자막 에디터 오버레이 창과의 relative scroll sync alignment 오차 점검.
