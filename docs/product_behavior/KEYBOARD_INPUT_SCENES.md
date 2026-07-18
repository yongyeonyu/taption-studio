# 키보드 입력 씬(Input Scenes) — 단일 기준 문서

> **이 문서가 키보드 동작의 유일한 기준이다.** 2026-07-18 오너 확정 스펙(2화면 × 4모드)과
> 구현·검증 트래킹, 과거 키보드 디버깅 이력의 통합본. 키보드 관련 다른 문서와 이 문서가
> 충돌하면 이 문서가 이긴다.
>
> Supersedes: `UX_KEYBOARD_PENCIL_BEHAVIOR.md`의 키보드 절(§1–2 구 Enter/포커스 계약),
> `SUBTITLE_SEGMENT_UX_SCENARIO.md`의 구 키보드 닫힘 계약(§"키보드는 Enter 또는 바깥 탭에서만
> 닫힌다"), 아카이브 패킷들의 미완 제안.

## 1. 모델: 2화면 × 4모드

| | 재생모드 (일반) | 편집모드 (연필) |
|---|---|---|
| **외부 키보드** (`GCKeyboard.coalesced != nil`) | Space 재생·전 단축키 활성. 소프트KB 금지. 센터링 OFF | 커서만(소프트KB 금지). Enter/ESC=저장+완전 종료. 센터링 ON |
| **내부 키보드** (하드웨어 미연결) | 행 탭=선택만. 센터링 OFF. 소프트KB는 명시적 숨김 전까지 계속 유지됨 | 커서+소프트KB. 소프트리턴=저장+종료(KB 유지). 센터링 ON |
| **홈화면** | 에디터 모드 없음 — 키보드 무관 | |

- 내부 키보드 모드의 "키보드 떠 있음/내려감"은 모드가 아니라 **서브상태**다.
- 코드 표현: `EditorInputScenePolicy` (신설, 순수 정책 타입) — `(hardwareKeyboardConnected,
  hasActiveEditingSession)` → 4씬 + 씬별 규칙(soft KB 허용/Space 재생/센터링/연필 동작).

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

| # | 항목 | 핵심 지점 | 상태 |
|---|---|---|---|
| K1 | `EditorInputScenePolicy` 신설 (4씬 규칙 테이블 + 테스트) | `ios/Taption/UX/Release/` 신규 | ✅ |
| K2 | Enter=저장+완전 종료 (ESC와 대칭) | `SubtitleEditorRowComponents.swift:104`, `SegmentTimelineBlockView.swift:568` — blur-only를 commit+dismiss 경로로 | ✅ |
| K3 | 소프트KB 억제 심 (커서-온리) | `SubtitleMultilineUITextView`에 `inputView` override + `reloadInputViews()`; HW 연결이면 빈 뷰 | ✅ |
| K4 | 합성 키보드높이 320 강제의 HW 게이트 | `EditorCanvasView+Keyboard.swift` 6개 지점(508,548,694,898,953,1477) `simulatedKeyboardHeight` | ✅ |
| K5 | 연필 버튼 (가위 오른쪽) | `SharedEditorBottomMenuViews.swift:930/931 사이`; `VideoTransportButton` 재사용; F2(`EditorCanvasView.swift:1164`)와 동일 핸들러 | ✅ |
| K6 | 편집 진입 핸들러 (일시정지·갭 생성 포함) | 신규 `handleEditModeTogglePressed` — 재생 중이면 pause, 갭이면 자막 생성 후 진입 | ✅ |
| K7 | 트랙패드 더블탭 제거 | `EditorCanvasView+Widgets.swift:825`, `+TimelineContextFactory.swift:182` 클로저 no-op | ✅ |
| K8 | 행 탭=선택만 (더블탭 진입 축소) | `SubtitleEditorTapGesturePolicy.swift:39-41` `.beginTextEditing`→`.select`; 편집 세션 중 단일탭 전환(31-35)은 유지 | ✅ |
| K9 | 편집 중 드래그=세션·KB 유지 | 스크럽 진입점에서 retention 유지, 종료 시 플레이헤드 자막으로 대상 동기화 | ✅ |
| K10 | 편집 중 재생=커서만 일시 해제 | `togglePlaybackFromSubtitleEditingTimeline`에서 retention FR 이양, 정지 시 플레이헤드 자막 커서 복원 | ✅ |
| K11 | 센터링=편집 중에만 | `subtitleListAllowsActiveAutoScroll`(`EditorCanvasView.swift:597-611`) 술어 반전 | ✅ |
| K12 | 소프트 종료 시 KB 유지 (retention 정식화) | 종료 경로에서 HW=완전 해제 / 소프트=`KeyboardRetentionResponderView`로 FR 이양; responder `focusDecision` 게이트 | ✅ |
| K13 | 문서 통합·모순 제거 | 본 문서 + `UX_KEYBOARD_PENCIL_BEHAVIOR.md` 축소 + `SUBTITLE_SEGMENT_UX_SCENARIO.md` 구 계약 교체 | ✅ |

## 4. 단축키 표 (구 문서에서 통합, 새 스펙 반영)

**편집모드 (외부 키보드)**: `Shift+Enter` 줄바꿈 · `Enter` **저장+편집 종료** · `ESC`
**저장+편집 종료** · `↑/↓` 이전/다음 자막 행 이동(꾹=연속) · `←/→` 커서 이동.

**재생모드 (외부 키보드)**: `F2`/연필 편집 진입 · `Space` 재생/정지 · `Ctrl+Delete` 자막 삭제 ·
`Ctrl/Cmd+←/→` 시작 시간 ±1프레임 · `Option+←/→` 끝 시간 ±1프레임 (07-18: Shift+←/→ 별칭 삭제).

(1프레임 단위는 원본 FPS 기준. 플레이헤드가 타임라인 양끝 밖이면 첫/마지막 자막 자동 선택 유지.)

## 5. 진단 근거 (2026-07-17~18 로그 + 코드 조사 확정)

- **Enter 후 Space 무반응**: Enter가 blur만 수행(`onReturnWithoutShift: { isTextFocused=false }`)
  — ESC의 `dismissActiveSubtitleEditor` 경로와 비대칭 → `editorMode.isEditing` 잔존 →
  `GlobalKeyboardShortcutView.swift:276`이 Space 커맨드 미설치 + FR 양보.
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
  `trackpad_double_tap_text_entry`(미방출 확인), `playback_active_subtitle_synced`(센터링 게이트),
  `playback_text_focus`(`playback_editing_suspension_id`, suspend/restore).

## 6. 과거 키보드 이력 (통합 — 원본은 해당 위치 보존)

| 시기 | 내용 | 원본 |
|---|---|---|
| 2026-06-21~24 | 세그먼트 드래그 중 키보드 루프·경계 스터터 1차 조사 | `docs/archive_legacy/handoff_packets_20260628/20260621-174500-…keyboard-loop.md`, `review_boundary_stutter_keyboard_hide_plan_20260624.md` |
| 2026-07-06 | 외부 키보드 first-responder 인시던트·복구 계획·HW 편집모드 WI(미구현 확인) | `docs/archive_legacy/handoff_packets_20260708/20260706T*` 4건 |
| 2026-07-16 | v306 키보드 깜빡임/hide-always-dismiss 수정 + `KeyboardUserInitiatedHidePolicyTests` 6/6, 실기기 게이트 OPEN으로 종료 | `docs/validation_evidence/phase2_keyboard_fix_20260716.md` |
| v329 (01.02.97) | "정착된 hide 프레스는 첫 프레스에 dismiss" 계약(shield 0.4s) — 새 스펙에서도 숨기기=종료라 계약 유지 | `EditorTextInputNavigationController.swift:1148-1162` |
| 2026-07-17 | 실기기 로그로 포커스 churn·Enter 비대칭 확정(§5) | `TaptionLogs-20260717-234311.txt.gz` |

## 7. 남은 결정 / 주의

- `keyboardRetained`의 의미가 "전송/내비 중 임시 보존"에서 "소프트 종료 후 KB 유지"의 정식
  상태로 확장된다(K12). `isEditing`만 보는 게이트와 `isSubtitleEditorTextFocused`만 보는
  게이트의 비대칭(§5)이 재발하지 않도록, 새 게이트는 전부 `EditorInputScenePolicy` 경유.
- 기존 `<< / >>` 내비·전송 중 retention, LOCK/연속 편집, boundary-drag preservation은 편집
  세션 내부 동작이므로 유지. 드래그=종료는 **타임라인/트랙패드 스크럽**에만 적용.
