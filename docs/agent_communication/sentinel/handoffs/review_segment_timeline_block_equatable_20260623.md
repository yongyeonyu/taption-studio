DEX_REVIEW_READY
역할: 한결
범위: SegmentTimelineBlockView Equatable isolation candidate
읽은 파일: [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
결론: REJECT (비채택 권고)

findings:
- **Text Focus / draftText Commits 리스크**: `SegmentTimelineBlockView`는 내부에 다수의 `.onChange` 블록을 기반으로 포커스 상태(`isTextFocused`, `suppressesTextFocusAcquisition`)와 텍스트 편집 생명주기(`draftText`)를 동기화하고 있습니다. `Equatable`로 인해 뷰가 캐시되면 외부 포커스 트리거(`focusedEditingSegmentID`)의 상태 감지 및 `flushPendingTextCommit()` 호출 시점이 비동기적으로 지연되거나 유실되어 작성 중이던 자막이 commit되지 않는 데이터 유실 위험이 매우 높습니다.
- **Surface Pan 및 기하 정보 리스크**: 타임라인 드래그/패닝/스크롤 및 줌 시, 뷰는 `contentStartX`, `displayWidth` 등 다수의 실시간 기하학적 파라미터 변화에 의존합니다. 이 파라미터들을 `==` 비교에 포함하면 드래그 중 캐싱 히트율이 0%에 수렴하며 무의미한 비교 비용만 가산됩니다. 반대로 캐싱 성능 향상을 위해 이를 제외하면 패닝 시 자막 블록의 드래그 위치가 화면에서 갱신되지 않고 굳어버리는 layout desync가 발생합니다.
- **Environment 및 테마/설정 갱신 차단**: `editorInterfaceSettings` 환경 변수는 다크모드, 폰트크기, 색상 팔레트 등을 제어하나, SwiftUI `EquatableView`는 `@Environment` 변경을 갱신 트리거로 감지하지 못하므로 설정 전환 시 UI 일관성이 파괴됩니다.
- **Accessibility & Gap Add Taps 동기화 지연**: 자막 추가 탭 및 accessibility value 갱신 사이클 역시 렌더 패스가 캐싱될 경우 상태 변화가 화면에 즉각 반영되지 않아 갭이 그대로 유지되는 등의 오동작이 발생합니다.

defer:
- Metal 마이그레이션 레인에서의 렌더 성능 향상을 위해서는 SwiftUI 수준의 Equatable 래핑보다, Metal 레이어 단에서 렌더 파이프라인 버퍼 업데이트 주기를 최적화하거나 스크롤 가시 영역 밖의 타일을 재활용/지연 렌더링하는 View-recycling 방식을 우선 적용할 것을 권장합니다.

덱스 확인 포인트:
- UI 회귀 예방을 위해 Equatable 도입은 전면 거부(Reject)하며, 13인치/11인치 60s metric 최적화 시 렌더 트래픽 자체를 분할하는 Seam/Publishing decoupled 구조로 접근해야 합니다.
