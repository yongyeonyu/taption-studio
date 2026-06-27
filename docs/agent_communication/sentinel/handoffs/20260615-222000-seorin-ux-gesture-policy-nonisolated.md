DEX_REVIEW_READY
역할: 서린
범위: UX policy nonisolated warning cleanup review only
읽은 파일:
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
- [SubtitleEditorTapGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorTapGesturePolicy.swift)
- [SubtitleSegmentSliceGesture.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentSliceGesture.swift)
- [SubtitleBoundaryHandleVisualPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryHandleVisualPolicy.swift)

결론:
`TimelineTrackpadGesturePolicy`, `SubtitleEditorTapGesturePolicy`, `SubtitleSegmentSliceGesture`, `SubtitleBoundaryHandleVisualPolicy` 계열의 정책 객체들은 내부 가변 상태를 가지지 않는 순수 연산 static namespace 및 pure value type(enum/struct)입니다. 이들 선언부와 메서드에 `nonisolated`를 마킹하는 것은 문법적으로 중복(redundant)이자 불필요하며, 데이터 레이스 예방에 직접적인 실익은 없습니다. 다만, 인자(Parameters)들을 순수 값 타입(CGPoint, CGSize, UUID, TimeInterval 등)으로 제한하는 경계가 견고하므로 현재 런타임 레이스 리스크는 극히 낮습니다.

findings:
1. **값 타입(struct/enum) 자체의 nonisolated 마킹의 문법적 무의미성**:
   - `SubtitleBoundaryHandleVisualPolicy.swift` 내부의 `nonisolated struct SubtitleBoundaryHandleRGB` 및 `nonisolated enum SubtitleBoundaryHandleKind` 처럼 값 타입 정의 자체에 `nonisolated`를 선언한 구조가 발견되었습니다.
   - **분석**: Swift Concurrency 스펙상 값 타입 자체는 액터 격리(Actor Isolation)를 가질 수 없으며 복사 전송 안전성(`Sendable`)으로만 격리 경계를 넘나듭니다. 따라서 선언부 자체에 `nonisolated`를 붙이는 것은 컴파일 경고와는 하등 무관한 완전 중복 코드입니다.
2. **Static Namespace와 nonisolated static 메서드 중복**:
   - `TimelineTrackpadGesturePolicy` 등은 static 상밀도 연산만을 수행하는 네임스페이스로, 어차피 global actor 격리가 없어 nonisolated context로 동작합니다. 여기에 `nonisolated static func`를 기재하는 것은 무의미합니다.
3. **향후 View/UI 결합 시의 리스크**:
   - 만약 이 정책 헬퍼들이 뷰의 상태(예: GestureRecognizer의 state, `@MainActor`로 격리된 View 속성)를 직접 파라미터로 주입받거나 접근하게 될 경우, `nonisolated` 우회 플래그가 붙어 있으면 컴파일러가 액터 격리 붕괴 및 race condition을 감지하지 못하는 사각지대가 형성될 수 있습니다.
   - **대책**: 제스처 입력값(translation, points 등)의 원시 값 타입들만 인자로 받아 결정하는 **Pure Functional input/output** 설계를 엄격히 고수하여 결합도를 끊어내야 격리 경계가 안전합니다.

defer:
- `SubtitleBoundaryHandleVisualPolicy` 내의 metrics 상숫값(visibleWidth, touchTargetSize 등)을 dynamic 뷰 바인딩이나 기기별 dynamic scale에 연동하는 metrics 리팩토링은 v01.00.08 이후의 테마/기기 최적화 로드맵으로 이관(defer)합니다.

덱스 확인 포인트:
- 값 타입 선언부 및 static 네임스페이스 헬퍼에 오용/혼용된 `nonisolated` 접두사는 가독성을 떨어뜨리고 컴파일러의 격리 도메인을 모호하게 만들 수 있으므로, 향후 clean-up 시 전면 제거하여 코딩 표준을 맞출 것을 권장합니다.
