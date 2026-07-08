# [KPD → Dex] 편집모드 렉 근본원인(reset 로그 폭주) 수정 + 튕김(exit 라우팅) 계측

- 기준: origin/main = `1edb6e9` / 01.00.71 (128). 오너 로그 `TaptionLogs20260708222802.txt` 진단.
- 오너 보고: (a) 일반모드는 확실히 빨라짐 ✅ (b) 편집모드 여전히 렉 심함 + 터치패드 이동 중 앱 튕김.
- **정정(매니저 교차분석 반영)**: "튕김"은 크래시가 아니라 **드래그 종료 ~5.3초 후 exit_session 정상
  라우팅**(13:27:48.290 autosave reason=exit_session → :48.291 editor_session_exited → :49.060
  home_exit_requested). 로그 폭주는 **렉의 원인**이고, 튕김은 **어떤 입력이 Exit 액션으로 라우팅**된 것
  (오터치 vs 라우팅 버그 미확정) → 아래 2번 계측으로 다음 재현 때 확정.

## 로그 정량 (01.00.71, 13:27:28~48)

- `input_subtitle_boundary_handle` **3,684건 = 세션 로그의 87%**. 전부 `phase="reset"`,
  `is_touch_active=false`(상태 없는 reset 3,684/3,684 = 100% 쓰레기 로그).
- 발생률: 평상시 12~20/s, **버스트 1,200/s × 3회**(13:27:35/:39/:44), 피크 **1ms에 94~100건**
  (= body 재평가 1회당 ~100개 핸들 각각 로그).
- 각 로그가 `flush: true`(동기 디스크 flush) → 메인스레드 정지. 터치 레이턴시 40~69ms로 밀림 = **렉**.
  (튕김은 별건 — 위 정정 참조. 13:27:48 exit_session 정상 흐름.)
- 참고(개선 실증): `subtitle_static_render_surface_rebuilt reason=geometry` 10→**1**,
  재생 dropped=0 / 59.94fps → 일반모드 개선은 로그로 확인됨.

## 근본 원인 (1줄)

`TimelineDiamondHandleView.swift:680` `BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset`:

```swift
hadInteractionState || !isPlaying   // ← 일시정지면 무조건 true
```

편집모드는 항상 `isPlaying=false` → 터치패드 드래그로 렌더 윈도우가 이동할 때마다 윈도우를 벗어나는
핸들 뷰마다 `.onDisappear → resetInteractionState()`가 **상태가 없어도** `reset` 로그+동기 flush.
밀집 타임라인(핸들 ~100개) × 윈도우 이동 = 1,200 flush/s = 렉 + 튕김.

## 수정 1 — 렉: reset 로그 게이트 (1파일 + 테스트)

- `shouldLogReset = hadInteractionState` — **실제 리셋할 상태가 있었을 때만** 로그.
  재생/일시정지 무관하게 의미 있는 reset은 전부 유지, 상태 없는 3,684건류는 0으로.
- 기존 테스트가 버그 동작을 고정하고 있었음(`paused+무상태 → true` 기대) → 4분면 전체로 교체
  (`SubtitleSegmentEditingPresentationPolicyTests.boundaryHandleLifecycleResetDiagnosticsLogOnlyStatefulResets`).

## 수정 2 — 튕김: exit 라우팅 계측 (오터치 vs 라우팅 버그 확정용)

- `handleExitRequest(source:)`로 UI source 스레딩: ContentView 홈 = `home_menu_exit`,
  에디터 하단 메뉴 = `editor_bottom_menu_exit` (기존 무인자 호출은 `unspecified` 기본값, 테스트 호환).
- 신규 이벤트 `exit_request_routed`: `source` + `is_home_screen` + `is_video_loaded` +
  **`seconds_since_last_explicit_seek`**(드래그 직후 오터치 판정의 핵심 필드).
- `editor_session_exited` / `home_exit_requested`에 `source` 필드 부착
  (`pendingExitRequestSource` 경유, 소비 후 clear).
- 다음 재현 때: `source=editor_bottom_menu_exit` + 직전 seek 수초 이내면 **오터치**(Exit 버튼 실제 활성),
  예상 밖 source/무 routed 이벤트면 **라우팅 버그**로 확정.
- 테스트 2 추가(`exitRequestStampsSourceIntoRoutedAndSessionExitDiagnostics`,
  `homeExitRequestStampsSourceIntoHomeExitDiagnostics`), 기존 exit 테스트 2건 무변경 통과 유지.

## 검증 (Dex)

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:TaptionTests/SubtitleSegmentEditingPresentationPolicyTests -quiet
```
- 추가 focused test: `ContentViewModelTests` exit 4건(기존 2 + 신규 2).
- device proof: 편집모드에서 터치패드로 타임라인 왕복 드래그 → (a) `input_subtitle_boundary_handle`
  reset 로그가 실제 인터랙션 후에만 소수 발생 (b) 렉 체감 개선 (c) "튕김" 재현 시
  `exit_request_routed`의 source/`seconds_since_last_explicit_seek`로 오터치 vs 라우팅 버그 판정.

## 남은 관찰 포인트 (별건)

- 이 수정으로 로그 I/O 폭주는 제거되지만, 렌더 윈도우 이동 시 핸들 뷰 대량 생성/파괴(SwiftUI identity
  churn) 자체는 남음 — 편집모드 렉이 수정 후에도 잔존하면 다음 타깃(핸들 leaf 안정 ID/윈도우 히스테리시스).
- 오터치로 확정되면 후속 후보: 드래그 종료 직후 짧은 그레이스 동안 Exit 활성 억제, 또는 Exit 버튼
  hit target 축소/확인 팝업 — 오너 UX 결정 필요(지시 전 구현 금지).
- 일반모드 추가 가속 = 다크플래그 4종(`AISS_NLE_TEXT_FOCUS_LOD`/`_STATIC_SURFACE_TRANSFORM`/
  `_LOW_ZOOM_LOD`/`_SEGMENT_SURFACE_LAYER`) connected-iPad paired proof 후 default-on이 다음 레버.
