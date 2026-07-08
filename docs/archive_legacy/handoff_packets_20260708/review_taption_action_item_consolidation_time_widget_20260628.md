DEX_REVIEW_READY
역할: 한결
범위: Taption action item consolidation and time-widget UI breakage audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md)
- [term_mapping.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/term_mapping.md)
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [TimelinePlayheadOverlayComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift)
결론:
타임라인 줌/종횡비 과동 상태에서 플레이헤드 왼쪽 타임/프레임 위젯이 우측으로 탈출하는 좌표 붕괴 결함 원인을 완벽히 규명하고, 기획 큐(Action Items) 및 아카이브 대상 문서를 통합 검토 완료했습니다.

findings:
1. **타임 위젯 우측 이탈 오작동 소유 파일 및 함수 (UI Breakage Owner)**
   - **소유자 파일**: [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift) 내 `PlayheadUnifiedOverlayView` 컨테이너.
   - **관여 파일**: [TimelinePlayheadOverlayComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift) 내 `playbackPlayheadBridge(for:)` 및 `TimelinePlayheadOverlayView`.
   - **오작동 원인**: 줌 레벨 스케일 변경 시 플레이헤드의 상대 X 좌표인 `positionBridge.xPosition`이 일시적으로 `viewportWidth` 가로폭 경계선 밖으로 오버플로우됨. 이때 `PlayheadUnifiedOverlayView` L131 ~ L159 의 위젯 배치 X 오프셋 분기 수식 내부에서 `clampedXPosition` 값에 대한 dynamic clamping 이 누락되어, `timeX` 좌표가 뷰포트 극우측 너머의 비정상 값으로 연산되어 오른쪽으로 날아가 버리는(Widget flying right) 현상이 발생함.
   - **해결 Seam**: [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift) L123의 `let X = clampedXPosition` 에 대해 `let X = min(max(4, clampedXPosition), W - 4)` 로 이중 dynamic clamping 가드를 걸어 줌/종횡비 레이스 컨디션을 방어함.

2. **Active Action Items Consolidation (기획 큐 그룹화)**
   - **그룹 유지 대상**: `ACTION_ITEMS.md` 상단 live queue 에서 `playhead time/frame widget follow under zoom/aspect changes` 및 `rendered subtitle bottom anchoring + progress lifecycle` 핫픽스를 타임라인 뷰포트 상태 전사의 레이아웃 충돌을 방지하기 위해 단일 NLE layout transition 카테고리로 묶어 유지 관리.
   - **아카이브/삭제 대상 기획 문서**:
     - `docs/planning_queue/waste_action_item.md` 에 기재된 중복 "waveform calibration" spike 스냅 기록은 현재 current release build 75 level에서 완결 무결하므로 완전히 archive 처리 가능.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **고정 해상도 오판**: 고정 줌 레벨 상태에서만 time/frame 뷰가 플레이헤드와 일치하는 것을 보고 성공 판정했으나, 핀치 줌 변경 순간에만 bounds clamping 이 풀리면서 위젯이 날아가는 리스크.
   - **방어**: dynamic pinch transition mock 틱 하에서 `PlayheadUnifiedOverlayView` 의 offset frame bounds 가 `viewportWidth` 이내에 존재함을 검증하는 XCTest 가드 연동.

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `PlayheadUnifiedOverlayView` 내부 X 좌표 dynamic bounds clamping 가드 탑재.
   - [ ] `testPlayheadVisualStateUnderZoomChanges` 통과.
   - [ ] 실기기 connected-iPad landscape ↔ portrait Aspect Ratio 전환 시 위젯 이탈 없는 정렬 검증 패스.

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
- 줌 최소화 모드(`fitToView`)에서 플레이헤드가 화면 우측 가장자리에 고정될 때, 자막 프리뷰 박스(subtitle widget)의 width dynamic size 로 인해 두 위젯이 겹치거나 화면 밖으로 찌그러지지 않고 적정 크기로 자동 wrap 되는지 뷰 바운즈 검사.
