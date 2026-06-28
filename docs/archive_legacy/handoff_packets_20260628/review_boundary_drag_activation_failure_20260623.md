DEX_REVIEW_READY
역할: 서린, 한결
범위: Gesture failure on subtitle boundary drag and long press due to simulator touch jitter and layout bounds misalignment
읽은 파일: [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift), [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift), [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
결론: ADOPT

findings:
- **시뮬레이터 Jitter로 인한 롱프레스 오동작**:
  - `TimelineInputOverlayView.swift`의 `touchesMoved`에서 드래그 시작 전 미세한 터치 움직임(travel) 거리가 `10pt`를 초과할 경우 롱프레스 대기 타이머(`activeBoundaryLongPressWorkItem`)를 취소합니다.
  - 시뮬레이터 환경 및 UITest 구동 시 물리적 터치와 달리 마우스 드래그 시작점에 미세한 떨림(jitter)이 생겨 `travel > 10` 판정이 일어남으로써 롱프레스 자막 경계선 편집 모드(`singleEdgeMove`)가 임의 해제됩니다.
- **레이아웃/줌 상태 시차에 의한 Passthrough 발생**:
  - 타임라인 줌 액션과 제스처 스레드의 상태 불일치(desync)가 있는 경우, `TimelineInputRouter` 내 `boundaryHandleTarget(at:)`이 matching target을 검사할 때 `rect.contains(contentPoint)`가 영역 밖으로 밀려 `nil`을 반환합니다.
  - 이로 인해 오버레이가 터치를 제어하지 못하고 하위 뷰(스크롤 뷰 등)로 통과(`passThrough`)시켜 경계선 드래그 제스처 인식이 무시됩니다.

defer:
- **최소 패치 후보 설계**:
  1. **임계치 완화**: `touchesMoved` 내 롱프레스 취소 travel 거리를 기존 `10`에서 기기 해상도 대응을 고려한 `18pt ~ 25pt`로 조정하여 미세 지터에 강인하게 설계합니다.
  2. **가상 히트박스 패딩 확장**: `TimelineInputRouter.swift` 내 `boundaryHandleTarget(at:)` 메서드의 컨테인먼트 검사 식을 `target.rect.insetBy(dx: -6, dy: -6).contains(contentPoint)` 형태로 변경하여, 줌/레이아웃 미세 정렬 오차 상황에서도 자막 핸들을 확실히 캡처할 수 있도록 보완합니다.

덱스 확인 포인트:
- 시뮬레이터 UITest 상에서 `singleEdgeMove` 제스처를 반복 실행할 때 long press가 중간에 끊기거나 터치가 스크롤 뷰로 넘어가 화면이 횡스크롤되는 버그가 수정되었는지 확인해야 합니다.
