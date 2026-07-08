DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T144827Z-cpd
TIMESTAMP=2026-07-06T14:51:55Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T144827Z-cpd.json

역할: 크피디 (KPD)
범위: restore vanished external keyboard input scenarios action item (read-only review / scoping only)

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (live queue order + §`ipad-keyboard-spurious-popup-stuck-dismissal` + §`hardware-keyboard-inline-subtitle-edit-mode`)
- `docs/agent_communication/sentinel/handoffs/20260706T143845Z-cpd-external-hardware-keyboard-subtitle-edit-mode-wi.md` (직전 KPD 핸드오프)
- `ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift` (전체)
- `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift` (전체)
- `ios/Taption/UI/Release/EditorCanvasView.swift` (overlay 마운트/`globalKeyboardShortcutOverlay`/키보드 closure 배선, 740~960)
- `ios/Taption/UX/Release/TimelineRenderClock.swift` (`TimelineRenderSpinePolicy`)
- grep: `GlobalKeyboardShortcutView`/`EditorTextInputNavigationController`/`KeyboardRetention*`/`SubtitleMultilineUITextView` 인스턴스화 지점, `EditorCanvasView(` 마운트, render-spine 배선

결론:
- **삭제 회귀가 아니라 기능 회귀다.** 외부 키보드 인프라는 코드베이스에 그대로 살아있고 현행 트리에 여전히 배선돼 있다: `EditorCanvasView`는 `ContentView.swift:393`에서 정상 마운트되고, 루트 body 오버레이로 `KeyboardRetentionResponderView`(`EditorCanvasView.swift:766`), `globalKeyboardShortcutOverlay`(`:772` → `GlobalKeyboardShortcutView` `:925`)가 landscape/portrait 공통 경로에 붙는다. `pressesBegan` arrow/repeat, space keyCommand, F2, Tab, Ctrl+Delete, Shift/Alt boundary 조정 로직도 `GlobalKeyboardShortcutResponder`에 온전하다. → 복구 대상은 "코드 재작성"이 아니라 **first-responder 획득/이벤트 라우팅 회귀의 원인 규명**이다.
- **최근 render-spine 커밋은 기본 경로 원인이 아닐 가능성이 높다.** `TimelineRenderSpinePolicy.defaultIsEnabled = false`(env `AISS_NLE_RENDER_SPINE` gate)이고 spine은 `TimelineViewportCanvas` 하위에만 들어간다. 사용자 기기 세션에 env가 세팅돼 있지 않다면 spine은 후순위 가설.
- **별도 신규 회귀 항목을 여는 것을 권장한다** (`hardware-keyboard-inline-subtitle-edit-mode`에 병합 금지). 근거: HW-inline 항목은 "soft keyboard/avoidance lift 억제"라는 **신규 UX 기능**이고, 이번 건은 soft-keyboard 텍스트 모드까지 포함한 **기존 출하 동작 전체의 회귀 복구**다. intent·proof(회귀 클로저 vs 신규기능 proof)가 다르다. 다만 owner 파일이 겹치고 상호작용이 크므로 cross-link 필수.
- KPD는 read-only·UI/UX 결정 불가(계약 §Hard Boundaries). 아래는 owner/덱스 판단용 scope draft이며 원인 미상 회귀이므로 재현/로그 우선(§Debugging Discipline).

findings:

1. **복구해야 할 정확한 시나리오 세트** (babe25c39 + `UX_KEYBOARD_PENCIL_BEHAVIOR.md` + 현행 HelpLanguage 기준, 두 모드로 분리):
   - Segment/timeline edit mode (`editorMode.isEditing == false`, GlobalKeyboardShortcutResponder 경로): Space 재생/일시정지, F2 텍스트 편집 진입, Ctrl+Delete 선택 삭제, Left/Right 프레임 스텝+repeat, Up/Down 자막행 이동+repeat, Shift+Left/Right 시작 조정, Ctrl+Left/Right·Alt+Left/Right 끝 조정, Tab 경계 정렬, Escape 편집 종료.
   - Editor text mode (`isEditing == true`, `SubtitleMultilineUITextView.pressesBegan` + `EditorTextInputNavigationController` + `KeyboardRetentionUITextField` 경로): Shift+Enter 줄바꿈, Enter 커밋, Up/Down 자막행 간 이동+repeat, Left/Right 커서 이동.
   → 복구 게이트는 이 항목별 체크리스트로 잡아야 하고, "키보드가 된다/안 된다" 단일 판정으로 닫으면 안 된다.

2. **회귀 원인 후보(경쟁 가설 ≥3, 재현 전 확정 금지):**
   - H1 (유력) first-responder 기아: `GlobalKeyboardShortcutResponder`, `KeyboardRetentionUITextField`, 텍스트 입력 뷰가 모두 `DispatchQueue.main.async { becomeFirstResponder() }`로 FR을 경쟁한다(`GlobalKeyboardShortcutView.swift:36-47`, `KeyboardRetentionResponderView.swift:19-33`). 타이밍/순서 변화나 새 경쟁 responder로 **어느 뷰도 FR을 못 잡는 상태**가 되면 모든 key가 소실. 판별: 기기 로그에 `input_keyboard` `began`/`repeat_started` phase가 아예 안 찍히는지.
   - H2 호스트가 key window responder chain 밖: 오버레이 호스트가 sheet/fullScreenCover/새 facade 아래로 들어갔거나, `TimelineViewportCanvas` 하위 새 UIView가 FR을 가로챔. 판별: 모달 present 여부 + `isFirstResponder` 상태.
   - H3 `editorMode` 상태머신 회귀: `updateUIView`가 `isEditing`일 때 global responder를 resign(`:41-47`)하는데, 텍스트 경로가 FR을 다시 못 잡으면 어느 쪽도 안 됨. 판별: `editorMode` 전이 vs FR 로그.
   - H4 (후순위) `AISS_NLE_RENDER_SPINE` 활성 기기에서 spine UIView가 pressesBegan을 소비. 판별: env 세팅 여부.
   → cheapest-first: 최신 iCloud `TaptionLogs-*.txt` + `ios/Reports/Automation/*-input.jsonl`의 `input_keyboard`·`text_focus`·`input_text_navigation_lifecycle` phase로 H1/H3을 먼저 가른 뒤 device 재현.

3. **owner 파일 후보:**
   - `ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift` (segment-mode 단축키 responder + FR become/resign 게이팅)
   - `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift` (retention FR 경쟁)
   - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift` (register/route/retention 상태)
   - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift` / `SubtitleMultilineUITextView.swift` (텍스트모드 `pressesBegan`, focus)
   - `ios/Taption/UI/Release/EditorCanvasView.swift` (오버레이 마운트, `editorMode.isEditing` 전달, closure 배선)
   - `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`, `EditorCanvasView+Keyboard.swift` (모드/키보드 경로)
   - `ios/Taption/Core/Common/Help/HelpContent.swift` (동작 변경 시 Help 동기화)

4. **관련 테스트(회귀 재현/락킹 후보):** `ios/TaptionTests/UI/GlobalKeyboardShortcutResponderTests.swift`, `ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift`, `ios/TaptionTests/UI/SubtitleMultilineTextInputViewTests.swift`, `ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift`. 이들은 대부분 컨트롤러/뷰 단위라 **FR 경쟁·오버레이 마운트 회귀는 잡지 못한다** — 이게 회귀가 unit green인데도 발생하는 이유의 유력 후보. 복구 시 오버레이 마운트/ FR 획득을 검증하는 통합/host 레벨 테스트 gap을 항목에 명시 권장.

5. **`hardware-keyboard-inline-subtitle-edit-mode`(no-software-keyboard-layout-lift)와의 위험한 상호작용:**
   - 신규 요구를 "first responder resign / 텍스트 focus 억제"로 구현하면 **finding 1의 텍스트모드 시나리오(Up/Down 행 이동, 커서, Enter 커밋)를 그대로 재-회귀**시킨다. 직전 KPD 핸드오프 finding 3과 동일: 억제 대상은 soft keyboard 표시 + 합성 `simulatedKeyboardHeight` avoidance lift 뿐, first responder는 유지.
   - 따라서 **순서 위험**: 복구(이번 항목)를 먼저 닫고 그 위에 HW-inline 억제를 얹어야 한다. 반대로 하면 두 항목이 서로의 proof를 깬다. 두 항목의 device proof 로그(`keyboard_frame`/`text_focus`/`input_text_navigation_lifecycle`)를 공유하도록 cross-link.
   - HW-inline의 "hardware-keyboard navigation must not regress" 조항 + `ipad-keyboard-spurious-popup-stuck-dismissal`의 dismissal 강제 경로가 이번 복구와 직접 충돌 후보(강제 resign이 단축키 responder를 죽일 수 있음).

proof gates (제안):
- 재현 우선: 실기기 iPad + 실제 외장 키보드로 두 모드 각각에서 finding 1 시나리오를 눌러보고, 최신 iCloud `TaptionLogs-*.txt`(공백경로 보존 `find` 명령)와 `ios/Reports/Automation/*-input.jsonl`에서 `input_keyboard` began/repeat, `text_focus`, `input_text_navigation_lifecycle` phase 유무로 H1/H3 판별.
- 복구 후: 항목별 device 체크리스트(segment-mode 10종 + text-mode 4종) 각각 통과 캡처. 단일 "키보드 됨" 판정 금지.
- 회귀 재발 방지: 오버레이 마운트 + FR 획득을 커버하는 host/통합 테스트를 최소 1개 추가(현 unit이 놓친 층).
- 시뮬레이터 Cmd-K "Connect Hardware Keyboard"는 국소 근사치로만 허용, device proof 우선(AGENTS device-proof 원칙).
- HW-inline / stuck-dismissal 두 인접 항목의 proof 회귀 없음 동시 재확인.

defer:
- 실제 원인 확정·patch·최종 검증·device proof 수집·ACTION_ITEMS.md 신규 항목 등재는 덱스/owner (KPD read-only).
- 신규 슬러그(예: `restore-external-keyboard-input-regression`) 및 live-queue 삽입 위치·우선순위 owner 결정.
- 실기기 세션 로그 부재로 H1~H4 확정 불가 — 재현 로그 필요.
- HW-inline 억제와 복구의 구현 순서 확정(권장: 복구 선행)은 owner 판단.

덱스 확인 포인트:
1. 별도 신규 회귀 항목으로 열지(권장) vs `hardware-keyboard-inline-subtitle-edit-mode` 하위 scope로 붙일지 판정.
2. 복구 시나리오 세트(finding 1: segment-mode 10종 + text-mode 4종)가 대표님이 말한 "예전에 되던 전부"와 일치하는지 owner 확인.
3. 원인 미상 회귀이므로 patch 전 device 재현 로그로 H1(FR 기아)/H3(editorMode resign) 우선 판별 승인.
4. no-software-keyboard-layout-lift 요구를 first responder 유지 전제로만 구현(텍스트모드 재회귀 방지)한다는 경계 승인 + 복구 선행 순서 승인.
5. FR 획득/오버레이 마운트를 검증하는 통합 테스트 gap 보강 여부(현 unit green인데 회귀 발생한 층).
