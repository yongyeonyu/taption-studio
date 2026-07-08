DEX_REVIEW_READY
역할: 한결
범위: Taption action item consolidation and time-widget UI breakage audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
결론:
줌 및 화면 종횡비 변경 시 플레이헤드 하단의 타임/프레임 위젯이 뷰포트 영역을 탈출하여 레이아웃이 붕괴되는 원인 규명 및 action items 정합성 통합 검토를 완료했습니다.

findings:
1. **타임/프레임 위젯 UI 깨짐 결함 원인 (Playhead Widget UI Breakage)**
   - **소유자 파일/함수**: [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift) 내 `TimelineViewportLayout.make(...)` 및 `TimelineViewportPlayheadView` 레이아웃.
   - **병목**: 타임라인 줌 변경 시 `contentWidth`와 `contentOffsetX` 의 갱신 주기 분리(Decoupled race condition)로 인해 1프레임 동안 레이아웃 영역 밖의 튕겨 나간 스크린 좌표가 위젯 X 오프셋에 바인딩되어 UI 프레임이 깨짐.
   - **해결 Seam**: `playheadScreenX` 좌표 산출 연산 초입에서 스크린 가시 경계인 `[0, viewportWidth]` 스판으로 1차 강제 Clamp 적용. 또한 위젯 그리기 앵커 포인트 계산 시 safe area 마진 영역을 absolute offset 에서 auto-wrap 되도록 가드 세팅.

2. **Action Item Consolidation (기획 큐 통합)**
   - `ACTION_ITEMS.md` 상단 live queue에 배정된 줌/종횡비 변경 하에서의 플레이헤드 위젯 무결성 핫픽스 작업을 C103 가시 영역 자막 렌더링 최적화 큐와 유기적으로 동기화 통합 검토하여, 뷰포트 레이아웃의 dynamic transition 틱 중복 리빌드를 우회하도록 결합 설계.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **정적 해상도 오진**: 특정 줌 레벨과 종횡비(iPad Landscape 등) 단일 환경의 static snapshot만 합격하여 무결로 오판했으나, dynamic pinch gesture 기동 중의 프레임 좌표 역전 부작용으로 위젯이 원위치를 벗어나는 리스크.
   - **방어**: dynamic pinch gesture 프레임 시뮬레이션 하에서 playhead widget X 좌표가 가시 스크린 폭을 넘지 않는지 assert 검사 가드 추가.

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `TimelineViewportLayout.make` 내 playhead screen offset clamping 가드 동작 확인.
   - [ ] `testPlayheadVisualStateUnderZoomChanges` (줌 과동 틱 정합성 XCTest).
   - [ ] 실기기 connected-iPad landscape/portrait aspect ratio 변경 시 플레이헤드 위젯의 정렬(alignment) 무결성 확인.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testPlayheadVisualStateUnderZoomChanges -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 타임라인을 극단적으로 축소(fitToView)했을 때 플레이헤드 위젯이 뷰포트 맨 앞/뒤 경계와 접촉 시 패딩 뭉개짐(Clipping margin)이 발생하지 않는지 UI visual inspect 확인.
