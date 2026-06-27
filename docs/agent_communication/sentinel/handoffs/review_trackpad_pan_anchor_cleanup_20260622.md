DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: TimelineTrackpadView pan anchor cleanup
읽은 파일:
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)

결론:
- `TimelineTrackpadView` 내부 `navigateTrackpadLikeGlobalCanvas` 함수에 존재하는 guard 조기 리턴 버그로 인해, 프레임 변위 없이 릴리즈(`finished = true`이면서 `lastNotifiedFocusFrame == targetFrame`)될 때 `panGlobalCanvasAnchor`가 `nil`로 롤백되지 않는 심각한 앵커 잔존(Stuck) 현상이 발견되었습니다.
- 이를 해결하기 위해 `finished` 플래그 체크를 guard문 위로 끌어올리거나 `finishPan` 함수 내부에서 직접 `panGlobalCanvasAnchor = nil`을 처리하는 앵커 클린업을 추가하고, `.onDisappear` 시점에 잔여 앵커 상태를 일괄 소거하는 생명주기 가드를 확보해야 합니다.

findings:
1. **동일 프레임 릴리즈 조기 리턴에 의한 앵커 누수 (Anchor Leak via Guard-Return)**
   - `guard finished || lastNotifiedFocusFrame != targetFrame else { return }` 분기 처리로 인해, 제자리에 가깝게 손가락을 떼었을 때 조기 리턴이 발생하여 하단의 `panGlobalCanvasAnchor = nil`이 실행되지 않습니다.
   - 앵커가 메모리에 Stale 상태로 남아, 다음 터치 스크러빙 개시 시점에 전혀 엉뚱한 이전 앵커 프레임 대비 변위 계산이 시작되어 타임라인 뷰포트가 순간적으로 튀는(Viewport Jump) 오작동을 유발합니다.
2. **interactionState 비활성화 및 onDisappear 정리 부재**
   - 부모 뷰가 `interactionState`를 통해 제스처를 막을 때는 앵커가 정리되지만, 뷰가 통째로 사라지는 `.onDisappear` 시점의 명시적 정리가 없어 화면 진출입 시 Stale 데이터에 의한 제스처 좌표 왜곡 리스크가 존재합니다.
3. **PlayheadDetailDragAnchor와의 대칭성 결여**
   - 재생헤드 드래그인 `scrubPlayhead`의 경우 `if finished { playheadDetailDragAnchor = nil }`가 guard 문과 무관하게 함수 초입 및 끝에서 안전하게 격리 정리되고 있는 반면, Global Canvas Pan 앵커만 guard 문 아래에 배치되어 대칭성이 깨져 있습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- `finishPan` 함수가 항상 앵커 해제 책임을 안전하게 소유하도록 `panGlobalCanvasAnchor = nil` 클린업 동작을 제스처 조기 리턴 구문보다 완벽히 우선시하도록 코드를 재배치해야 합니다.
- 타임라인 트랙패드를 미세하게 1픽셀 미만으로 탭-드래그했다가 떼는 조작을 반복한 뒤, 뷰포트 위치 이동이 예기치 않게 튀는 회귀 현상이 완전히 사라지는지 실기기 터치 검증을 수행해야 합니다.
