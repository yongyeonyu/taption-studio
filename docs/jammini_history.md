# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](old/jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.
> #89 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일로 분리하여 보존하고 있습니다.

---

## 🔍 98. release 01.00.16 changed files review (2026-06-25)
- **내용**: `01.00.16 (66)` 릴리즈 전 changed Swift/tests/docs를 대상으로 timeline scrub highlight, portrait touch-widget bottom line, Metal default/perf trace, keyboard hide, version/doc consistency, TestFlight readiness를 `서린` 관점으로 리뷰했습니다.
- **조치 결과**:
  - **검토 결과**: (1) scrub highlight와 portrait bottom-line 지적은 Dex가 이미 반영한 변경 전 기준의 stale finding으로 판정했습니다. (2) keyboard hide의 no-`didHide` freeze 위험은 `explicitKeyboardHideIntentLifetime`로 무한 락은 아니지만 테스트가 부족한 것으로 보아 보강 대상으로 채택했습니다. (3) Metal pixel alignment jitter 가능성은 release validation에서 `TimelineRenderPacketTests`, generic build, TestFlight package proof로 묶고, 향후 iPad artifact가 있으면 performance trace로 재검증하는 residual risk로 분리했습니다.
  - **덱스 판정**: 수정 채택. `EditorTextInputNavigationControllerTests/explicitKeyboardHideIntentExpiresWithoutDidHideNotification`를 추가했고, release 문서와 TestFlight proof를 build `66` 기준으로 갱신했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md)

## 🔍 97. TimelineInputOverlayView/SubtitleFrameTrackView boundary input regression 진단 (2026-06-24)
- **내용**: v01.00.15 release/tag 기준으로 현재 dirty 변경 중 자막 길이 조정, 다이아몬드 조정, singleEdgeMove 자막 이동이 차단되거나 오동작할 수 있는 입력 routing/Metal boundary chrome 차이를 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **비편집 상태 시 타겟 누락**: `SubtitleFrameTrackView`에서 `boundaryInputTargets`를 빌드할 때, 자막 편집 중이 아닐 때(`preservesKeyboardOnTouch == false`)는 다이아몬드/화살표 타겟이 배열에 포함되지 않아, UIKit overlay 활성화 및 SwiftUI 핸들 뷰 unmount 상황에서 터치가 무시되는 결함을 파악했습니다. (2) **singleEdgeMove 롱프레스 취소**: `TimelineInputOverlayView` 내 롱프레스 travel 임계치(`10pt`)가 너무 협소하여 미세 지터에 의해 `singleEdgeMove` 진입이 원천 차단되는 결함을 분석했습니다. (3) **Tolerance 및 캡처 불일치**: `TimelineInputRouter.hitTest`가 28pt tolerance 범위 내로 boundaryHandle을 감지하더라도, 실제 `boundaryHandleTarget(at:)` rect contains 검사를 통과하지 못해 `hasBoundaryInputTarget = false`가 되어 passThrough 관통이 발생하는 정합성 충돌을 확인했습니다.
  - **최적화 대책**: `TimelineRenderPerformanceTuning`의 `defaultUsesUIKitTimelineInputOverlay` 및 `defaultUsesMetalBoundaryHandleChrome` 플래그를 `false`로 되돌리는 rollback 경로를 명시하고, 대안으로 비편집 모드 시 target 상시 탑재, 롱프레스 threshold 완화 및 hitTest/target 판정 일치화 등의 안전한 fix 지점을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_input_regression_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_input_regression_20260624.md)

## 🔍 96. P0 trace foundation hook 안전성 및 테스트 누락 위험 진단 (2026-06-24)
- **내용**: 5대 핵심 타임라인 구성 클래스(TimelineMetalSurfaceView, TimelineRenderPacket, TimelineViewportCanvas, EditorCanvasView, EditorTextInputNavigationController) 내의 P0 trace hook 안전 삽입 위치 및 XCTest 자동화 검증 누락 위험을 `서린` 관점으로 검토하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **TimelineMetalSurfaceView**: `draw(in:)` 내부 buffer rebuild 진입부, 120Hz 루프 block 지터 방지를 위한 async queue 격리 필요성 도출. (2) **TimelineRenderPacket**: `make` 메서드 및 `SegmentPrimitiveCache` 캐시 미스 구역, rate-limiting 없는 logging 시 memory overflow 위험 진단. (3) **TimelineViewportCanvas**: displayLink tick/Hitch 감지 구역, pause 상태 transition 시 로깅 누락 탐지. (4) **EditorCanvasView**: keyboardWillHide/DidHide early guard 후속 지점, `.onDisappear` 시 펜딩 task 취소 누락으로 인한 leak 분석. (5) **EditorTextInputNavigationController**: registration/request phase 결정 구역, 비동기 retention 타이머 다중 arming 시 Data Race(TSAN) 위험 규명.
  - **최적화 대책**: 스레드 안전성(async offloading, log rate-limiting)과 dynamic lifetime 관리를 trace foundation 구현 규칙에 필수로 가미할 것을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_trace_foundation_hooks_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_trace_foundation_hooks_20260624.md)

## 🔍 95. implementation_plan.md 및 optimize.md 내 trace/log 계획 및 동시 적용 기획 (2026-06-24)
- **내용**: 두 성능 설계 문서에 추가할 Metal 최적화, UI tracking, keyboard hide root-cause에 대한 구체적인 로깅 설계 및 동시 실행 매트릭스를 `서린` 관점으로 기획하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Metal 최적화**: 렌더 스킵과 파이프라인 재구성 횟수를 추적하는 `timeline_metal_drawable_skip`, `timeline_metal_pipeline_rebuilt` 이벤트, (2) **UI tracking**: 레이아웃 변화와 boundary drag 생명주기를 트랙하는 `input_trackpad_control_layout`, `input_subtitle_boundary_handle` 이벤트, (3) **Keyboard hide**: registration과 explicit hide lifecycle을 추적하는 `input_text_navigation_lifecycle`, `input_editor_trace` 이벤트를 설계하여 각 owner를 규명하고, UI/UX 간섭 검증 게이트 누락 위험을 분석했습니다.
  - **최적화 대책**: 제스처 트래킹과 드로어블 스킵 로깅은 MainActor/background로 격리되어 **동시 적용 가능**하나, 키보드와 에디터 트레이싱은 view 리빌드와 focus transition 락을 공유하므로 **순차적 검증**이 필요함을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_trace_log_planning_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_trace_log_planning_20260624.md)

## 🔍 94. implementation_plan.md 및 optimize.md 내 UI/UX 간섭 방지 및 순수 성능 개선 항목 분리 기획 (2026-06-24)
- **내용**: 성능 최적화 과정에서 불필요한 UI/UX 변경 및 기능 간섭을 방지하기 위해, 두 성능 설계 문서 내에서 UI/UX 종속 항목과 순수 렌더링 성능 최적화 대상을 `한결` 관점으로 분리하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 경계/다이아몬드/이동 제스처 터치 반응성 및 렌더링 정합성, 키보드 hide 보존 등의 항목은 단순 성능 최적화 시 UI/UX 및 라이프사이클을 훼손할 우려가 높으므로 "동작 변경 금지(Non-Regression) 검증 대상"으로 완전 격리해야 함을 진단했습니다. (2) 순수 성능 개선 대상으로 삼아야 할 P0/P1 계획 항목으로 (P0) 렌더 패킷 및 캐시 무효화 주기 최적화(static geometry rebuild count 조율), (P1) Metal 렌더러 드로어블 스킵 및 프레임 레이트 조율(drawable skip count 및 CPU p95% 최적화)을 도출했습니다.
  - **최적화 대책**: 다음 작업자가 성능 개선 패치를 작성할 때 UI/UX 흐름이나 레이아웃을 직접 변경하지 못하도록 두 분류를 엄격히 제한하고, 성능 및 드랍 프레임 메트릭 수집기 결합도 분리할 것을 handoff로 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_performance_planning_separation_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_performance_planning_separation_20260624.md)

## 🔍 93. Timeline stale chrome & keyboard hide latest iPad logs 분석 (2026-06-24)
- **내용**: 드래그 종료 시점의 빨간/점선 preview chrome 잔상 결함 및 explicit keyboard hide 실행 시 키보드가 재등장하는 stale focus loop 현상을 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Stale Chrome**: 드래그 릴리즈 시 `boundaryDragPreviewFrameRanges`가 즉시 `nil`이 되나, 비동기 모델 업데이트 완료 및 `renderFingerprint`가 갱신되기 전 과도기 렌더 틱에서 `blockCache`가 `renderFingerprint` 일치로 인해 드래그 전 위치의 stale cached collection을 리턴하여 Metal 렌더링에 잔상이 남거나 이전 상태로 튕기는 타이밍 경쟁을 파악했습니다. (2) **Keyboard Hide**: explicit hide 발생 시 `shouldFinalize`가 `false`가 되어 `did_hide_preserved` 상태로 갈 때, `preservedPendingTimelineFocusSegmentID`가 존재해 포커스 재획득 타이머(`preserveRecentTimelineFocusGraceKeyboardCollapse`)가 rearm을 시도하면서 키보드가 다시 올라오는 stale focus loop를 규명했습니다.
  - **최적화 대책**: `blockCache` 비교 키에 `frameRanges == nil` 여부나 preview 만료 토큰을 추가해 stale cache 반환을 막고, explicit hide 인텐트 도중에는 `preservedPendingTimelineFocusSegmentID`를 즉시 소멸시켜 포커스 재획득 타이머 작동을 원천 차단하는 대책을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md)

## 🔍 92. Metal default backend switch 롤백 리스크 및 영속 저장 흐름 검토 (2026-06-24)
- **내용**: Metal default backend switch 작업에 따른 롤백(fallback) 안정성과 런타임 저장(UserDefaults override) 권한 차단 등의 보안 리스크를 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 영속 launch override는 `supportsInternalBuildControls`로 내부/TestFlight 계열에 제한됨을 확인했습니다. (2) SwiftUI fallback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지됩니다. (3) Render-Only Candidate 테스트/launch helper 정리는 기본 Metal 전환 후에도 rollback proof에 사용할 수 있습니다.
  - **최적화 대책**: override 격리와 fallback 확인 포인트는 채택합니다. 다만 handoff의 “기본 backend가 `.swiftui`로 유지된다” 판단은 전환 전 stale 판단이므로 채택하지 않습니다.
  - **덱스 판정**: 수정채택.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md)

## 🔍 91. Taption P0 boundary-crossing stutter and explicit keyboard hide plan (2026-06-24)
- **내용**: boundary drag stutter 및 explicit keyboard hide preservation 결함의 최고 위험 소유자 경로와 focused test 목록을 정리한 handoff 계획을 수립했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `SubtitleFrameTrackView`의 `blockCache` 비교 키에 `frameRanges`가 포함되어 있어 드래그 매 프레임마다 캐시 미스 및 blocks 재작성이 유발되는 stutter 원인, (2) `will_hide` 시점의 text input registration 소멸에도 불구하고 timeline focus reacquisition이 hide를 보존 상태로 락시키는 keyboard hide preservation 원인을 분석했습니다.
  - **최적화 대책**: 캐시 키에서 드래그 시 변동하는 frameRanges를 격리하고, `EditorTextInputNavigationController`에 명시적 hide를 식별/분리하는 예외 처리를 제안했습니다.
  - **덱스 판정**: 수정 채택. Cache-key churn 진단을 반영해 `SubtitleFrameTrackBlockCache`를 안정 base cache + preview frame overlay 구조로 수정했고, explicit keyboard hide 우선순위도 함께 반영했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md)

## 🔍 90. launch/autosave ad-ordering unit failures 테스트 실패 원인 진단 및 대응 제안 (2026-06-24)
- **내용**: 런칭 광고 재귀 호출과 복구 전면 광고 duplicate placement로 인한 유닛 테스트 실패를 진단하고 대응책을 제시했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `onAppear` 시점에 기동된 첫 번째 런칭 광고 Task가 펜딩 중인 상황에서 비동기 premium restore가 완료되어 `applyRemoveAdsStoreKitResult`가 `scheduleLaunch`를 재차 호출할 때, `didAttempt` 플래그 중복으로 인해 `resolveLaunchInterstitialOrdering()`이 실행되어 blocking이 조기 해제되는 문제, (2) 런칭 광고가 완료되지 않은 상황에서 `requestSubtitleAutosaveRecoveryRestore`가 호출되어 중복 광고로 실패 처리된 후 조기 자막 복구가 일어나는 문제를 진단했습니다.
  - **최적화 대책**: `scheduleLaunch` 내부에서 런칭 광고가 이미 동작 중인 경우 조기 해제 분기 진입을 방지하는 가드를 추가하고, 테스트 상에서 `requestSubtitleAutosaveRecoveryRestore` 호출 전 런칭 광고 종료(`completeShow`)를 보장하도록 Rebaseline을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md)

---

> [!NOTE]
> #89 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일에 이관 보존되어 있습니다.
