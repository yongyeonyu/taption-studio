DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T150435Z-cpd
TIMESTAMP=2026-07-06T15:07:50Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T150435Z-cpd.json

역할: 크피디
범위: external keyboard regression first-responder instrumentation design (read-only)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md → `restore-external-keyboard-input-regression` (L718-783)
- ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift (전체)
- ios/Taption/UI/Release/KeyboardRetentionResponderView.swift (전체)
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift (전체)
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift (L1-1260 부분)
- ios/Taption/UI/Release/EditorCanvasView.swift (overlay 마운트 L680-980)
- ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift (focus/register 구간)
- ios/TaptionTests/UI/GlobalKeyboardShortcutResponderTests.swift

결론:
현재 로그로는 네 가설(FR starvation / overlay host not mounted / editorMode resign / retained-spine interception)을 **구분할 수 없습니다.** 핵심 공백은 `GlobalKeyboardShortcutResponder`가 마운트·window attach·becomeFirstResponder 결과·resign을 **전혀 로깅하지 않고**, 오직 실제 press가 도착했을 때만 `input_keyboard`를 남긴다는 점입니다. 즉 "키가 안 먹는다"는 증상은 항상 `input_keyboard` 이벤트의 **부재**로만 나타나서 A/B/C가 동일하게 보입니다. 또 "누가 first responder를 쥐고 있는가"를 알려주는 probe가 없어 D(retention 필드가 FR을 가로챔)와 A(아무도/시스템 뷰가 쥠)도 구분 불가입니다. 아래 5개 이벤트/필드만 추가하면 단일 세션 로그로 결정표가 닫힙니다. render-spine은 timeline 전용(TimelineRenderClock/Viewport)이라 키보드 기본 경로 원인이 아니며 `AISS_NLE_RENDER_SPINE=1` 세션에서만 배제 확인하면 됩니다.

findings:

1) 관측 공백 (구분 불가의 원인)
- `GlobalKeyboardShortcutView.updateUIView`(L35-48)와 responder `didMoveToWindow`(L89-96)는 `becomeFirstResponder()`의 **반환값을 버립니다**. resign(L98-101)도 로깅 없음. → A(FR 획득 실패)와 C(isEditing=true라 의도적 resign)와 B(window==nil이라 skip)가 로그상 동일하게 "input_keyboard 없음"으로 수렴.
- FR 소유자 조회 probe 부재. controller에는 `keyboardRetentionTextFieldIsFirstResponderForDiagnostics`, `activeTextViewIsFirstResponderForDiagnostics`(L812-826) 진단 접근자가 이미 있으나 shortcut responder 경로에서 호출되지 않음 → D 판별 불가.
- `KeyboardRetentionUITextField`는 `isKeyboardRetentionActive && !hasAnyActiveTextInputRegistration`일 때 FR을 취득(controller L1024-1041)하고 `insertText`/`deleteBackward`를 소비(뷰 L65-71). 이 필드가 FR을 계속 쥐면 segment/timeline 모드에서도 press가 shortcut responder의 `pressesBegan`으로 오지 않고 텍스트로 흡수됨 = "retained-spine interception". 이 상태를 direct로 남기는 이벤트 없음.

2) 추가할 정확한 log event/field (narrowest)

  a. event `input_keyboard_responder_lifecycle` (신규, `GlobalKeyboardShortcutResponder`에서 발행)
     - phase: `made` | `window_attached` | `window_detached` | `become_attempt` | `resign_attempt` | `dismantled`
     - fields: `window_attached`(bool), `can_become_first_responder`(bool), `was_first_responder`(bool), `become_first_responder_result`(bool, become_attempt 시), `resign_first_responder_result`(bool, resign_attempt 시), `is_editing`(bool), `editor_mode`(string), `skip_reason`(string: `no_window`|`already_first_responder`|`is_editing`|"")
     - 발행 지점: `didMoveToWindow`, `updateUIView`의 become/resign 분기, `dismantleUIView`.

  b. GlobalKeyboardShortcutView에 `editorModeDescription: String` 입력 1개 추가 → responder가 resign 시 `editor_mode`를 기록 (C 판별: editorMode가 예상치 못하게 `.editing`이면 shortcut responder가 정당하게 resign된 것).

  c. event `input_first_responder_probe` (신규) — `pressesBegan` 진입 시와 `become_attempt` 시 1회 발행
     - fields: `shortcut_responder_is_first_responder`(bool), `retention_field_is_first_responder`(bool), `active_text_view_is_first_responder`(bool), `is_keyboard_retention_active`(bool), `is_editing`(bool), `resolved_owner`(string: `shortcut`|`retention_field`|`text_view`|`none_or_system`)
     - controller의 기존 진단 접근자 재사용(신규 상태 없음).

  d. 세션 1회 env capture — `handleEditorCanvasAppear`에서 기존 lifecycle 이벤트에 `render_spine_enabled`(bool, `AISS_NLE_RENDER_SPINE=="1"`) + `hardware_keyboard_present`(bool, GCKeyboard.coalesced != nil) 필드 추가. D-renderspine 배제/확인과 하드웨어 키보드 존재 증빙.

  e. `input_text_navigation_lifecycle`에 이미 있는 `is_keyboard_retention_active`/`keyboard_retention_text_field_is_first_responder`(controller L1163,1170)는 그대로 활용 — c와 상호 대조로 D 확정.

3) 결정표 (단일 iPad 세션 로그로 판정)
- B overlay host not mounted: `input_keyboard_responder_lifecycle`에 `made`는 있으나 `window_attached` 없음, 또는 become_attempt `skip_reason=no_window`. lifecycle 이벤트 자체가 전무하면 EditorCanvasView 미마운트.
- A first-responder starvation: `window_attached=true` + `is_editing=false`인데 `become_first_responder_result=false` (또는 true지만 probe `resolved_owner=none_or_system`, retention/text_view 모두 false).
- C editorMode resign: 증상 시점에 `is_editing=true` + `resign_attempt`/`resign_first_responder_result=true` + `editor_mode`가 editing surface. → editorMode가 왜 editing으로 잘못 들어갔는지가 진짜 원인.
- D retained-spine interception: probe `resolved_owner=retention_field` + `is_keyboard_retention_active=true`, `input_keyboard` began 부재이면서 `input_text_navigation_lifecycle`가 retention FR 유지. (render-spine 변형은 `render_spine_enabled=true` 세션에서만 고려.)

4) focused test seam (host/integration guard — ACTION_ITEMS remaining action 4 충족)
- 순수 단위: `GlobalKeyboardShortcutResponder`에 `func evaluateFocusDecision(isEditing:hasWindow:)` 형태의 순수 결정 함수를 seam으로 노출 → become/resign/skip 결정을 UIKit window 없이 assert (기존 `GlobalKeyboardShortcutResponderTests` 확장). isEditing false→true→false 전이별 결정 검증(C 회귀 가드).
- 호스트 통합: `UIWindow`에 `UIHostingController(EditorCanvasView 축소 fixture)`를 붙여 `!isEditing`이면 shortcut responder가 실제 responder chain에서 `isFirstResponder==true`, `isEditing`이면 retention/text 경로로 넘어가는지 assert (B+A를 시뮬레이터 레벨에서 잡는 첫 가드; 기존 pure responder 테스트는 device chain 증명 못 함).
- interception seam: controller가 `isKeyboardRetentionActive && retention field FR`인 상태를 만든 뒤, probe의 `resolved_owner` 계산 함수를 순수 함수로 뽑아 `retention_field`로 판정되는지 assert (D 회귀 가드).

5) 연결 iPad 실외장 키보드 proof 체크리스트 (real Magic/BT keyboard, 시뮬 Cmd-K 불가)
- 사전: 키보드 물리 연결 → 세션 appear 로그에서 `hardware_keyboard_present=true`, `render_spine_enabled` 값 확인. iCloud/app-container 최신 `TaptionLogs-*.txt` 우선.
- segment/timeline 모드 각 route별로 대응 `input_keyboard`(phase began/repeat_started) + probe `resolved_owner=shortcut` 확인:
  · Space play/pause · F2 text edit · Ctrl+Delete delete · Left/Right frame step & repeat · Up/Down row move & repeat · Shift+Left/Right start · Ctrl(또는 Alt)+Left/Right end · Tab boundary align · Escape edit exit.
- editor text 모드 각 route: Shift+Enter newline · Enter commit · Up/Down row transfer & repeat · Left/Right cursor — 대응 `input_text_navigation_lifecycle`/`input_text_focus` 및 cursor_moved 필드 확인.
- 각 실패 route는 위 결정표 필드(window_attached/become result/resolved_owner/is_editing/editor_mode)로 A/B/C/D 라벨을 붙여 기록. 단일 "키보드 됨" 결과 불가(gate #1). 로그 필수 필드: `input_keyboard`, `text_focus`, `input_text_navigation_lifecycle`, editor-mode, FR acquire/release, hardware-keyboard state — 위 a~e로 모두 커버.

defer:
- 실제 코드 수정/패치 적용, 최종 device repro·root-cause fix (덱스 owner).
- render-spine 내부 심층 분석: `AISS_NLE_RENDER_SPINE=1` 세션 로그가 나오기 전까지 보류(기본 경로 원인 아님).
- `hardware-keyboard-inline-subtitle-edit-mode`(별도 item)의 layout-lift/soft-keyboard 억제 동작 — 본 회귀 복원 이후 레이어링.
- `inputAssistantItem` 정리 등 UI 변경은 owner 미요청이라 미포함.

덱스 확인 포인트:
- (해석 확인) 요청의 "retained-spine interception"을 keyboard-retention 히든 필드의 FR 가로챔으로 해석했습니다. render-spine(timeline) 의미였다면 env=1 세션 로그 필요 — 방향 확인 부탁드립니다.
- 신규 이벤트 a~c와 `input_first_responder_probe` 도입 시 InteractionDiagnosticsLogger 볼륨 증가 → flush 정책(began/attempt만 flush) 승인 여부.
- GlobalKeyboardShortcutView에 `editorModeDescription` 입력 1개 추가는 view API 변경입니다(마운트 지점 EditorCanvasView.swift L924-936). 최소 침습이나 owner-file 시그니처 변경이라 덱스 판정 필요.
- host 통합 테스트를 기본 배치에 넣을지, 아니면 device proof로만 갈지(시뮬 UIWindow-hosting 테스트 허용 범위) 확인 부탁드립니다.
