DEX_REVIEW_READY
역할: 서린 (QA / Structure Audit)
범위: SubtitleFrameTrackView.swift (2,073 lines) splitting design draft
참고 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
덱스(Codex)의 승인 하에 `SubtitleFrameTrackView.swift`를 1차 쪼개기 대상 파일로 선정하고, 충돌을 방지하며 기능 수정이 전혀 발생하지 않도록 독립 컴포넌트와 확장 영역으로 분할하는 4파일 분할 설계 초안(Design Draft)을 수립했습니다.

findings:
### 1. 분할 폴더 매핑 및 기준
* **분할 대상**: `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
* **분할 파일 구성**:
  1. `SubtitleFrameTrackView.swift` (본체 - 약 600줄로 축소)
  2. `SubtitleFrameTrackView+Cache.swift` (캐시 및 도메인 타입 - 약 180줄)
  3. `SubtitleFrameTrackView+Subviews.swift` (하위 컴포넌트 레이어 뷰 - 약 350줄)
  4. `SubtitleFrameTrackView+Helpers.swift` (연산 및 다이아그노스틱 헬퍼 - 약 400줄)

---

### 2. 파일별 상세 분리 명세 (Review only, No Code Mod)

#### [NEW] [SubtitleFrameTrackView+Cache.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Cache.swift)
* **목적**: 뷰 내부 렌더링 최적화를 위해 사용되는 로컬 캐시 클래스 및 해시 키, 분석 결과 레졸루션 모델 분리.
* **추출 코드 범위**:
  - `SubtitleSegmentRetainedRenderWindowResolution` (struct)
  - `SubtitleSegmentRetainedRenderWindowCache` (class)
  - `SubtitleTimelineStaticTextSourceWindowCache` (class)
  - `SubtitleTimelineDisplayLineCacheKey` (struct), `SubtitleTimelineDisplayLineCacheResult` (struct)
  - `SubtitleTimelineDisplayLineCache` (class)
  - `SubtitleTimelineTextLayoutPass` (struct), `SubtitleTimelineStaticTextSourceResolution` (struct)

#### [NEW] [SubtitleFrameTrackView+Subviews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Subviews.swift)
* **목적**: SwiftUI 바디 렌더링에 참여하는 프라이빗 하위 컴포넌트 레이어 뷰들을 별도 분리하여 메인 뷰 빌드 시간 단축 및 결합도 감소.
* **추출 코드 범위**:
  - `SubtitleFrameTrackDynamicFillOverlayPrimitive` (struct) & `SubtitleFrameTrackDynamicOverlayLayer` (View)
  - `SubtitleFrameTrackLocalizedPlaybackVisualPrimitive` (struct) & `SubtitleFrameTrackLocalizedPlaybackVisualLayer` (View)
  - `SubtitleSegmentMoveInsertionCursorView` (View)
  - `TimelineBoundaryDragCoordinateSpace` (enum)

#### [NEW] [SubtitleFrameTrackView+Helpers.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Helpers.swift)
* **목적**: `SubtitleFrameTrackView`의 private 연산, 폰트/레이아웃 조건문, 복잡한 성능 로깅/메트릭 리포팅 헬퍼 메소드 분리.
* **추출 코드 범위**:
  - `usesAggressivePhoneSegmentSimplification(displayWidth:) -> Bool`
  - `resolvedLongPressSelectionIDs(...) -> Set<UUID>`
  - `staticTextSourceResolution(...) -> SubtitleTimelineStaticTextSourceResolution`
  - `recordStaticRenderSurfaceRebuildIfNeeded(...)`
  - `recordTimelineRenderPacketSampleIfNeeded(...)`
  - `textLayoutPass(...) -> SubtitleTimelineTextLayoutPass`

#### [MODIFY] [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
* **목적**: 기존 파일에서 캐시, 하위 뷰, 헬퍼를 소거하고 `SubtitleFrameTrackView` 메인 바디와 제스처 바인딩 로직만 남겨 가독성을 확보함.
* **보존 코드 범위**:
  - `SubtitleFrameTrackView` 구조체 본체 정의 (프로퍼티 및 `@StateObject`들)
  - `var body: some View` 내부의 `TimelineViewportCanvas` 구조 및 제스처 (`segmentSweepSelectionGesture`, `cancelSegmentSelectionGesture`) 선언 및 바인딩.

---

### 3. False-Confidence & Regression Risks
* **동작 무수정 보증 (Behavior Equivalence)**:
  - 본 분할 작업 시 `internal` 또는 `fileprivate/private` 가시성(Visibility) 제한으로 인해 빌드 에러가 발생할 수 있습니다.
  - 캐시 및 하위 뷰들이 `SubtitleFrameTrackView` 내부 구현의 private 상태에 지나치게 밀착되어 있으므로, 쪼갠 파일 간 가시성은 기본 `internal`로 조율하되 파일 외부에 누출되지 않도록 전용 하위 그룹 디렉토리 구조화를 고려해야 합니다.
  - 리팩토링 진행 시 UI 인터랙션 렉(Latency) 및 스냅 드래그 정밀성 회귀(Regression) 방지를 위해 `BetaDeviceTestRunner` 자동화 테스트를 병행 수행하여 Assertion 위반이 생기지 않는지 확인해야 합니다.

defer: (none)
덱스 확인 포인트:
- 본 초안 설계가 승인되면, 덱스(Codex) 측에서 실제 파일 쪼개기 patch를 생성/검증 후 수정을 반영해주시면 감사하겠습니다.
- **업데이트 파일**: [review_taption_subtitle_frame_track_split_20260701.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_subtitle_frame_track_split_20260701.md) (인덱스 반영 완료)
