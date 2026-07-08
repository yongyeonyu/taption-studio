DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T143845Z-cpd
TIMESTAMP=2026-07-06T14:42:00Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T143845Z-cpd.json

역할: 크피디 (KPD)
범위: external hardware keyboard subtitle edit mode without software keyboard layout action item (read-only review)

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (§`ipad-keyboard-spurious-popup-stuck-dismissal`, live queue order)
- `ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`
- `ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift`
- `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
- `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift` (부분: keyboard frame / avoidance / begin-editing common)
- `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift` (`simulatedKeyboardHeight`)
- grep 확인: `GCKeyboard`/`hasHardwareKeyboard`/`coalesced` 전체 사용처

결론:
- 현재 코드베이스에서 **하드웨어 키보드 감지(`GCKeyboard.coalesced != nil`)는 `TaptionOrientationPolicy` 한 곳에서만** 쓰이고, orientation mask 결정에만 관여합니다. edit-mode 진입 / text-focus 획득 / keyboard-avoidance layout 경로 어디에도 HW 키보드 인지가 없습니다. 즉 요청 기능(HW 키보드 연결 시 edit 진입에서 soft keyboard/avoidance layout 억제)은 **아직 미구현이며 새 훅이 필요**합니다.
- 이 요청은 dismissal 버그가 아니라 **owner가 명시한 HW-키보드 워크플로우 UX 설계 변경**입니다. 기존 `ipad-keyboard-spurious-popup-stuck-dismissal`(스스로 뜨고 안 닫히는 soft keyboard 버그)과 intent가 다릅니다. → **별도 신규 action item**으로 열되, owner 파일이 겹치고 기존 항목의 "hardware-keyboard navigation must not regress" 조항과 직접 충돌 위험이 있으므로 cross-link 권장.
- KPD는 read-only이고 UI/UX 결정 권한이 없으므로(계약 §Hard Boundaries), 아래는 구현이 아니라 owner/덱스 판단용 review/draft입니다.

findings:
1. Soft keyboard가 뜨는 실제 지점: edit 진입이 `beginSubtitleTextEditingCommon`(EditorCanvasView+Keyboard.swift:824~) → `scheduleDeferredSubtitleEditTextFocus`(70ms deferred, `SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds`) → `SubtitleMultilineTextInputView.updateUIView`가 `isFocused`에 반응해 `becomeFirstResponder()`(SubtitleMultilineTextInputView.swift:114~) 호출하는 흐름입니다. 여기에 HW 키보드 분기가 전혀 없습니다.
2. Avoidance layout은 `keyboardHeight`가 구동합니다(EditorCanvasView+SubtitleSegmentEditMode.swift:113~ `subtitleSegmentsKeyboardLiftedFrame`, threshold `height > 80`). 문제는 앱이 **직접 합성 높이를 강제**하는 경로가 많다는 점입니다: `keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)` (=320) — updateKeyboardHeight(EditorCanvasView+Keyboard.swift:488,514,617,721,776 등), `preserveKeyboardForLockedEditingIfNeeded` 경로. 실제 HW 키보드는 iOS가 작은 assistant bar frame(<80)만 emit하므로 원래는 avoidance가 안 떠야 하는데, 이 **합성 lift가 HW 키보드에서도 패널을 밀어올릴 수 있습니다.** 이게 "layout이 뜬다"의 유력 원인입니다.
3. "노란색 선택 + 커서 깜빡임"은 두 상태의 합입니다: 노란색은 `.editingTimeline(segmentID:)` editorMode(선택/편집 시각 상태, first responder와 무관), 커서 깜빡임은 UITextView가 first responder일 때만 생깁니다. 따라서 목표는 "first responder를 피하는 것"이 아니라 — HW 키보드 입력·커서를 위해 first responder는 **유지**하되 — soft keyboard 표시와 합성 avoidance lift만 억제하는 것입니다. (HW 키보드 연결 상태에서 `becomeFirstResponder()`는 full soft keyboard를 올리지 않고 assistant bar만 띄웁니다.)
4. Required behavior 초안: `hasHardwareKeyboard = GCKeyboard.coalesced != nil`일 때 (a) edit 진입 즉시 노란색+커서 상태 진입(현 deferred focus 유지 가능), (b) `keyboardHeight` 합성 lift(`simulatedKeyboardHeight` max 강제)를 skip해 avoidance layout이 뜨지 않게, (c) 필요 시 assistant/shortcut bar까지 정리(`inputAssistantItem` leading/trailing groups 비움)로 캔버스를 깨끗하게. HW 키보드 미연결이면 현행 `becomeFirstResponder` + avoidance lift 경로를 **그대로** 유지.
5. Owner 파일 후보(겹침 주의): `EditorCanvasView+Keyboard.swift`(keyboardHeight 합성 lift 게이팅), `KeyboardNavigationOverlayPolicy.swift`(lift/simulatedKeyboardHeight 정책), `SubtitleMultilineTextInputView.swift`(focus/assistant bar), `SubtitleEditModeCoordinator.swift` / `EditorCanvasView+SubtitleSegmentEditMode.swift`(진입 시퀀스), 감지 재사용은 `TaptionOrientationPolicy.swift`의 `GCKeyboard` 및 이미 있는 `GCKeyboardDidConnect/Disconnect` observer.
6. Preserve-intentional 회귀 방지: 억제는 반드시 `GCKeyboard.coalesced != nil`로만 게이팅. mid-session connect/disconnect는 기존 `GCKeyboardDidConnect/Disconnect` 알림(TaptionOrientationPolicy.swift:39~50)에 편승해 상태 갱신. LOCK/continuous editing, subtitle editor transfer, boundary-drag preservation, `<< / >>` fast vertical navigation(keyboard retention)은 HW-경로에서도 커서/입력이 살아있어야 하므로 first responder는 유지(억제 대상은 soft keyboard/avoidance lift뿐)임을 명시.

proof gates (제안, 구현 시):
- 실기기 iPad + 실제 외장 키보드(Magic Keyboard 또는 Bluetooth) 연결 상태에서: edit 진입 시 노란색 선택 + 커서 깜빡임이 즉시 뜨고, soft keyboard/avoidance lift가 뜨지 **않음**을 캡처. (시뮬레이터 Cmd-K "Connect Hardware Keyboard"는 GCKeyboard 근사치일 뿐 완전 proof 아님 — AGENTS의 device-proof 우선 원칙 적용.)
- 대조군: 외장 키보드 **미연결** 상태에서 동일 진입 시 기존대로 soft keyboard + avoidance lift가 정상 동작함(회귀 없음).
- mid-session: edit 중 키보드 disconnect 시 soft keyboard 경로로 복귀, connect 시 억제 경로 진입.
- 기존 `ipad-keyboard-spurious-popup-stuck-dismissal`의 dismissal proof와 keyboard-retention(`<< / >>`) 회귀 없음 재확인.
- 회귀 근거는 `ios/Reports/Automation/*-input.jsonl`의 `keyboard_frame`/`text_focus`/`input_text_navigation_lifecycle` phase와 최신 iCloud TaptionLogs를 우선.

defer:
- 실제 구현/patch, 최종 검증, ACTION_ITEMS.md 신규 항목 등재, device proof 수집은 덱스/owner 영역(KPD read-only, UI/UX 결정 불가).
- 새 항목을 `ipad-keyboard-spurious-popup-stuck-dismissal` 하위로 병합할지 vs 독립 항목으로 열지 최종 결정은 owner.
- assistant/shortcut bar까지 숨길지(순수 캔버스) vs assistant bar는 허용할지 UX 판단 보류.
- 실제 device 세션 로그 부재(현 세션에서 TaptionLogs 페이로드 미확보) — 원인 3번(합성 lift) 확정은 device 재현 로그로 검증 필요.

덱스 확인 포인트:
1. 신규 독립 action item으로 열지, 기존 `ipad-keyboard-spurious-popup-stuck-dismissal`에 sub-scope로 붙일지 판정.
2. finding 3의 설계 해석(“first responder는 유지, soft keyboard/avoidance lift만 억제”)이 대표님 의도와 일치하는지 owner 확인 — 특히 커서 깜빡임 요구가 first responder를 전제하는 점.
3. finding 2의 합성 `simulatedKeyboardHeight` lift가 HW 키보드 layout 상승의 실제 원인인지 device 재현 로그로 최종 확정.
4. assistant/shortcut bar 억제 범위(UX 결정) 및 억제 게이팅을 `GCKeyboard.coalesced`로만 한정하는 정책 승인.
5. proof를 실기기 외장 키보드로 잡을지, 시뮬레이터 근사치 허용 범위 지정.
