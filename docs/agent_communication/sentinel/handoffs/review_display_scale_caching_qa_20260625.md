DEX_REVIEW_READY
역할: 서린
범위: P2 displayScale caching candidate
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)

결론:
`updateUIView` 및 `configureDrawableSize` 내부의 `displayScale` (`view.window?.screen.scale`) lookup 비용을 캐싱하려는 최적화는 순수 성능상으로는 이점이 있으나, iPad 멀티윈도우(Split View) 및 외부 모니터(Sidecar/AirPlay) 연결과 같은 런타임 디스플레이 변경 시 화면이 흐릿해지거나(Blur) 스케일이 오인되는 기능적 회귀 리스크(False-Positive)를 안고 있습니다. 따라서 전역 상수 캐싱 대신, `layoutSubviews`나 `windowDidChange` 수준의 명시적 무효화(Invalidation) 트리거가 동반되어야 안전합니다.

findings:
1. ** displayScale 조회 경로의 특징**:
   - `configureDrawableSize(for:view:device:)`에서 매번 `view.window?.screen.scale ?? UIScreen.main.scale`을 조회하며 UIKit 메인 스레드 트래버싱을 유발합니다.
2. **캐싱 시 발생할 수 있는 주요 위험 (QA)**:
   - **외부 디스플레이/Sidecar 이동**: 앱이 고해상도 iPad 화면(scale: 2.0 or 3.0)에서 일반 해상도 외부 디스플레이(scale: 1.0)로 이동할 경우, 캐싱된 스케일을 유지하면 GPU 버퍼가 2~3배 과도하게 잡히거나 반대로 축소되어 화질이 번지는 현상이 발생합니다.
   - **초기 nil window 윈도우 바인딩 지연**: UIView가 최초 생성(`makeUIView`)되거나 초기 `updateUIView`가 실행되는 시점에는 `view.window`가 `nil`일 수 있습니다. 이때 `UIScreen.main.scale`로 잘못 캐싱해버리면, 이후 윈도우가 바인딩되어도 캐시값 오염으로 인해 올바른 스케일을 반영하지 못합니다.
   - **SwiftUI View 재활용 및 Coordinator 공유**: SwiftUI가 뷰 계층 구조를 재평가할 때 Coordinator는 재사용되지만 UIView는 새로 인스턴스화될 수 있어, 캐시 상태가 이전 뷰의 소속 윈도우 스케일로 오염되어 있을 리스크가 존재합니다.

defer:
- **안전한 대안 설계**: 고정된 캐싱 대신, 윈도우 상태 변화 이벤트(`didMoveToWindow`) 또는 UIView의 bounds가 변할 때(`layoutSubviews`) 캐시를 무효화하는 Reactive Invalidation 방식의 결합이 권장됩니다.

덱스 확인 포인트 (Must-run focused tests - 4개):
1. **디스플레이 다이나믹 이동 테스트**: 시뮬레이터 또는 실기기에서 외부 디스플레이 연결 및 앱 윈도우 이동 시 타임라인 렌더러가 올바른 `contentsScale`로 리렌더링되는지 확인 (블러 현상 유무).
2. **iPad 분할화면(Split View) 사이즈 트래킹 테스트**: Split View 크기를 다이내믹하게 드래그하여 조절할 때, 렌더러 스케일 갱신 누락이 없는지 확인.
3. **초기 로딩 시 윈도우 nil 복구 테스트**: 앱 실행 최초 시점에 `view.window`가 늦게 연결되더라도 정상 스케일을 즉시 감지하여 drawableSize를 클램핑하는지 확인.
4. **False-Positive Metric Gate**: CPU 오버헤드 프로파일링 시 `view.window` 탐색 횟수를 감소시킴과 동시에, GPU 리소스 모니터링 상 `contentsScale` 불일치로 인한 픽셀 스케일 왜곡 리포트가 발생하지 않는지 감시.
