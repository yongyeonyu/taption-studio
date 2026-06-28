DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: VerticalVolumeSlider delayed interaction end token
읽은 파일:
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)

결론:
- `VerticalVolumeSlider`의 지연 종료(`endInteractionSoon()`) 처리가 새로운 드래그 동작 또는 뷰 해제(`onDisappear`) 직후에 stale 상태로 비동기 실행되는 문제를 `volumeInteractionEndSequence` 시퀀스 토큰을 통해 Coalesce한 패치는 안전하고 적절한 아키텍처 보강입니다.
- SwiftUI `@State` 변수를 활용한 시퀀스 비교 방식을 취하고 있어 비동기 클로저의 stale struct 복사본 캡처 오류가 완벽히 예방되었으며, 뷰가 소거된 후 백그라운드 큐에 의한 뷰모델 강제 오염 가능성을 원천 차단합니다.

findings:
1. **SwiftUI @State 변수의 클로저 참조 동작의 안전성 (Closure Reference Safety)**
   - DispatchQueue에 의해 캡처되는 `sequence` 상수와 달리, `@State` 변수인 `volumeInteractionEndSequence`는 런타임에 wrapper 참조를 경유합니다.
   - 따라서 0.2초 후 큐가 실행되는 시점의 최신 시퀀스 번호와 터치 당시 캡처한 `sequence` 번호가 정확하게 대조되어, 중간에 새로운 제스처가 감지되어 `cancelPendingInteractionEnd()`가 불렸을 경우 이전 클로저의 업데이트 구문이 완벽히 무효화됩니다.
2. **뷰 해제 시점의 레이스 컨디션 차단 (Disappear Race Defense)**
   - `.onDisappear` 블록에서 `cancelPendingInteractionEnd()`를 통해 시퀀스 번호를 증가시킴으로써, 뷰 해제 직전에 시도했던 볼륨 변경의 지연 소거 태스크가 0.2초 후에 뒤늦게 불려 상위 VM의 `isInteracting` 바인딩을 재변조하는 오류를 차단했습니다.
3. **볼륨 슬라이더 윈도우 오버레이 통합**
   - `VolumeSliderWindowOverlayManager`의 드래그 생명주기(`onDragEnded`)와도 `finalizeDragDirect()` -> `endInteractionSoon()` 경로가 동기화되어, 윈도우 단의 대리 드래그 시에도 시퀀스가 일관되게 증가 및 롤백됩니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- 볼륨 슬라이더 트랙을 0.2초 미만의 극도로 짧은 간격으로 연속적으로 마구 긁는 수동 기기 테스트를 수행하여, 지연 복구 리셋 큐의 간섭으로 인해 볼륨 인터랙션 하이라이트가 깜빡이거나 드래그 도중 꺼지는UX 회귀가 발견되지 않는지 점검이 권장됩니다.
- 볼륨을 드래그하는 손을 떼지 않은 상태에서 즉각 홈 버튼을 누르거나 백 버튼으로 화면을 탈출했을 때, 뷰 해제 후 백그라운드 스레드에서 렉이나 비정상 상태 갱신이 발생하지 않는지 로그 분석을 수행해야 합니다.
