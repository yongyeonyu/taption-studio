# 키보드 입력 씬(Input Scenes) — 단일 기준 문서

> **이 문서가 키보드 동작의 유일한 기준이다.** 2026-07-18 오너 확정 스펙(2화면 × 4모드)과
> 구현·검증 트래킹, 과거 키보드 디버깅 이력의 통합본. 키보드 관련 다른 문서와 이 문서가
> 충돌하면 이 문서가 이긴다.
>
> Supersedes: 구 `UX_KEYBOARD_PENCIL_BEHAVIOR.md`(2026-07 통폐합 — 키보드 절은 본문,
> 펜슬 터치 감도 절은 §6으로 흡수 후 파일 삭제), `SUBTITLE_SEGMENT_UX_SCENARIO.md`의 구
> 키보드 닫힘 계약(§"키보드는 Enter 또는 바깥 탭에서만 닫힌다"), 아카이브 패킷들의 미완 제안.

## 1. 모델: 2화면 × 4모드

| | 재생모드 (일반) | 편집모드 (연필) |
|---|---|---|
| **외부 키보드** (`GCKeyboard.coalesced != nil`) | Space 재생·전 단축키 활성. 소프트KB 금지. 센터링 OFF | 커서만(소프트KB 금지). Enter/ESC=저장+완전 종료. 센터링 ON |
| **내부 키보드** (하드웨어 미연결) | 행 탭=선택만. 센터링은 조건부(아래 주석). 소프트KB는 명시적 숨김 전까지 계속 유지됨 | 커서+소프트KB. 소프트리턴=저장+종료(KB 유지 — ⚠️§9 참조). 센터링 ON |
| **홈화면** | 에디터 모드 없음 — 키보드 무관 | |

- 내부 키보드 모드의 "키보드 떠 있음/내려감"은 모드가 아니라 **서브상태**다.
- 코드 표현: 파일은 `ios/Taption/Core/Engine/Policy/EditorInputScenePolicy.swift`,
  실제 타입명은 **`EditorInputScene`**이다(+ 같은 파일 8-27행의
  `EditorSoftwareKeyboardSessionMode`). `EditorInputScene.resolve(
  hardwareKeyboardConnected:hasActiveEditingSession:)` → 4케이스
  `.externalPlayback` / `.externalEditing` / `.internalPlayback` / `.internalEditing`
  + 씬별 규칙 프로퍼티(`allowsSoftwareKeyboard`, `spacePlaysMedia`,
  `allowsActiveSubtitleCentering`, `pencilAction`, `exitKeepsSoftwareKeyboard`).
- **재생모드 센터링 정정(코드 기준):** "재생모드 센터링 OFF"는 무조건이 아니다.
  `EditorCanvasView.swift:669`의 술어는
  `editorInputScene.allowsActiveSubtitleCentering || layoutKeyboardHeight <= 80`이라
  **키보드가 내려간 일반 재생에서는 센터링이 다시 켜진다**(코드 주석: round-2 피드백으로
  복원). 센터링이 꺼지는 것은 "키보드가 떠 있는 비편집 재생"뿐이다.

## 2. 전이 규칙 (오너 확정, 전부 이 표가 기준)

| 이벤트 | 동작 |
|---|---|
| 연필 버튼 / F2 (정지 중) | 편집 진입: 플레이헤드 세그먼트. **갭이면 새 자막 생성 후 편집** |
| 연필 / F2 (재생 중) | **일시정지 후** 편집 진입 |
| Enter · 소프트리턴 | **저장 + 편집 종료**, 소프트KB **유지** (연속 편집용) |
| **연필 재탭** (07-18 최종) | **저장 + 편집 완전 종료 + 소프트KB 숨김**. 소프트KB 숨기기 버튼과 동일 |
| ESC (HW) | 저장 + 완전 종료 |
| 소프트KB 숨기기 버튼 | KB 내림 + **저장 + 편집 종료** |
| **재생 버튼 (편집 중)** (07-18 최종) | **저장 + 편집 커서만 해제 + 즉시 재생**, 편집 세션·소프트KB 유지. 정지 시 플레이헤드 자막에 커서 자동 복원 |
| Space (HW 편집 중) | 공백 입력 (재생은 버튼 또는 종료 후 Space) |
| 편집 중 타임라인/트랙패드 드래그 | **편집 세션·소프트KB 유지**. 드래그 종료 시 플레이헤드 자막으로 편집 대상·커서 동기화 |
| 편집 중 다른 자막 행 탭 | 저장 후 **그 행으로 편집 대상 전환** |
| 일반 모드 행 탭 / 블록 더블탭 | **선택만** (편집 진입 없음, KB 소환 없음) |
| 트랙패드 더블탭 | **완전 제거** |
| 편집 중 HW 키보드 연결/해제 | 편집 유지, KB만 전환 (연결→소프트KB 내림+홀드 종료, 해제→소프트KB 자동 소환) |
| 재생 시작 | 편집 커서 절대 등장 금지. 소프트KB와 편집 세션은 유지 |
| 재생 정지/자연 종료 | 현재 플레이헤드가 속한 자막 세그먼트에 편집 커서 자동 복원 |

**소프트KB 소환 = 연필 편집 진입(HW 미연결) 유일. 사용자 동작에 의한 소멸 =
소프트KB 숨기기 버튼 또는 편집 중 연필 재탭의 명시적 완전 종료뿐이다.** HW 키보드
연결에 따른 시스템 inputView 전환은 별도 하드웨어 상태 변화이며, 재생·정지·드래그·
Enter로는 소프트KB를 내리지 않는다.

### 적용 범위 주석 (07-18 리뷰 C3)
HW 연결 시 소프트KB 금지는 **자막 편집 입력(에디터 행·타임라인 인라인·retention 필드)**에
적용된다. 마커 메모 팝업 같은 모달 텍스트 입력은 시스템 기본 동작(HW 연결 시에도 iOS가
자체 판단)을 따른다 — 필요해지면 같은 억제 심을 확장.

### 팜 리젝션 (07-18 보수화)
펜슬 접촉 후 손가락 무시는 **세그먼트 편집 캔버스에만** 적용(타임라인 뷰포트·랜드스케이프
편집 프레임). 터치패드·행·볼륨·undo 제스처·플로팅 내비 등 내비/크롬 표면은 항상 손가락
허용(무장 신호만 공급). 무시 창 5초→**2초** (`PencilInputPolicy.armingWindowSeconds`).

## 3. 구현 지도 + 진행 트래킹

> 아래 좌표는 **2026-07-29 코드 재대조 기준**이다. 라인 번호는 계속 흐르므로,
> 불일치하면 심볼 이름으로 다시 찾아라(경로는 절대경로 `ios/…` 기준).

| # | 항목 | 핵심 지점 (2026-07-29 재확인) | 상태 |
|---|---|---|---|
| K1 | `EditorInputScene` 신설 (4씬 규칙 테이블 + 테스트) | `ios/Taption/Core/Engine/Policy/EditorInputScenePolicy.swift` — `resolve(...)` 46-57, 케이스 38-44, 규칙 59-103. C-1 이관 확인(원 신설 `UX/Release/` → 현 경로로 rename). 테스트 `ios/TaptionTests/UX/EditorInputScenePolicyTests.swift` | ✅ (⚠️§9-1) |
| K2 | Enter=저장+완전 종료 (ESC와 대칭) | `ios/Taption/UI/Release/SubtitleEditorRowComponents.swift:143-150`, `ios/Taption/UI/Release/SegmentTimelineBlockView.swift:654-658` — `onReturnWithoutShift`가 `flushPendingTextCommit()` + `onKeyboardReturnCommit()`. 후자는 `EditorCanvasView+PrimaryPanelWidgets.swift:139-141` / `EditorCanvasView+TimelineContextFactory.swift:251-253`에서 `commitAndExitSubtitleEditing(...)`으로 결선. blur-only 아님 | ✅ |
| K3 | 소프트KB 억제 심 (커서-온리) | `ios/Taption/UI/Release/SubtitleMultilineUITextView.swift` — `suppressesSoftwareKeyboard` didSet + `reloadInputViews()` 319-329, `inputView` override 337-346, `inputAccessoryView` override 348-356. 동일 심이 `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift:141-179`에도 중복 존재 | ✅ |
| K4 | 합성 키보드높이 320 강제의 HW 게이트 | **정정** — `simulatedKeyboardHeight`는 `EditorCanvasView+Keyboard.swift`에 **없다**. 실제 오너는 `ios/Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift:56`(`= 320`)과 `:68`(HW 게이트 `isHardwareKeyboardActive ? 0 : max(current, simulatedKeyboardHeight)`), 소비 지점은 `ios/Taption/UI/Release/EditorCanvasView.swift:1533, 1597, 1638` **3곳**(구 문서의 6곳/`+Keyboard.swift` 좌표는 전부 오기) | ✅ |
| K5 | 연필 버튼 | **정정** — 연필은 가위가 아니라 **재생 버튼 오른쪽**이다(코드 주석 `SharedEditorBottomMenuViews.swift:996-997`). 버튼 선언 `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift:1081-1093`(`VideoTransportButton` 재사용, `accessibilityID: "button.video.editSubtitle"`). 컨테이너 `FooterVideoTransportControlsView`(:975) 순서: `<<`→`<`→가위→지우개→**재생**→**연필**. F2는 `EditorCanvasView.swift:1164`가 아니라 `ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift:240` + `ios/Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift:126-129`. 연필·F2 동일 핸들러는 확인됨(연필 호출부 `EditorCanvasView+MainMenuWidgets.swift:163`) | ✅ |
| K6 | 편집 진입 핸들러 (일시정지·갭 생성 포함) | `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift:334` — 재생 중 pause 447-450, 갭이면 `onAddSubtitleFromSilenceSegmentReturningID` 후 진입 483-506. 문서에 없던 동작: 399-446의 줌 게이트가 토글을 최대 300ms 지연시킬 수 있다 | ✅ |
| K7 | 트랙패드 더블탭 제거 | `ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift:229` `onTrackpadDoubleTap: { _ in }` (유일한 `TimelineContexts` 생성 지점). 구 문서의 `EditorCanvasView+Widgets.swift:825` 인용은 **삭제** — 그 파일은 269줄이고 더블탭 참조가 없다. 주의: 인식기 자체는 남아 있고(`TimelineTrackpadView.swift:129`), `VideoTimelinePanels.swift:589-592`가 no-op 전에 `dismissPortraitEditingForTouchpadInput()`을 실행하므로 end-to-end 순수 no-op은 아니다 | ✅ |
| K8 | 행 탭=선택만 (더블탭 진입 축소) | `ios/Taption/Core/Engine/Policy/SubtitleEditorTapGesturePolicy.swift` (C-1 이관 확인). 멀티탭 분기 **45-47**: 세션 없으면 `.select`, 세션 중 비-gap이면 `.beginTextEditing` — 무조건 치환이 아니라 **조건부**다. 세션 중 단일탭 전환은 **36-43**. 실제 enum: `SubtitleEditorTapTarget{rowChrome,timeTag,subtitleText}`, `SubtitleEditorTapIntent{none,select,beginTextEditing}`, `SubtitleEditorAccessoryIntent{requestTimeTagEdit,beginTextEditing}` | ✅ |
| K9 | 편집 중 드래그=세션·KB 유지 | 스크럽 진입점에서 retention 유지, 종료 시 플레이헤드 자막으로 대상 동기화 | ✅ |
| K10 | 편집 중 재생=커서만 일시 해제 | `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift:81` — retention/FR 이양 87-93 → `suspendSubtitleEditingCursorForPlayback`(:159) → `beginEditExitKeyboardRetentionHold()`(:186), `editorMode = .keyboardRetained`(187-188). **커서 복원은 이 토글이 아니라** `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift:712-729`(정지 전이에서 `playbackEditingSuspensionID` 소비) | ✅ |
| K11 | 센터링=편집 중에만 | `subtitleListAllowsActiveAutoScroll` — `ios/Taption/UI/Release/EditorCanvasView.swift:669`(구 597-611). ⚠️ 단순 반전이 아니다: `|| layoutKeyboardHeight <= 80`이 붙어 키보드 없는 재생도 센터링한다(§1 주석 참조) | ✅ |
| K12 | 소프트 종료 시 KB 유지 (retention 정식화) | `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift:4`(백킹 `KeyboardRetentionUITextField`:132), 마운트 `EditorCanvasView.swift:1046`. **정정**: `focusDecision`은 이 responder의 것이 아니라 `GlobalKeyboardShortcutResponder.focusDecision(...)`(`ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift:679-710`, 소비 650-669)다 | ✅ (⚠️§9-1) |
| K13 | 문서 통합·모순 제거 | 본 문서로 통합 완료(구 `UX_KEYBOARD_PENCIL_BEHAVIOR.md` 삭제·§6 흡수) + `SUBTITLE_SEGMENT_UX_SCENARIO.md` 구 계약 교체 | ✅ |

## 4. 단축키 표 (구 문서에서 통합, 새 스펙 반영)

**편집모드 (외부 키보드)**: `Shift+Enter` 줄바꿈 · `Enter` **저장+편집 종료** · `ESC`
**저장+편집 종료** · `←/→` 커서 이동.

- 오너 계약: `Shift+Enter`/`Enter`/`ESC` 3개는 코드로 확인됨
  (`ios/Taption/UI/Release/SubtitleMultilineUITextView.swift` — 정책 113-118,
  키커맨드 163-167, 핸들러 742-756; ESC 전역 커맨드 `GlobalKeyboardShortcutView.swift:397`).
- ⚠️ **`↑/↓` 자막 행 이동은 편집모드에서 동작하지 않는다(코드 기준).** 편집 중 텍스트뷰가
  Up/Down을 `moveCursorToDocumentStart()` / `moveCursorToDocumentEnd()`로 소비하고 반환한다
  (`SubtitleMultilineUITextView.swift:620-628`). `onMoveUp`/`onMoveDown`은 선언·결선만 되어
  있고(130-131, `SubtitleMultilineTextInputView.swift:131-135,169-173`,
  `SubtitleEditorRowComponents.swift:151-156`) **호출되지 않는다**. 행 이동은 비편집
  상태에서만 산다(`GlobalKeyboardShortcutView.swift:282-292`, `guard !isEditing`:230).
  → 스펙을 되살릴지 문서를 맞출지는 오너 결정 대기(§9-2).
- `←/→` 커서 이동은 별도 바인딩이 없고 `super.pressesBegan`(`:630`)으로 내려가는
  UITextView 기본 동작이다 — 동작은 맞지만 인용할 코드가 없다.

**재생모드 (외부 키보드)**: `F2`/연필 편집 진입 · `Space` 재생/정지 · `Delete` 자막 삭제 ·
`Ctrl/Cmd+←/→` 시작 시간 ±1프레임 · `Option+←/→` 끝 시간 ±1프레임 (07-18: Shift+←/→ 별칭 삭제).

- 좌표: `F2` `GlobalKeyboardShortcutView.swift:240` · `Space` `:475`(핸들러 `:567`) ·
  시작시간 `:262-264, :272-274` · 끝시간 `:265-266, :275-276`.
- ⚠️ **삭제는 `Ctrl+Delete` 전용이 아니다.** 게이트는
  `modifiers.intersection([.shift, .alternate, .command]).isEmpty`
  (`GlobalKeyboardShortcutView.swift:234-238`)라서 **맨 Delete/Backspace로도 삭제된다**
  (Ctrl은 요구되지 않음). 소비 경로 `:801-802`.
- `Shift+←/→` **시간 조정** 별칭 삭제는 확인됨(조정 분기가 `.control`/`.command`/`.alternate`만
  검사, Shift는 `hasNoRelevantModifiers`:259에서 배제). 다만 `Shift+←/→`가 **비어 있지는 않다**:
  비편집 상태에서는 자막 오버라이트(`:1166-1182`), 편집 중에는 텍스트 선택
  (`SubtitleMultilineUITextView.swift:208-217`).

(1프레임 단위는 원본 FPS 기준. 플레이헤드가 타임라인 양끝 밖이면 첫/마지막 자막 자동 선택 유지.)

## 5. 진단 근거 (2026-07-17~18 로그 + 코드 조사 확정)

- **Enter 후 Space 무반응**: Enter가 blur만 수행(`onReturnWithoutShift: { isTextFocused=false }`)
  — ESC의 `dismissActiveSubtitleEditor` 경로와 비대칭 → `editorMode.isEditing` 잔존 →
  Space 커맨드 미설치 + FR 양보. **좌표 정정(2026-07-29)**: 미설치 게이트는
  `GlobalKeyboardShortcutView.swift:276`이 아니라 **`:418-420`**
  (`guard !isEditingText || isSubtitleSplitPopupPresented || isSubtitleMergePopupPresented`)이며,
  이 guard가 `:475`의 Space `UIKeyCommand` 추가 앞에서 반환한다. FR 양보 쪽은
  `focusDecision` `:687-688`(`isEditing`이면 `.resign`/`.skip`) → `:662` `resignFirstResponder()`.
- **v344 재생 즉시 정지**: 재생 버튼이 세션을 dismiss한 직후 잔여
  `textViewShouldBeginEditing` 콜백이 `beginSubtitleEditorTextEditing`을 다시 호출했고,
  그 진입의 `timeline_user_navigation`이 막 시작된 재생을 일시정지함. 재생 중에는
  suspension ID로 모든 재진입을 차단하고, 정지 전이에만 커서를 복원한다.
- **v344 트랙패드 드래그 중 KB 소멸**: 스크럽 진입점이
  `commitAndExitSubtitleEditing`을 직접 호출해 editor mode와 retention을 해제한 것이
  원인. 스크럽은 세션·retention을 유지하고 완료 시 편집 대상을 동기화한다.
- 검증 로그 이벤트: `input_keyboard_responder_lifecycle`(become/skip, focus 상태),
  `keyboard_frame`(`applied_keyboard_height`, `hardware_keyboard_present`),
  `input_text_focus`(`text_input_lifecycle_id`, 모든 become/resign 시도),
  `input_text_navigation_lifecycle`(`keyboard_lifecycle_id`, retention field 수명주기),
  `input_touch_trackpad*`(`trackpad_surface_lifecycle_id`,
  `preserves_keyboard_at_sequence_begin/now`),
  `playback_active_subtitle_synced`(센터링 게이트),
  `playback_text_focus`(`playback_editing_suspension_id`, suspend/restore).
  - 2026-07-29 재확인: 위 14개 이벤트/필드 문자열은 전부 코드에 실재한다.
  - ⚠️ `trackpad_double_tap_text_entry`(구 "미방출 확인" 항목)는 **코드 어디에도 문자열
    자체가 없다.** 방출될 수 없으므로 이 로그로 한 "미방출 검증"은 공허하다. 회귀
    감시가 필요하면 K7의 no-op 클로저를 소스 테스트로 고정하는 편이 맞다.

§2 팜 리젝션의 `PencilInputPolicy.armingWindowSeconds`는 2026-07-29 재확인:
`ios/Taption/UX/Common/PencilInputPolicy.swift:35`에 `= 2`, 사용처 `:44`. 문서와 일치.

## 6. 애플 펜슬 터치 감도 (구 `UX_KEYBOARD_PENCIL_BEHAVIOR.md`에서 흡수)

아이패드 프로 등에서 애플 펜슬로 정교하게 작업할 때, 하단 재생 조작(플레이백 위젯)
영역이 무반응이거나 오터치되는 문제를 다음 두 가지로 개선했다.

1. **위젯 히트테스트 레이아웃 순서 변경** — 하단 메뉴 바 전체를 차지하는 컨테이너
   `HStack`이 재생 버튼(`FooterVideoTransportControlsView`) 위에 레이어링되어 펜슬의
   미세한 터치 좌표를 가로채던 것을, `ZStack` 내부 선언 순서를 바꿔 재생 버튼들이
   최상단(Topmost)에 오도록 수정. 펜슬 터치가 즉시 재생/정지/프레임 이동 버튼에 전달된다.
   - 2026-07-29 확인: `ios/Taption/UI/Release/Pad/PadBottomMenuBarView.swift`
     (ZStack 106 → 메뉴 HStack 112-126 → transport 128-152, 즉 transport가 나중=최상단),
     `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`(239→240→253, 283→284→295)
     둘 다 동일 패턴. `FooterVideoTransportControlsView` 선언은
     `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift:975`.
2. **클릭 영역 확장** — 각 하단 조작 버튼의 투명한 내부 공간 전체가 펜슬 입력을
   인지하도록 `.contentShape(Rectangle())` 적용. 버튼 중앙부를 약간 벗어나도 정확히
   인식된다.
   - 2026-07-29 확인: `SharedEditorBottomMenuViews.swift:1302`(`VideoTransportButton`
     내부, `.frame(width:height:)` 직후)이므로 연필을 포함한 모든 하단 transport 버튼이
     상속한다. 동일 적용 지점 455 / 804 / 1148 / 1535 / 1617.

편집 표면의 팜 리젝션(펜 사용 중 손가락 무시, §2 "팜 리젝션" 참조)은
`ios/Taption/UX/Common/PencilInputPolicy.swift`가 단일 기준
(C-1 이관 대상이 아니었다 — `Core/Engine/Policy/`가 아니라 `UX/Common/`이다).

## 7. 과거 키보드 이력

과거 조사 문서와 로그는 Git 이력에서만 조회한다. 현재 동작 계약과
실행 가능한 테스트가 이 문서보다 우선한다.

## 8. 남은 결정 / 주의

- `keyboardRetained`의 의미가 "전송/내비 중 임시 보존"에서 "소프트 종료 후 KB 유지"의 정식
  상태로 확장된다(K12). `isEditing`만 보는 게이트와 `isSubtitleEditorTextFocused`만 보는
  게이트의 비대칭(§5)이 재발하지 않도록, 새 게이트는 전부 `EditorInputScenePolicy` 경유.
- 기존 `<< / >>` 내비·전송 중 retention, LOCK/연속 편집, boundary-drag preservation은 편집
  세션 내부 동작이므로 유지. 드래그=종료는 **타임라인/트랙패드 스크럽**에만 적용.

## 9. 문서-코드 불일치 (2026-07-29 감사, 미해결 — 오너 판단 필요)

이 문서의 §1/§2 표는 **오너 확정 계약**이므로 감사에서 임의로 고치지 않았다. 아래는
계약과 현재 코드가 실제로 어긋나 있는 지점이다. **코드는 이 감사에서 수정하지 않았다.**

1. ~~**소프트KB 유지 계약 vs `exitKeepsSoftwareKeyboard`가 항상 `false`.**~~
   **해소 (2026-07-29 오너 확정: "연필이나 키보드 숨기기 누르면 편집모드 종료다").**
   계약이 이기고 코드를 고쳤다. `exitKeepsSoftwareKeyboard`는 이제 내부 씬
   (`internalEditing`/`internalPlayback`) `true`, 외부 씬 `false`다
   (`ios/Taption/Core/Engine/Policy/EditorInputScenePolicy.swift`). 핀은
   `EditorInputScenePolicyTests.internalEditingExitKeepsTheSoftKeyboardAndExternalExitReleasesIt()`가
   **양방향**으로 고정한다(한쪽만 고정하면 반전돼도 통과한다).
   - 소프트KB를 내리는 종료는 **연필/F2 재탭**(`handleEditModeTogglePressed`가
     `keepsSoftwareKeyboardOverride: false`를 명시)과 **소프트KB 숨기기 버튼**
     (`handleSoftwareKeyboardDismissRequestedFromResponder`가 직접 resign)
     **둘뿐**이다. 둘 다 이 프로퍼티를 경유하지 않는다.
   - 씬으로 해소되는 종료(터치 dismiss, HW Enter)만 이 프로퍼티를 읽는다. 실제로
     동작이 바뀐 것은 **내부 씬의 `editing_dismiss_touch`**다(전: KB 내려감 →
     후: retention 홀드로 유지). 화면 위 Return 키는 애초에 종료가 아니라 개행이므로
     (`SubtitleMultilineTextInputView.swift`의 `shouldChangeTextIn` 주석) 무관하다.
   - 호출부 회귀 핀:
     `ios/TaptionTests/UX/EditorKeyboardExitContractSourceTests.swift`.
   - **잔여 판단 해소 (2026-07-29 오너 객관식 답: "탭한 행으로 커서가 옮긴다")**:
     행 탭은 종료-후-재시작이 아니라 **편집 대상 전환**이다. 세션이 살아 있을 때는
     원래부터 그랬고(`SubtitleEditorTapGesturePolicy.intent`가 `.beginTextEditing`
     → `beginSubtitleEditorTextEditing` → `prepareTextEditingTransferIfNeeded`),
     계약 1이 만든 **세션 없는 잔여 홀드 상태**에서도 같도록
     `hasRetainedSoftwareKeyboardFromEditing` 항을 추가했다. 그 항이 없으면
     "키보드는 떠 있는데 행 탭은 선택만 되는" 죽은 상태가 된다.
     전환은 keyboard-preserving 핸드오프를 재사용한다
     (`KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer`).
     텍스트 커밋은 나가는 행의 포커스 상실에서 보장되고
     (`SubtitleEditorRowView`의 `isTextFocused` 변화 → `flushPendingTextCommit()`,
     행 해체 시 `.onDisappear`), 언두는 `onEditText(segment.id, …)` → 
     `updateSubtitleText` → `registerSubtitleEdit` 호출당 1엔트리라 **행마다 별개**다.
   - 남은 예외: **갭 행**과 **시간 태그**는 종전대로 선택/타이밍 편집이다
     (갭에는 편집할 텍스트가 없고, 시간 태그는 별도 컨트롤).
   (§1의 "명시적 숨김 전까지 유지" *메커니즘*은 이전부터 실재했다:
   `EditorSoftwareKeyboardSessionMode.locksVisibilityUntilExplicitDismissal`
   (`EditorInputScenePolicy.swift:24-26`) → 소비 `EditorCanvasView+Keyboard.swift:1868`,
   명시적 숨김 래치는 `beginExplicitKeyboardHideRequest` /
   `isExplicitKeyboardHideSuppressionActive` 약 15개 게이트.)
   - **build 668/669 갱신 (2026-07-30 확인)**: "숨김버튼 눌러도 다시 나온다" 실버그(668) —
     레이아웃 모드가 키보드 높이에서 파생되도록 바뀌면서(668, `33d1b25ec`) 숨김 자체가
     에디터 뷰 분기를 바꿔 포커스된 텍스트뷰를 재생성했고, 재생성된 뷰가 첫 응답자를
     재획득해 다음 숨김 프레스가 "사용자 시작"으로 분류되지 않는 루프가 생겼다.
     `isExplicitKeyboardHideSuppressionActive`(래치 5s + 대기 요청 2s)는 둘 다 클록이
     있는데 편집 세션 자체는 무기한이라, 클록이 만료되면 "세션이 살아있으니 키보드도
     떠야 한다" 로 되돌아가 재소환이 뚫렸다. 669(`33dce6c9d`)가 클록 없는 세션 스코프
     플래그 `withholdsSoftwareKeyboardForEditingSession`을 추가했다
     (`EditorTextInputNavigationController.swift:202`, 무장 `beginExplicitKeyboardHideRequest`
     내부 `:1461`). 소비용 합성 프로퍼티
     `suppressesUnsolicitedSoftwareKeyboardRaise = isExplicitKeyboardHideSuppressionActive
     || withholdsSoftwareKeyboardForEditingSession`(`:210-213`)가 **원치 않는 재소환 경로만**
     막고, 사용자의 명시적 재진입(`resumeTextEditingAfterExplicitKeyboardHide` — 연필/F2,
     `noteUserRequestedTextEditingEntry` — 행/세그먼트 탭)은 이 플래그를 거치지 않고 그대로
     통과한다. `isExplicitKeyboardHideSuppressionActive`(클록형)는 삭제되지 않고 병존한다 —
     여전히 15개 이상 게이트에 남아 있으며 "만료돼야 하는" 경로(예: 의도적 텍스트 편집
     진입)를 계속 담당한다. §1/§2의 "명시적 숨김 전까지 유지" 계약과 "행 탭=편집 대상
     전환"은 이 변경으로 깨지지 않았다 — 오히려 이 변경이 그 계약을 실제로 지키게 한
     버그 수정이다.

2. **`↑/↓` 자막 행 이동이 편집모드에 없다** (§4 참조). 결선은 있으나 호출되지 않는다.

3. **삭제 단축키가 `Ctrl+Delete`보다 넓다** — 맨 Delete/Backspace로도 삭제된다(§4 참조).

4. **§1 "재생모드 센터링 OFF"가 조건부다** — 키보드가 내려간 재생은 센터링한다(§1 주석 참조).

확정 사실(불일치 아님): "재생 시작 시 편집 커서 절대 등장 금지"는 코드로 강제된다.
`playbackEditingSuspensionID`(`EditorCanvasView.swift:396`) 무장
(`EditorCanvasView+SubtitleEditorEditMode.swift:159-188`), 재진입 차단
(`EditorCanvasView+Keyboard.swift:573,713,786`,
`EditorCanvasView+PrimaryPanelWidgets.swift:20,56,123`), 정지 전이에서만 소비
(`EditorCanvasView+Keyboard.swift:712-729`).
