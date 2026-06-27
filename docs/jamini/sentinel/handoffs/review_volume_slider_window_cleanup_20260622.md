DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: Volume slider window gesture removal cleanup
읽은 파일:
- [VolumeSliderTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VolumeSliderTrackView.swift)
- [VolumeSliderWindowOverlayManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VolumeSliderWindowOverlayManager.swift)

결론:
- `VolumeSliderTrackUIView`와 `VolumeSliderWindowOverlayManager`에서 뷰 제거(`willMove(toWindow: nil)`, `uninstall`) 시 각각 `isPanningSlider`와 `isDraggingOverlay` 세션 플래그를 명시적으로 초기화하고, 제스처 변경/종료 시점의 가드문을 강화한 패치는 stale 제스처 상태가 뷰 해제 후 뷰모델에 늦게 전파되는 사이드 이펙트를 안전하게 차단하는 적절한 방어 코드입니다.
- 이 변경은 UI 레이아웃의 동작 변형을 주지 않고 오직 오작동(stuck state) 복구만 보강하므로, TestFlight/App Store 배포 전에 즉시 승인 및 병합이 가능합니다.

findings:
1. **윈도우 직접 주입 제스처의 생명주기 관리 필요성**
   - clipsToBounds 우회를 위해 `UIWindow`에 제스처 리코그나이저와 오버레이 뷰를 직접 등록하는 비표준 구조를 사용하므로, 뷰 해제 시점에 이들의 자원을 완전히 해제하지 않으면 앱 전역의 터치 인터랙션을 방해하거나 윈도우 메모리 누수를 발생시킵니다.
   - `willMove(toWindow: nil)` 및 `uninstall()` 시점에서 물리적 제스처 인스턴스를 윈도우에서 안전하게 `removeGestureRecognizer`하고 플래그를 `false`로 롤백하도록 구성하여 라이프사이클 일관성을 확보했습니다.
2. **isDraggingOverlay 가드문 추가의 안정성 효과**
   - `.changed` 및 `.ended` 시점에 `guard isDraggingOverlay else { return }`를 배치함으로써, 뷰가 이미 `uninstall()`되어 해제되었음에도 윈도우 OS 단에서 지연 전달될 수 있는 stale pan 틱이 실행되어 뷰모델의 볼륨 값을 변조하는 레이스 컨디션을 예방했습니다.
3. **iPad Split View / Multi-window 대응 리스크**
   - `UIApplication.shared.connectedScenes`를 순회하며 `keyWindow`를 스캔해 오버레이를 얹는 윈도우 탐색 방식은, iPad 다중 창 모드(Split View) 사용 시 윈도우 스냅샷 매핑 렉으로 인해 슬라이더 좌표와 터치 리코그나이저 좌표가 엇갈릴 리스크가 존재합니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- iPad Split View 환경에서 비율을 변경하거나 Slide Over로 화면 배치를 급격히 바꾼 후에도 볼륨 조작 시 뷰포트나 볼륨 슬라이더 터치 타겟이 비정상적으로 유지되는 상황이 없는지 실기기 검증이 요구됩니다.
- 볼륨 드래그를 진행 중인 채로 화면에서 벗어났을 때, 윈도우 오버레이가 완전하게 `uninstall` 처리되고 `isDraggingOverlay` 상태가 복구되어 다른 일반 버튼들의 탭 동작을 마비시키지 않는지 전역 터치 정합성 테스트를 권장합니다.
