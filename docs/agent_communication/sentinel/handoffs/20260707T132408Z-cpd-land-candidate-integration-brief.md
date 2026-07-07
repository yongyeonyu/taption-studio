DEX_REVIEW_READY
SOURCE=크피디 (owner-directed executor lane)
TIMESTAMP=20260707T132408Z
범위: land-후보 통합 브리프 (exact test cmd + dirty boundary) — Dex 1차 판정 후속

# Land-후보 통합 브리프 (Dex diff review 보강)

Dex 1차 판정 **전면 수용**. KPD는 P2/STT/dynamic 추가 진행 중단, land 후보 정보만 보강 후 홀드.
공통 test 형태: `xcodebuild test -scheme Taption -project <worktree>/ios/Taption.xcodeproj -destination 'platform=iOS Simulator,name=<Dex sim>' -only-testing:<target>` (worker는 CODE_SIGNING_ALLOWED=NO 사용). `generic/platform=iOS`는 build-for-testing만(실행 X, run엔 booted sim 필요).

## 1. P1 AnyView fence — c03a823df — kpd/perf-anyview-fence
- test: `-only-testing:TaptionTests/EditorWidgetHostConcreteKindTests` (7)
- files: EditorCanvasView.swift(:667-682 호출부만) / EditorWidgetHostView.swift(.concreteKind 모드) / [new] EditorWidgetHostConcreteKindPolicy.swift / [new] EditorWidgetHostLayoutPlan.swift / [new] test
- flag: AISS_EDITOR_WIDGET_HOST_CONCRETE_KIND default off
- dirty boundary: +Widgets/+Keyboard/+Actions/ContentViewModel* 미편집(호출만). STT draft가 EditorCanvasView+Widgets:776/+Popups:890 건드리나 **다른 파일(base vs 확장)**이라 P1과 머지 충돌 없음. 확인 필요 = EditorWidgetHostView.swift 스코프.

## 2. 더블탭 센터링 — 241921600 — kpd/editor-layout
- test: `-only-testing:TaptionTests/SubtitleEditorFocusCenteringPolicyTests` (3)
- files: SubtitleEditorPanelView.swift + [new] SubtitleEditorFocusCenteringPolicy(순수) + [new] test
- dirty boundary: presentation-only. editingSubtitleEditor reason만 즉시 non-animated 센터링, 타 reason 불변. 크직원1 타임라인 경로(beginSubtitleTextEditingCommon)와 다른 surface = 충돌 없음. dark flag 없음(최소 동작).

## 3. P3 harness — b5ce16102 — kpd/perf-proof-harness
- test: `-only-testing:TaptionTests/PlaybackPublishBudgetProofTests` (3)
- files: [new] PlaybackPublishBudgetProofTests.swift (test-only)
- boundary: 모델-발행 fan-out 게이트(P1 proof 아님 — 수용대로). `<=` ceiling, baseline steady0/boundary1/aggregate5/wholeSurface0. 소스 무접촉.

## 4. test-hardening — 73ac4fddc(+ bdcb77e07 docs) — kpd/test-hardening
- test: 5 suites 53 — `-only-testing:TaptionTests/TimelineMarkerStoreHardeningTests` (+ TimelineRippleEditPolicy/SubtitleSegmentContextMenuPolicy/KeyboardShortcutReference/TimelinePlaybackFollowPolicy Hardening)
- files: 신규 test 5 + [new doc] docs/perf/p1_p2_device_proof_checklist.md
- boundary: additive test/docs only, 소스 0. env once-init flag(usesRippleOnDelete/usesPageJumpFollow) in-process 불가라 정직 제외 기록.

## 5. iPhone scoping — 620bc271c — kpd/iphone-scoping
- test: 없음 (docs-only: docs/planning_queue/iphone_support_scoping.md)
- boundary: docs only. 구현 iP-A(배포활성 pbxproj TARGETED_DEVICE_FAMILY=2 / Info.plist orientation / OrientationPolicy)·iP-D(팝업375pt)=FREE 후보, iP-B=크직원2 조율, iP-C=Dex 경계 확인.

## 6. ★신규 land 후보 (컷 이후): 리사이즈 — 72abe1776 — kpd/keyboard-focus
- test: `-only-testing:TaptionTests/EditorWidgetLayoutTests` (39, 신규 externalKeyboardEditingClampsPlayerResizeOutOfTransportControls 포함)
- files: **EditorWidgetLayout+KeyboardEditing.swift (진짜 소스 fix)** + test
- 수정: keyboardFocused(외장키보드 no-lift) 편집서 큰 resize 시 top panel+waveform이 transport 위로 겹치던 것(owner repro) → maximumTopPanelHeight clamp(waveform.maxY ≤ transport top). **정상 압축 레이아웃 불변 = 겹칠 때만 개입, no-op-otherwise.** soft-keyboard/landscape 브랜치 미변경. dark flag 없음(레이아웃 클램프).
- known failure(정직): 첫 시도서 minimumSegments 130 잘못 예약 → attach invariant 회귀 → 130 제거, waveform.maxY 불변만 걸어 해소. 최종 39 green.
- ★branch 주의: **kpd/keyboard-focus = 키보드 3개(test-only) + 리사이즈(72abe1776, 유일 소스 변경)** 4커밋. 이 브랜치 통합 시 리사이즈가 유일 제품 소스 fix.

## 7. 키보드 3개 — ef4292838/87a055cb4/b95407017 — kpd/keyboard-focus
- test: GlobalKeyboardShortcutResponderFocusAcquisitionTests(5) / KeyboardNavigationOverlayPolicyTests(49) / sub3 stuck-lift(50)
- boundary: **전부 test-only, 소스 0.** code-side coverage 후보(수용). 실제 closure = Dex connected-iPad real keyboard proof(수용).

## HOLD (KPD 추가 진행 안 함 — 수용)
- **P2 SFTV skip(1f0594838)**: land-GO 세트 분리 수용. commit draft/no-land, SFTV=Group E/render proof surface 겹침 → Dex 별도 보류 review. KPD 미진행.
- **STT exposure(270f724)**: hold. seam 대상 = `WhisperRecognitionBackendCatalog`의 currentPrimaryProofPassed/releaseCandidateEligible(read-only 노출 시 highTierProofExposed 한 줄 wiring) + 액션 가드 `ContentViewModel+WhisperMenuRecognition.swift:106`(Dex 존) + +Widgets/+Popups 편집 승인. 승인 전 KPD 미진행.

KPD 상태: land 후보 정보 보강 완료, 전 워커 홀드. Dex land/proof/seam 회신 대기.
