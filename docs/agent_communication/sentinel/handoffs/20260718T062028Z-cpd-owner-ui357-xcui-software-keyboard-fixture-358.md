DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260718T062028Z-cpd
TIMESTAMP=2026-07-18T06:20:28Z

DEX_REVIEW_READY
역할: 크피디
범위: ui357 XCUI software-keyboard fixture and warning fix-forward to 358

읽은 파일:
- AGENTS.md / docs/agent_communication/README.md / docs/handoff/README.md / docs/handoff/DEX_handoff.md
- docs/agent_communication/runtime/cpd/dex-owner-ui357-xcui-fixture-fix-358.md (owner packet)
- ui357 XCUI 증거: owner-ui357-sim-xcui-editmode-20260718T055715Z(.xcresult) + retry, 그리고
  attachments-export의 hierarchy(800805BB / B5222032 / 0A395A8A: panel.subtitle_editor=Editing
  enabled + Keyboard Focused + external_keyboard_layout_contract "hardwareKeyboard 1")
- owner 소스: EditorCanvasView(+Keyboard), EditorCanvasDebugOverrides, PlayheadVisualState
  (TimelineWaveformPlayheadMetrics), EditorWidgetLayout+PadLandscape, SubtitleMultilineTextInputView
  / SubtitleMultilineUITextView(suppressesSoftwareKeyboard 경로), TaptionUITests 두 대상 테스트,
  EditorCanvasDebugOverridesTests

결론: **요청한 3건(test-only software-keyboard override, 스크롤 테스트 stale readiness,
ui357 Swift 6 warning 2건)을 기존 제품 동작 변경 없이 구현·검증했습니다. main = origin/main
= product main `a319f030e`(이 handoff docs 커밋이 origin/main tip), 버전 `01.03.25 (357)` → `01.03.26 (358)`.
generic iOS build PASS(exit 0, warning 0 — ui357 rulerHeight/PadLandscape actor-isolated 경고
소멸 확인), focused unit `EditorCanvasDebugOverridesTests` 5/5 PASS(신규 2건 포함),
validate_version PASS(01.03.26), `git diff --check` clean. 두 XCUI는 시뮬레이터에서
정확히 2건 실행되어 keyboard precondition을 넘어 behavior assertion까지 도달합니다(요청 게이트
충족). 다만 deep device-behavior assertion 2건은 시뮬레이터에서 FAIL했고, 이는 두 테스트가
physical device-contract proof(ui357은 실기기 PASS 이력)라는 성격에서 비롯됩니다 —
authoritative PASS gate는 Dex의 실기기 재실행입니다.**

findings:
- (1)(2) software-keyboard connection contract override:
  - `EditorCanvasDebugOverrides.forceSoftwareKeyboardConnectionContract` 신규 typed flag
    (env `AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT`). scattered env read가 아니라
    기존 override 구조체에 1개 typed 필드로 추가.
  - `EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(coalescedHardwareKeyboardPresent:
    forcesSoftwareKeyboardConnectionContract:)` pure policy를 `isHardwareKeyboardConnected`
    초기 @State가 사용. flag ON이면 GCKeyboard.coalesced 신호를 무시하고 hardware 미연결로 보고.
  - `recordHardwareKeyboardActivity(source:)`는 flag ON이면 early-return → GCKeyboardDidConnect +
    physical UIPress fallback이 더는 hardware 모드로 승격하지 않음. flag OFF(=production 기본)에서는
    코드 경로/값 변화 0.
  - 메커니즘 확인: isHardwareKeyboardConnected → `\.suppressesSoftwareKeyboardForHardwareKeyboard`
    environment → `SubtitleMultilineUITextView.suppressesSoftwareKeyboard` → `inputView`가 빈
    suppression view 대신 정상 소프트키보드. flag ON → suppress=false → 소프트키보드 등장.
  - override는 두 대상 테스트에만 주입:
    `testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext`,
    `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`.
- (3) 스크롤 테스트 stale readiness:
  - `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`의
    `screen.editor`(`.contain` 컨테이너, 편집중 미노출) readiness를 안정 계약
    `panel.subtitle_editor` value CONTAINS "Editing enabled"로 교체(zoom-editability 테스트가 쓰는
    동일 패턴). keyboard-hide-count / virtualization / row-transfer assertion 전부 유지.
  - 시뮬 재실행에서 이 신규 readiness 게이트는 PASS(편집 활성 감지 정상) → 원인이던 stale query 해소.
- (5) Swift 6 cross-actor warning 2건:
  - `TimelineWaveformPlayheadMetrics`(PlayheadVisualState.swift)에 `nonisolated` 부여. 멤버는 전부
    immutable `static let` + pure 함수라 안전하며, 같은 파일의 형제 metric 타입(PlayheadVisualState,
    TimelinePlayheadBadgePlacement)이 이미 `nonisolated`인 컨벤션과 일치. layout 값 변화 0.
  - `EditorWidgetLayout+PadLandscape.swift`의 nonisolated 코드가 rulerHeight/rulerDividerHeight를
    참조하던 두 경고가 generic build에서 소멸(warning: 총 0).

시뮬레이터 XCUI 재실행 (hardware keyboard OFF, iPad Pro 11" M5 booted):
- xcresult: ios/Reports/TestResults/cpd-ui358-xcui-editmode-20260718T061359Z.xcresult
- 실행 2 / reach-behavior 2 / deep-behavior FAIL 2:
  - test1 `...RapidNext`: keyboard precondition 통과(`keyboard=true`), cursor-left/right 탭 +
    end-diamond 드래그 후 키보드 유지 통과, rapid-next 루프 진입까지 도달. FAIL 지점은 line 3424
    `Rapid next should advance across multiple subtitle inputs`(visitedTextInputIDs.count < 3).
    debug: 활성 timeline text input이 `field.subtitle_timeline_text.1`에서 `button.video.nextCut`
    탭으로 advance하지 않음(editorValue=nil, textInputs=[field.subtitle_timeline_text.1, row.subtitle_segment.1]).
    ui357이 next 내비게이션을 special widget → `button.video.nextCut`(main transport)로 옮긴 계약이며,
    real-player(DISABLE_PLAYER=0) 시크/컷 전진이 시뮬레이터에서 편집 타깃을 옮기지 못하는 것으로 보임.
  - test2 `...ScrollVirtualizes...`: 신규 panel readiness(Editing enabled) 통과 후 line 3589
    `row.subtitle_segment.1` 미존재로 FAIL. 장문(subtitle_editor_scrollbar_long.srt, 20 subtitle)
    편집 진입 시 첫 행이 초기부터 virtualize되어 있을 가능성(short-fixture row-tap 테스트는 정상).

defer:
- 두 XCUI의 deep device-behavior assertion(test1 nextCut 편집-타깃 traversal, test2 장문 스크롤
  virtualization + row.1)은 owner 승인 scope(software-keyboard fixture + readiness + warning) 밖의
  ui357 제품/시뮬-vs-기기 거동 문제라 제품 계약이나 assertion을 임의로 약화/수정하지 않았습니다.
  두 테스트는 명시적 physical device-contract proof이고 ui357이 실기기 PASS 이력을 가지므로,
  Dex 실기기 재실행이 authoritative PASS gate입니다. owner 패킷 item 4의 게이트("reach the behavior
  assertions"/"behavior assertion까지 도달")는 시뮬에서 충족했습니다.
- 로컬 device build/install/실기기 XCUI: 역할 계약상 build/compile/test/device는 Dex 소유.
- 기존 dirty ledger(prior session의 handoff.md 편집 + 20260718T051019Z 패킷)는 보존/포함만 하고
  내용 되돌리지 않았습니다. `kpd-main` 비접촉.

덱스 확인 포인트:
1. product main `a319f030e`에서 generic build(warning 0 재확인) + focused
   `EditorCanvasDebugOverridesTests` 5/5.
2. 지정 iPad(실기기, hardware keyboard 미연결)에 `01.03.26 (358)` 설치·readback
   = `com.taption.app 01.03.26 (358)`.
3. 두 대상 XCUI를 실기기에서 재실행 — override(`AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT`)는
   실기기에서 이미 참인 상태를 강제하는 no-op harm이며, deep behavior(nextCut 편집-타깃 전진,
   스크롤 virtualization + row-transfer)가 실기기에서 PASS/FAIL인지 회신.
4. 실기기에서도 deep behavior가 FAIL하면 두 테스트 body(내비게이션 대상/스크롤 대상 가정)를
   owner와 재조정할 대상으로 승격.
