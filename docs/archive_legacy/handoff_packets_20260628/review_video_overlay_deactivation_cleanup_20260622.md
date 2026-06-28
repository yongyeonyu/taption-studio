DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: VideoWidgetKeyboardPreservingTouchOverlay deactivation cleanup
읽은 파일:
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)

결론:
- `VideoWidgetKeyboardPreservingTouchOverlay` 내 `TouchView`가 계층에서 분리되거나 비활성화(`isActive = false`)될 때, 미완료된 키보드 보존 터치 세션을 안전하게 종료(`endTouchIfNeeded`)하도록 보강한 패치는 stuck touch에 의한 키보드 포커스 잠김 버그를 예방하는 올바른 개선안입니다.
- `removeFromSuperview()`와 `willMove(toWindow: nil)`의 연쇄 호출로 인해 중복 클린업 트리거가 발생하지만, `endTouchIfNeeded()`가 `guard isTouchActive` 가드를 통해 철저히 멱등성(Idempotency)을 보장하고 있어 이벤트 중복 발송 등의 오작동 리스크는 없습니다.

findings:
1. **계층 분리 시 키보드 보존 상태 누수 방지**
   - 비디오 패널을 터치하여 키보드를 유지(Preserving)하고 있는 상태에서 뷰가 제거되거나(WillMove, RemoveFromSuperview) 플래그가 꺼질 때, `endTouchIfNeeded()`가 강제 트리거되어 상위 뷰모델의 `onKeyboardPreservingTouchEnded()`가 안전하게 호출됩니다.
   - 이를 통해 키보드 복구 카운터의 불균형이 해소되고, 뷰 전환 후 키보드 레이아웃이 굳어버리거나 포커스가 영구 차단되는 stuck touch 회귀를 원천 방지합니다.
2. **중복 호출 구조와 가드 설계 (Idempotency Audit)**
   - `removeFromSuperview()`가 실행되면 내부적으로 `willMove(toWindow: nil)`가 차례로 자동 트리거되므로, `cancelActiveTouchForDeactivation()`이 2회 연속 수행됩니다.
   - 하지만 `endTouchIfNeeded()` 초입에서 `isTouchActive` 플래그를 체크해 즉시 가드 리턴하고 상태를 `false`로 닫기 때문에, 두 번째 호출은 실질적으로 아무 작업도 하지 않고 0ms 만에 리턴됩니다.
3. **UI/UX 대면 영향 없음**
   - 사용자 터치 흐름 상의 시각적 컴포넌트나 레이아웃 물리 좌표 연산을 수정하지 않고, 오직 내부 이벤트 릴리즈 복구 시점만 보강하므로 일반 UI 사용성 상의 부작용(Side Effect) 우려가 없습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- `endTouchIfNeeded()` 내의 `onTouchEnded()` 콜백이 단 1회만 안전하게 발송되는지 기기 자동화 UI/UX 테스트를 통해 중복 전파 리스크가 없는지 최종 모니터링이 필요합니다.
- 자막 텍스트 입력창이 포커싱되어 키보드가 올라온 상태에서 비디오 화면을 탭-홀드한 채로, 뒤로 가기 또는 타임라인 다른 영역의 편집 해제 동작을 동시에 유발했을 때 키보드가 올바르게 닫히는지 stuck 상태 복구 테스트를 권장합니다.
