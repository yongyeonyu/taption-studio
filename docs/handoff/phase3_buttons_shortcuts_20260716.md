# Phase 3 — 버튼·단축키 (A4 / A5 / Q7) — 2026-07-16

Branch `phase3` off 최신 `origin/main 044709fec`. Build-unverified; Dex
build-gates, device-verifies, and lands on `main`. 물리 기기 / XCUI 실행 없음,
`xcrun swiftc -parse` 구문 검증만 수행. Swift Testing 동봉(동기화 그룹 자동 포함,
pbxproj 무수정).

⚠️ **Phase 2 미랜딩 상태에서 착수** (origin/phase2 = 작업 커밋 0). Phase 3는
`EditorInterfaceSettings.swift`(CodingKeys/init/encode)와
`SharedEditorBottomMenuViews.swift`를 건드리므로 Phase 2(B2 시작/끝시간 설정,
M 리플 등)와 **머지 충돌 소지**. 두 페이즈 편집은 모두 additive(같은 enum/init에
append)라 Dex land 시 기계적 해소 예상. 아래 "Phase 2 충돌면" 참조.

## 설계 개요 — 카탈로그가 A4/A5/Q7 공용 척추

`SpecialButtonCatalog`(16종 stable enum)이 ①레일 배치(A4) ②키보드 매핑(Q7)
③컷 tint(A5)의 단일 소스. 16종은 전부 **기구현 편집 경로에 매핑**(재구현 없음).

| # | 카탈로그 | 기존 진입점 |
|---|---|---|
| 1 | skip `<<`/`>>` | `onJumpBackward`/`onJumpForward` |
| 2 | step `<`/`>` | `onStepBackwardFrame`/`onStepForwardFrame` |
| 3 | play/pause | `onTogglePlayback` |
| 4 | repeat | `onToggleSelectedSubtitleLoopPlayback` |
| 5 | I 정렬 | `handleTabPressed(source:)` |
| 6 | 파란가위 | `performPlayheadSliceGestureAction(.subtitleSplit,…)` |
| 7 | 노란가위 | `performPlayheadSliceGestureAction(.clipSplit,…)` |
| 8 | 지우개 | `deleteSelectedSubtitleForKeyboardShortcut()` |
| 9 | 올가미 | `beginLassoSelectionFromSpecialButton()` (멀티선택 cover/merge/delete 팝업 진입) |
| 10 | 가나다 | `onApplyWordCorrections(nil)` (기존 프로덕션 교정 경로) |
| 11 | ABC | `onPrepareEnglishTranslation` → `prepareBilingualSubtitleTrack("en")` |
| 12 | 연필 편집 | `editSelectedSubtitleForKeyboardShortcut()` |
| 13 | 저장 | `onSaveSRT` |
| 14 | 마이크 | `beginDirectVoiceInputMode()` |
| 15/16 | undo/redo | `onUndoSubtitleEdit`/`onRedoSubtitleEdit` |

### 결정/해석 (오너·Dex 확인 필요 시 회신 요망)
- **가나다/ABC**: 계획서는 "UITextChecker/Translation 스테이지 호출"이라 적혀
  있으나 프로덕션에서 자막 전체에 배선된 경로는 note 기반
  `applyWordCorrectionsAsync`(가나다)와 `prepareBilingualSubtitleTrack`(ABC)뿐.
  raw `SpecialButtonStage`(`SpellCheckStage`/`TranslateStage`)는 자막에 미배선
  (env-gated probe만). → 배선된 프로덕션 경로 채택("기구현 호출, 재구현 금지"에
  충실). 가나다는 `onApplyWordCorrections(nil)`로 라이브 배선함.
- **올가미(#9)** — **배선 완료(오너 확정 2026-07-16)**: `EditorCanvasView+Popups`에
  `beginLassoSelectionFromSpecialButton()` 신설. 현재 선택(없으면 첫 실자막) 앵커로
  forward 페어 `SubtitleSegmentSelectionActionState.resolve` → 기존
  `requestSubtitleSelectionAction`로 멀티선택 팝업(덮치기/merge/delete) 진입.
  기존 long-press 멀티선택 경로(`requestForcedSegmentSelectionPopupIfNeeded`)와 동일
  머신 재사용. 클립경계 삭제는 기존 클립 인터랙션 유지(팝업 delete로 자막측 충족).
- **ABC 번역(#11)** — **배선 완료(오너 확정 2026-07-16)**: ContentView→EditorCanvasView에
  `onPrepareEnglishTranslation` closure 추가 →
  `model.prepareBilingualSubtitleTrack(targetLanguage: "en", sourceLanguage: nil)`.
  ⚠️ ContentView는 phase2/phase4 충돌면(now additive), land 시 재조정.

## A4 — 스페셜버튼 카탈로그·배치·팔레트 (신규 파일 위주)

- `Taption/UX/Common/SpecialButtonCatalog.swift` — 16종 enum + icon/glyph/label/
  a11y/tint/activation(단일·directional)/suggestedKeyChord 메타 + 2×3(6슬롯) 상수.
- `Taption/UX/Common/SpecialButtonActionDispatcher.swift` — `SpecialButtonActionHandlers`
  (closure bag, plain·비isolated) + `SpecialButtonActionDispatcher.dispatch(_:direction:using:)`
  (catalog→handler exhaustive switch).
- `Taption/UX/Common/SpecialButtonPlacementEditor.swift` — 순수 placing/appending/
  removing/available (dedup·6슬롯 cap).
- `EditorInterfaceSettings.swift` — `specialButtonPlacements: [SpecialButtonCatalog]`
  (기본 6종) + `specialButtonKeyBindings: [SpecialButtonKeyBinding]`(기본 `[]`) 영속화.
  기존 property recipe 8-touchpoint 미러(정규화·관대한 legacy decode).
- `Taption/UI/Release/SpecialButtonRailView.swift` — placements 기반 2×3 렌더 +
  dispatch. directional은 backward/forward 페어, cut은 A5 tint.
- `Taption/UI/Release/SpecialButtonPaletteView.swift` — 팔레트 시트: 슬롯 그리드
  (drop+reorder) + 카탈로그(drag) + Q7 단축키 매핑 리스트. 네이티브 SwiftUI
  Transferable/draggable/dropDestination(기존 DnD 전무 → 신규 도입).

## A5 — 메인 플레이백 컷가위 tint — 라이브

- `Taption/UX/Common/ScissorsTintPolicy.swift` — subtitle=파랑(`Color.blue`) /
  clip=노랑(`NLEClipStripVisualStyle.selectedClipBoxStroke` = 정본 클립 노랑).
- `SharedEditorBottomMenuViews.swift` — 공유 transport 가위 버튼(`button.video.slice`)이
  `editorInterfaceSettings.playheadSliceAction`로 tint(기존 `showsAccent:false` →
  `true`). 컷 대상(`playheadSliceAction`)은 **기존 설정** 재사용(신규 아님).
  4개 transport 호출부(Pad·Phone×2·Landscape) 전부 environment로 자동 반영.

## Q7 — 외장 키보드 단축키 — 라이브 (end-to-end)

- `Taption/UX/Common/SpecialButtonKeyBinding.swift` — `SpecialButtonKeyModifier`
  (⌘⇧⌥⌃) + `SpecialButtonKeyChord`(정규화 keyInput+modifier set, Codable/Hashable)
  + `SpecialButtonKeyBinding` + `SpecialButtonShortcutResolver`(순수 매칭·dedup·
  `gatedAction`).
- `GlobalKeyboardShortcutView.swift` — responder가 `pressesBegan`에서 built-in
  classifier 이전에 바인딩 조회 → 매칭 시 `onSpecialButtonShortcut(action)`로
  소비. gating(`gatedAction`): split popup 중 무효 / 무수식 chord는 편집 중
  미발화(타이핑 보호). representable 신규 prop 2개 모두 default라 기존 호출부·
  built-in 단축키 **무변경**(빈 바인딩=현행 동작 유지 → 불변 조항 준수).
- `EditorCanvasView.swift` — `specialButtonActionHandlers`(14/16 배선) 신설 +
  키보드 오버레이에 `specialButtonKeyBindings`(설정) + `onSpecialButtonShortcut`
  (dispatch) 전달.

## Phase 2 충돌면 (land 시 주의)
- `EditorInterfaceSettings.swift`: CodingKeys / private init / public init /
  normalized / init(from:) / encode 6곳에 `specialButton*` 2줄씩 append. Phase 2
  B2(`showStart/showEnd/timeOrFrame`)도 같은 6곳 append 예정 → **양쪽 append,
  충돌 시 both-keep**.
- `SharedEditorBottomMenuViews.swift`: 가위 버튼 accentColor/showsAccent 2줄만
  변경. Phase 2 M 리플이 같은 파일 건드리면 국소 확인.
- `EditorCanvasView.swift`: `globalKeyboardShortcutOverlay` 말미 2 prop 추가 +
  `moveDownForKeyboardShortcut` 뒤 `specialButtonActionHandlers` 추가 +
  `onPrepareEnglishTranslation` prop 1개(순수 add).
- `ContentView.swift`: EditorCanvasView 생성부에 `onPrepareEnglishTranslation`
  closure 1개 추가. ⚠️ **phase2/phase4와 충돌면**(하단메뉴 Q2·M 리플 등) —
  land 시 재조정.
- `EditorCanvasView+Popups.swift`: `beginLassoSelectionFromSpecialButton()` 순수 add.

## 미완(Dex/오너 land 시 마무리) — 스코프 경계
1. **레일·팔레트 마운트**: `SpecialButtonRailView`/`SpecialButtonPaletteView`는
   완성·컴파일 가능하나 **아직 라이브 레이아웃에 미마운트**. 계획서는 하단
   메뉴바(`PadBottomMenuBarView`/`PhoneBottomMenuBarView`) 지목. 마운트는
   `BottomMenuBarView`(약 40 prop)에 placements + dispatch closure 2개를
   EditorCanvas+Widgets→ContentView로 스레딩해야 함 = **4개 Phase-2 충돌 파일**.
   task 자체가 "Phase 2 랜딩 후 착수 권장"이라 명시 → **Phase 2 land 후 Dex가
   마운트** 권장(120Hz·레이아웃 육안검증 동반). 마운트 예:
   - 레일: `SpecialButtonRailView(placements: settings.specialButtonPlacements,
     handlers: specialButtonActionHandlers)` — 하단바 transport 근처.
   - 팔레트 진입: 설정 표면에서 sheet로 `SpecialButtonPaletteView(placements:…,
     keyBindings:…, onCommitPlacements: { model.applyEditorInterfaceSettings(
     settings.updatingSpecialButtonPlacements($0)) }, onAssignKeyBinding: {
     model.applyEditorInterfaceSettings(settings.updatingSpecialButtonKeyBinding(
     $0, chord: $1)) })`.

(2026-07-16 오너 확정으로 올가미·ABC 배선 완료 — 16/16 dispatch 배선. 남은 미완은
레일·팔레트 마운트 1건만.)

## 기기 검증 체크리스트 (Dex)
1. **Q7 단축키(라이브)**: 팔레트(마운트 후) 또는 임시로
   `settings.updatingSpecialButtonKeyBinding(.undo, chord: ⌘Z)` 주입 →
   외장 키보드 ⌘Z=undo, ⌘⇧Z=redo, Space(비편집)=play/pause 발화 확인. **불변
   확인**: 바인딩 비었을 때 기존 단축키(화살표 step/adjust, 브래킷 마커, Tab,
   Esc, Space) 전부 현행 동작. 편집 중 무수식 Space가 타이핑을 가로채지 않는지.
2. **A5 가위 tint(라이브)**: 컷 대상 설정을 자막/클립 전환 → 메인 플레이백 가위가
   파랑/노랑으로 즉시 반영. Pad·Phone·Landscape 각 1회.
3. **A4(마운트 후)**: 팔레트에서 카탈로그→슬롯 drag&drop 배치, 6슬롯 초과 시
   trailing drop, 재배치, 슬롯 X 제거, 카탈로그로 drag=제거. 레일 버튼 탭이
   각 액션 실행(directional은 backward/forward 페어). 배치가 앱 재실행 후 영속.
   **올가미**=멀티선택 팝업(덮치기/merge/delete) 진입, **ABC**=영문 이중자막 준비
   ("Preparing bilingual subtitles…" 상태메시지) 확인. 16종 전부 동작.
4. **불변**: 120Hz·undo·접근성 무변경.

## 테스트 (xcresult 실행 수 확인 — @Test 셀렉터 괄호 주의)
- `TaptionTests/UX/SpecialButtonCatalogTests.swift` (8)
- `TaptionTests/UX/SpecialButtonKeyBindingTests.swift` (12)
- `TaptionTests/UX/ScissorsTintPolicyTests.swift` (3)
- `TaptionTests/UX/SpecialButtonActionDispatcherTests.swift` (3)
- `TaptionTests/UX/SpecialButtonPlacementEditorTests.swift` (6)
- `TaptionTests/UX/EditorInterfaceSettingsSpecialButtonTests.swift` (8)

## 커밋 (phase3)
1. model core (catalog/keybinding/tint/dispatch/settings + tests)
2. A5 scissors tint
3. Q7 responder
4. A4 rail + palette + placement editor
5. EditorCanvasView Q7 wiring + handlers seam
6. (이 문서)
