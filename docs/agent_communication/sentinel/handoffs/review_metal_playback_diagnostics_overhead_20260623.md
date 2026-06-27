DEX_REVIEW_READY
역할: 한결 (Architecture / State Ownership / Rollback Risk)
범위: Metal playback diagnostics overhead gate
읽은 파일:
- [TimelineRenderDiagnosticsView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderDiagnosticsView.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift) (reference)

결론:
2D Metal Renderer 전환 시 시뮬레이터 프레임 드랍 및 CPU 점유율이 안정화되지 못하는 아키텍처적 핵심 원인은, 매 프레임 `currentFrame`이 갱신될 때마다 투명 진단 뷰인 `TimelineRenderDiagnosticsView`가 무효화(`updateUIView`)되어 불필요한 시그니처 연산을 반복하는 **진단 계측 오버헤드**에 있습니다.
이를 방어하기 위해 프로덕션/릴리즈 빌드 시 Diagnostics 뷰를 렌더 트리에서 완전히 언마운트(unmount)하는 컴파일 플래그/기능 플래그 Seam을 적용하고, 이를 검증하는 유닛 테스트를 배치해야 합니다.

findings:

### 1. diagnostics 계측 오버헤드 및 아키텍처 위험
*   **매 프레임 updateUIView 오버헤드**:
    *   `TimelineRenderDiagnosticsView`는 투명한 `UIView`이지만, 렌더 패킷(`packet`)을 상수로 수신하므로 재생 중(`isPlaying`) 플레이헤드가 움직일 때 매 프레임 `updateUIView` 루프가 돌며 `record` 함수가 평가됩니다.
    *   비록 `record` 내에서 `currentFrame / 30` 버킷팅과 `interval = 2.0` 조건으로 파일 디스크 쓰기 로깅 빈도는 줄이고 있으나, **SwiftUI 런타임단에서 Representable 뷰의 갱신을 준비하고 시그니처 인스턴스를 매 프레임 생성하는 것 자체**가 CPU 병목을 유발합니다.
*   **중복 바인딩 무효화 (Invalidation Loop)**:
    *   `TimelineMetalSurfaceView`와 `TimelineRenderDiagnosticsView`가 동일한 `renderPacket`을 공유할 때, 진단 뷰의 잦은 갱신이 SwiftUI 렌더 트리의 레이아웃 리디스패치와 겹쳐 렌더러 전환 시의 순수 성능 개선 효과를 잠식(False Confidence)시킵니다.

---

### 2. 좁은 패치 (Proposed Patch Seam) 및 owner 파일

*   **owner 파일**:
    *   `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    *   `ios/Taption/UI/Release/TimelineRenderDiagnosticsView.swift`
    *   `ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift`
*   **패치 제안 (Flag Gating)**:
    *   `TimelineRenderPerformanceTuning`에 진단 활성화 정적 플래그(`enableTimelineDiagnosticsLogging = false` 기본값) 신설.
    *   `SubtitleFrameTrackView.swift` L819 주변에서 정적 플래그에 따라 DiagnosticsView를 조건부 마운트하도록 격리:
        ```swift
        if TimelineRenderPerformanceTuning.enableTimelineDiagnosticsLogging {
            TimelineRenderDiagnosticsView(packet: renderPacket)
        }
        ```
    *   `TimelineRenderDiagnosticsSignature` 계산 시 `currentFrame` 평가 요소를 완전히 제거하여, 순수 뷰포트 오프셋 및 주사율 변경 시에만 update가 유효하게 흐르도록 차단.

---

### 3. 검증용 테스트 후보 (Focused Unit Test)

*   **`testDiagnosticsViewUnmountsOnReleaseMode`**:
    *   *검증 포인트*: `TimelineRenderPerformanceTuning.enableTimelineDiagnosticsLogging = false` 일 때 `SubtitleFrameTrackView` 렌더 패킷 내 `swiftUIOverlayNodeEstimate` 노드 개수가 diagnostics 뷰 노드 제외 조건으로 완벽히 통제되는지Assert.
*   **`testDiagnosticsSignatureExcludesPlayheadFrameTicks`**:
    *   *검증 포인트*: 플레이헤드만 움직이고 뷰포트 상태(오프셋, 배율)가 동일할 때 `TimelineRenderDiagnosticsSignature` 결과가 동일하게 유지되어 런타임 시그니처 갱신이 우회되는지Assert.
