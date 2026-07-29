# Subtitle Segment UX Scenario (Taption)

> # 🔒 자막에디터 UI 동결 (2026-07-29 오너 확정)
>
> **"자막에디터 UI는 OK, 이걸로 fix, 더 이상 수정 금지."** 663 빌드 상태가 최종이다
> (`KPD_OWNER_DIRECTIVES.md`). 이후 에디터 UI 변경은 **오너 신규 지시로만** 가능하다.
> 시각과 무관한 결함 수정(AX, 재진입 발행, 성능)은 동결 대상이 아니다.
>
> **따라서 이 문서는 제안서가 아니라 현행 동작 기록이다.** "이렇게 하자 / 권장한다 /
> 다음 배치에서" 류 문장은 2026-07-29 감사에서 제거했다. 여기서 무언가를 바꾸자는
> 문장을 읽었다면 그건 잔재이므로 따르지 말고 지워라.
>
> **수치·동작은 전부 코드 대조를 거쳤다(2026-07-29).** 대조에서 문서가 틀린 것으로
> 드러난 항목은 코드 값으로 교체하고 출처 경로를 붙였다. 확인하지 못한 항목은
> `⚠️ 미확인`으로 남겼다 — 삭제하지 않았다.
>
> 키보드/텍스트 편집 진입·종료 계약은 이 문서가 아니라
> **`KEYBOARD_INPUT_SCENES.md`가 유일한 기준**이다(충돌 시 그쪽이 이긴다).

## 1) 목적

- 자막 세그먼트 편집을 영상 편집기 수준의 직관성으로 제공한다.
- `탭 선택`, `롱프레스 이동`, `화살표 길이조절`, `멀티선택 액션`을 충돌 없이 분리한다.
- 붙어있는 경우/떨어진 경우 모두 동일한 예측 가능성을 보장한다.
- 사용자 편집은 `확정 동작`이 먼저다. 짧은 눌림은 이동/트림으로 오인하지 않는다.

### 설계 원칙 (기록)

1. **단일 진입점**: `Tap`=선택, `롱프레스`=이동 모드(길이 고정), `Arrow`=Trim 전용.
2. **동일한 규칙 적용**: 붙음/떨어짐 상태와 무관하게 오버라이트/머지 제안 판단 기준이 같다.
3. **연산 최소화**: 선택/제안/그리기 계산은 캐시 토큰/컨텍스트 재사용 경로를 탄다.
4. **메뉴 일관성**: `Merge | Overwrite | Delete`가 제안 팝업·멀티선택 팝업 모두 동일 구성.

```text
빠른 흐름:
탭 선택 -> (Trim or Move) -> 드래그 커밋 -> 자동으로 Merge/Overwrite/Delete 1줄 제안
```

### 파일 매핑 (구현 오너 — 2026-07-29 실재 확인, 전부 존재)

| 역할 | 심볼 | 경로 |
|---|---|---|
| 트랙패드 제스처 정책 | `TimelineTrackpadGesturePolicy` | `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift:38` |
| 세그먼트 터치 선택 정책 | `TimelineSubtitleSegmentTouchSelectionPolicy` | `ios/Taption/Core/Engine/Policy/TimelineSubtitleSegmentTouchSelectionPolicy.swift:4` |
| 멀티핑거 Undo/Redo | `EditorMultiFingerUndoRedoGesturePolicy` | `ios/Taption/UX/Release/EditorMultiFingerUndoRedoGesturePolicy.swift:9` |
| 롱프레스/머지 제스처 상수 | `SubtitleSegmentLongPressMergeGesturePolicy` | `ios/Taption/UX/Release/SubtitleSegmentLongPressMergeGesturePolicy.swift:6` |
| 타임라인 패널 조합 | (파일) `VideoTimelinePanels.swift` | `ios/Taption/UI/Release/VideoTimelinePanels.swift` (+ `Mode/VideoTimelinePanels+ModePresentation.swift`) |
| 경계 드래그 | `SubtitleBoundaryDragging` | `ios/Taption/Core/Engine/Policy/SubtitleBoundaryDragging.swift` |
| 경계 스냅 | `SubtitleBoundarySnapping` | `ios/Taption/Core/Engine/Policy/SubtitleBoundarySnapping.swift:284` (+ `+ClipTrim.swift:10`) |
| 화살표 노출 판정 | `SubtitleSegmentArrowVisibilityPolicy` | `ios/Taption/UX/Release/SubtitleSegmentArrowVisibilityPolicy.swift` |
| 멀티선택 액션 상태 | `SubtitleSegmentSelectionActionState` | `ios/Taption/UX/Release/SubtitleSegmentSelectionActionState.swift:4` |
| 팝업 뷰 / 라우팅 | (파일) `TouchWidgetPopupViews` / `TouchWidgetPopupRouting` | `ios/Taption/UI/Release/TouchWidgetPopupViews.swift` / `ios/Taption/UX/Release/TouchWidgetPopupRouting.swift` |
| 머지 제안 | `SubtitleSegmentMergeProposal` | `ios/Taption/UX/Release/SubtitleSegmentMergeProposal.swift:8` |
| 룰러 틱 정책 | `TimelineRulerTickPolicy` | `ios/Taption/Core/Engine/**Presentation**/TimelineRulerTickPolicy.swift:4` |
| 룰러 뷰 / 폴백 룰러 | `TimelineRulerView` / `WaveformFallbackTimelineView` | `ios/Taption/UI/Release/TimelineRulerView.swift:14` / `WaveformFallbackTimelineView.swift:35` |
| 세그먼트 렌더 윈도우 | `SubtitleSegmentRenderWindow` | `ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift:15` |

## 2) 현행 동작 (663 동결 기준)

1. **탭 한 번 = 선택**
   - 세그먼트 본문 또는 화살표를 터치하면 먼저 해당 세그먼트를 선택 상태로 만든다.
   - 같은 위치를 연타해도 모드가 오락가락하지 않는다.
2. **롱프레스 0.4초 = 이동 모드**
   - 동일 세그먼트를 0.4초 이상 눌러 유지하면 보라색 이동 모드로 진입한다.
   - 이동 모드에서는 길이 변경을 막고 본문/블록 이동만 수행한다.
   - 상수: `SubtitleSegmentLongPressMergeGesturePolicy.activationDuration = 0.4`
     (`+ maximumTouchTravel = 18`, `minimumHorizontalTranslation = 24`).
     소비 지점 `SegmentTimelineBlockView+Gestures.swift:113-116`,
     `TimelinePanelInteractionSupport.swift:277-278`, `NLEClipStripView.swift:1038-1040`.
     (참고로 다른 표면의 롱프레스는 값이 다르다 — 에디터 행 `0.45`, 룰러 `0.45`,
     플레이헤드 `0.55`.)
3. **화살표 드래그 = 길이 조정 전용**
   - 화살표/핸들 드래그는 트림만 수행하고 이동은 시작되지 않는다.
4. **멀티선택 스윕 = 1줄 액션 메뉴**
   - 연속/비연속 스윕 선택 시 `Merge / Overwrite / Delete` 1줄 메뉴를 즉시 노출한다.
   - 다중선택 블록은 별도 `Move` 버튼 없이 드래그 즉시 이동한다.
5. **자석/붙이기 규칙**
   - 붙기 동작은 1회 멈춤으로 gap 제거 의도를 먼저 확인하고, 계속 밀면 붙은 상태에서
     길이조정이 동작한다.
   - 붙음/떨어짐 상태 모두 overwrite/merge 판단을 동일 규칙으로 처리한다.
6. **취소/종료 규칙**
   - 타임라인 외부 탭, 세그먼트 바깥 빈 영역 터치, 텍스트 입력 해제 동작이 메뉴/선택
     상태를 정리한다. 별도 취소 버튼은 노출하지 않는다.
7. **텍스트 편집 진입/종료** — `KEYBOARD_INPUT_SCENES.md`가 기준.
   요약: 진입=연필 버튼/F2(행 탭·더블탭 진입은 폐지, 행 탭은 선택만),
   종료=연필 재탭·Enter·ESC·소프트리턴. 세부 계약과 코드 좌표는 그 문서에만 둔다.

### 화살표 노출 규칙 (2026-07-29 정정)

**옛 서술("표시 구간 60초 미만이면 화살표 생략, 60초 이상이면 허용")은 틀렸다.**
방향까지 반대였다. 실제 규칙은 줌이 아니라 **폭·이웃 기하**다
(`SubtitleSegmentArrowVisibilityPolicy.swift`, 헤더 주석 4-8행이 "더 이상 줌 게이트가
아니다"라고 명시):

- 자기 폭 규칙(`:27-33`): `minimumSegmentWidthForArrows =
  (arrowInteriorInset + arrowWidth) * 2 + minimumInterArrowGap`, `minimumInterArrowGap = 4`(`:20`).
- 배치(`:63-79`): 들어가면 `.interior`, 안 들어가는데 **선택 상태**면 `.exterior`(블록 바깥
  미러 배치), 안 들어가고 미선택이면 화살표 없음.
- 이웃 규칙(`:199-223`, `:239-277`): 각 변이 `facingArrowSeam(...) >= minimumGap`으로
  이웃에게 양보한다. 이웃이 없으면 노출. **선택된 세그먼트는 두 은닉 규칙 모두 면제**(`:255-261`).
- 정렬된 블록에 대해 O(n) 1패스로 해석(`arrowVisibilityByID`, `:285-333`).

`maxVisibleDurationForArrows = 60`(`TimelineDiamondHandleView.swift:854`) 상수 자체는
남아 있지만, 유일한 사용처(`SubtitleFrameTrackView.swift:1745`)의 주석(`:1742-1744`)이
"더 이상 화살표 노출을 결정하지 않는다 — 저줌 aggregated-fill 정책과 idle dense
reducer에만 쓴다"고 못박고 있다.

### 스냅 허용 오차 (2026-07-29 정정)

**옛 서술("요청 프레임 ±8~14프레임, 속도 감쇠 반영")은 틀렸다.**

- 기준값: `baseThreshold = max(6, Int((FrameClockSync.normalizeFPS(fps) * 0.098).rounded()))`
  (`SubtitleBoundarySnapping.swift:505-514`).
- 사용자 배율: `scaledThresholdFrames(...)`(`:484-503`) ×
  `EditorInterfaceSettings.magnetSnappingStrengthMultiplier = 1 + step * 0.1`
  (`EditorInterfaceSettings.swift:868-870`), 기본 step `0`(`:135`) → 배율 1.0.
- 결과: 24/30/60fps에서 **6프레임**, 120fps에서 약 12프레임. 플레이헤드 변형은
  `max(1, round(base * 1.1 / 3))` ≈ 2프레임(`:516-534`).
- **속도 감쇠 항은 존재하지 않는다** — `SubtitleBoundarySnapping.swift` /
  `SubtitleBoundaryDragging.swift` 어디에도 velocity/damping 코드가 없다.
- 별개 상수: 부착 경계 감지용 하드코드 `snapDistance = 4`
  (`SubtitleFrameTrackGestureManager+Drag.swift:987`).

### UX 위험도 경감 규칙

- 동일 프레임 위치의 이중 입력은 중복 토큰/중복 상태갱신을 막고 마지막 안정 frame만 반영한다.
- 편집 세션 안에서 `floating nav`의 상/하 이동·행 이동은 세션과 키보드를 유지한 채
  이어진다(연속 편집). 세션 시작/종료 규칙 자체는 `KEYBOARD_INPUT_SCENES.md`가 기준.
- 멀티터치 직후 짧은 쿨다운에서는 텍스트 편집 진입을 막는다.
- 누르고 드래그 중에는 더블탭 편집 진입을 무시한다.
- 팝업/보이스 패널 활성 중에는 타임라인 제스처를 제한한다.

## 3) 모드/상태 정의

- `Selected`: 단일 선택(테두리 강조)
- `Trim`: 화살표 드래그 중(길이 변경 모드)
- `Move`: 0.4초 롱프레스 후 이동 모드(보라 테두리, 길이 고정)
- `MultiSelect`: 다중 선택 상태(공통 메뉴 표시)
- `Proposal`: Merge/Overwrite/Delete 제안 상태(끝점/커버 조건 충족)

상태 전이 원칙:

- 탭은 선택 전용. 롱프레스는 이동 전용. 화살표 드래그는 길이 조절 전용.
- 모드 간 동시 진입 금지. 우선순위 `Popup > Trim > Move > Select`가 모든 경로에서 동일 강제.
- 편집 모드 종료는 `손 떼기` 또는 `외부 탭` 중심.
- 팝업 활성 중에는 subtitle track 제스처(탭/롱프레스/드래그/스윕/더블탭)를 잠근다.

### 제스처 우선순위 매트릭스

| 사용자 입력 | 진입 조건 | 결과 | 차단되는 동작 |
| --- | --- | --- | --- |
| 탭 | 세그먼트 위 1회 탭 | 단일 선택 | 길이 변경, 이동 시작 |
| 화살표 드래그 | 화살표 히트 영역 터치 | `Trim` 진입(길이 조절) | 이동 모드, 텍스트 편집 진입 |
| 본문 롱프레스(0.4s) | 선택된 세그먼트 본문 유지 | `Move` 진입(길이 고정 이동) | 화살표 trim, 더블탭 편집 |
| 스윕 드래그 | 세그먼트 레인 내부 드래그 | 멀티 선택 + 1줄 메뉴 | 단일 세그먼트 이동 |
| 외부 탭 | 팝업/패널 외부 터치 | 팝업 닫기/취소 | 진행 중 입력 유지 |

### 한 손 편집 루프

1. 탭으로 대상 고정
2. `Trim`(화살표) 또는 `Move`(롱프레스) 중 하나만 수행 — 동시 모드 없음
3. 손을 떼어 커밋, 다음 세그먼트로 즉시 이동
4. 충돌/후보가 있으면 `Merge | Overwrite | Delete` 즉시 선택. 불가능한 액션은
   숨기지 않고 비활성(disabled)으로 표시한다.

## 4) 자석/붙이기/오버라이트 규칙

- 떨어진 세그먼트를 이웃 끝점에 붙일 때는 먼저 1회 멈춤(스냅)으로 gap 제거 의도를 존중한다.
- 붙은 뒤 계속 밀면 그때부터 붙은 경계 기준으로 길이 조절을 허용한다.
- 끝점 완전 도달 시 후보 세그먼트 하이라이트 + 메뉴 표시(`Overwrite`, `Merge`, `Delete`).
- 끝점 도달 후 손을 떼면 메뉴를 띄우고, 계속 밀면 합치기+다음 경계 조정으로 확장한다.
- `Delete`는 항상 "당하는 세그먼트"만 삭제한다.
- 붙어있는 경우와 떨어진 경우 모두 동일 규칙으로 동작한다.
- 다이아몬드 핸들은 다이아몬드 위젯 영역의 중심 좌표를 기준으로 배치해, 붙은 세그먼트
  경계에서도 동일한 터치 감도로 동작한다.

## 5) 멀티 선택/이동

- 단일/멀티 선택에서 이동 모드 진입 시 블록 단위로 움직이고, 이동 중 길이 변경은 금지된다.
- 드롭 시 주변 세그먼트는 프레임 기준으로 재정렬되고, 변경된 세그먼트만 하이라이트된다.
- 멀티 이동은 메뉴 진입 없이 드래그로 바로 시작된다.
- 멀티/머지 제안 팝업은 항상 `Merge | Overwrite | Delete` 3개 슬롯을 1줄로 유지한다.
- 오류(중첩) 세그먼트 테두리는 기본 50% 디밍, 선택 시 100% 강도
  (`SegmentTimelineChromeLayers.swift:29` — `segmentID == selectedSubtitleID ? 1.0 : 0.5`,
  적용 `:45`, 중첩 판정 `:20`).
  - ⚠️ 문서의 "선택/**롱프레스 선택**" 중 롱프레스 분기는 코드에 없다. 조건은 단순
    `selectedSubtitleID` 일치뿐이다.

### 타임라인 블록 텍스트 표시 규칙 (2026-07-29 전면 정정)

**옛 서술("최대 2줄만 표시 / 각 줄 독립 `...` tail truncation / 3줄 이상은 2번째 줄에
합쳐 표시")은 세 항목 모두 코드와 다르다.** 실제 동작:

- **줄 수 상한은 2가 아니라 블록 높이에서 계산된다.**
  `maximumVisibleLineCount = max(1, floor((blockHeight - 12) / lineAdvance))`,
  `lineAdvance = fontSize + 3`, `topInset = 6`
  (`TimelineSubtitleSegmentVisuals.swift:63-73`, 상수 `:18-22`).
  호출부는 `blockHeight = max(58, ceil(timelineFontSize * 2 + 40))`
  (`SubtitleFrameTrackView.swift:4158-4163`).
- **줄 나눔은 명시적 개행이 아니라 블록 폭 기준 CoreText 소프트랩이다.**
  `SubtitleEditorLineWrappingPolicy.displayLines`
  (`SubtitleEditorPanelLayoutMetrics.swift:131-222`, `CTTypesetterSuggestLineBreak`),
  구동부 `SubtitleFrameTrackView.swift:4152-4174`.
- **말줄임은 줄마다가 아니라 합쳐진 텍스트에 SwiftUI `.truncationMode(.tail)` 1회다.**
  `lineLimit = softWrapLineLimit ?? displayLines.count`, `.minimumScaleFactor(0.65)`
  (`TimelineSubtitleSegmentVisuals.swift:52-57, 95-103`).
- **"초과분을 마지막 줄에 합친다"는 메커니즘은 실재하지만 상한이 2가 아니라 20이다.**
  `SubtitleMultilineUITextView.swift:5` `maxExplicitLineCount = 20`, 병합 로직 `:18-30`.
- 3줄 하드 제한은 다른 표면에만 있다 — `SubtitleTextSliceControlView.swift:46,59`의
  `softWrapLineLimit: 3`.

### 타임태그 표시 규칙

- 기본 `MM:SS.CC`, 글자 크기가 커지면 `MM:SS`로 전환한다 — **확인됨**.
  포맷터 `SubtitleTimeEditing.swift:7-20`(`includesCentiseconds`),
  라우팅 `SubtitleRowTimeLabelPolicy.swift:74-95`(`display(...)`),
  전환 조건 `SubtitleEditorRowComponents.swift:923-924`
  (`shouldHideTimeTagCentiseconds = editorInterfaceSettings.textSizeStep >= 3`, 적용 `:940`;
  `SubtitleEditorPanelView.swift`에도 동일 패턴).
- 문서에 없던 동작: `SubtitleRowTimeLabelPolicy`는 절대 **프레임 번호** 표시(`.frame`, `:107-108`)도
  지원한다.
- **2026-07-30 정정(build 668 재배치)**: 편집모드 start-only 규칙은 더 이상
  `SubtitleRowTimeLabelPolicy.swift` 안에 있지 않다. 별도 정책
  `SubtitleEditorTimeTagVisibilityPolicy`(`ios/Taption/Core/Engine/Policy/SubtitleEditorRowPresentationPolicy.swift`)로
  분리됐고, `SubtitleRowTimeLabelPolicy.display(...)`가 이를 내부에서 호출해 합성한다.
  같은 파일의 `SubtitleEditorEditModeRowEmphasisPolicy`(편집모드 선택 행 볼드/비선택 회색조)도
  이 감사에서 처음 문서화한다 — 정상모드는 무영향, 편집모드 선택행=텍스트+타임태그 볼드,
  비선택행=회색 base ink(오버랩 빨강/미저장 강조/갭 회색 등 의미 있는 색은 그대로 유지).
- 자막 에디터는 선택 테두리와 타임태그가 겹치지 않도록 좌측 안전 마진을 유지한다.

### 에디터/비디오 분할 조절 (2026-07-29 정정)

**옛 서술("별도 세로 핸들 없이 자막 에디터 스크롤바에서 조절 — 세로 드래그=스크롤,
가로 드래그=폭 조절")은 미구현이다.**

- 스크롤바는 **세로 스크롤 전용**이다. `SubtitleEditorViewportAndScrollSupport.swift:690-800+`의
  `ScrollbarTouchView`에는 방향 잠금도 resize 경로도 없고,
  `point(inside:)`(`:779-781`)는 우측 16pt 캡처만, `touchesBegan/Moved/Ended`(`:789-800`)는
  `onScrollRequest` / `activeThumbGrabOffsetY`만 구동한다.
- 실제 폭 조절 오너는 **전용 ㄴ자 코너 핸들**이다 —
  `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  (`LShapeHandle`, `dragStartSubtitleWidth` / `dragStartTopHeight`,
  `EditorLayoutEditingBottomLeftHandleView`:275+), 예약 지오메트리
  `EditorLayoutSplitHandleMetrics.thickness`(`EditorWidgetLayoutTypes.swift:4, 97-98`).
  이는 오너 UI 패킷의 "비디오 좌하단 ㄴ 핸들"과 일치한다.
- 잔재(코드 결함 후보, 이 감사에서 손대지 않음): 문자열
  `AppUIStrings.swift:341 editorLayoutHorizontalResizeHandleHint`는 **참조 0건**이고,
  `SubtitleEditorPanelLayoutMetrics.swift:258`의
  `scrollbarHitWidth = 28 + EditorLayoutSplitHandleMetrics.thickness`만 흔적으로 남아 있다.

## 6) Script Authoring 모드(Voice -> Script)

- 텍스트 파일 import (`ios/Taption/Core/Release/Subtitles/ScriptTextImport.swift`,
  결선 `ContentViewModel+Import.swift:386`):
  - 빈 줄 스킵 — 확인됨(`:43-52`).
  - 한 줄당 1 세그먼트, 갭 없이 연속 배치 — 확인됨(`:111-136`).
  - **기본 길이는 2초 고정이 아니라 글자 수 추정이다**(2026-07-29 정정).
    `characterCount / charactersPerSecond`를 clamp(`:99-104`), 프로파일 `:33-36` —
    한국어 `6.0 cps / 1.2~6.5s`, 영어 `13.0 cps / 1.2~7.0s`.
    2.0초 상수는 `SRTParser.swift:127 PlainTextSubtitleSeedParser.defaultSegmentDuration`에
    남아 있으나 그 타입은 **호출처 0건인 죽은 코드**다.
- 진입/종료:
  - Voice 패널의 `Script` 버튼으로 진입한다.
  - 하단 `Voice` 라벨은 빨강 형광으로 점멸하고, 녹음 중에는 강도를 올려 표시한다.
- 스페셜 위젯 키맵 전환: `Left(이전)` / `Right(다음)` / `Restart(재녹음)` / `Record(녹음)`.
- **녹음 기본 포맷은 `wav`이고 설정에서 `m4a`를 고를 수 있다**(2026-07-29 정정 —
  옛 서술은 기본값을 m4a로 적었다). `EditorInterfaceSettings.swift:160`
  `var recordingFormat: RecordingFormat = .wav`(멤버와이즈 기본 `:277`, 디코드 폴백 `:675`).
  설정 UI는 두 값을 모두 제공(`EditorSettingsPopupView+VoiceSettings.swift:50,54`),
  레코더 매핑 `ContentViewModel.swift:2074-2080`.
  (`VoiceSegmentSpeechInput.swift:219,339`의 `= .m4a`는 시작 전 placeholder라 설정값이 덮어쓰고,
  `VoiceScriptAuthoringState.swift`의 `"m4a"`는 포맷 문자열이 빈 경우의 최후 폴백이다.)
- 녹음 결과로 현재 세그먼트 길이가 증가하면 뒤 세그먼트를 ripple shift로 연속 유지한다.
- 세그먼트별 녹음 상태머신: `idle` / `recording` / `recorded`(임시 파일 URL 포함 아티팩트 메타).
- `Restart`는 현재 아티팩트를 archive로 옮기고(임시 파일은 `*-archive-*` 백업명) 같은
  세그먼트를 다시 녹음한다.
- ⚠️ **미확인**: "듣기 상태에서 약 2초 이상 음성 업데이트가 없으면 자동 `Stop`" —
  해당 코드를 찾지 못했다. `autoStop` / `silenceTimeout` / `idleTimeout` /
  `noSpeechTimeout` / `watchdog` 및 `VoiceSegmentSpeechInput.swift`,
  `ContentViewModel+VoiceInput.swift`의 모든 `Timer`/`Task.sleep`을 훑었다. 유일한 타이머는
  명시적 `stop()` **이후**의 0.9초 finalization 폴백
  (`VoiceSegmentSpeechInput.swift:569-583`, 호출 `:381-391`)이고, 침묵 상수는 VAD hold
  0.28초(`VoiceInputEnergyVADGate.swift:17`, `VoiceInputWebRTCVAD.swift:41`)뿐이다.
  기능이 정말 없는지, 다른 이름으로 있는지 확인 필요.

### Script 저장/내보내기 (구현 완료 — 확인됨)

- SRT 저장 성공 시 녹음 artifact가 있으면 저장 폴더 아래 `basename` 디렉터리를 만들고
  `basename_00`, `basename_01`…로 export한다. 실제 폴더 생성·파일 복사·`mixdown` 저장까지
  연결돼 있다(`VoiceScriptAuthoringState.swift:224-292`, mixdown `:295-`;
  결선 `ContentViewModel+Export.swift:562-600`).
- 파일명 규칙 `:161-207`(생성 `:189-194`, 시간순 정렬 `:167-173`), 임시 파일 없는 세그먼트는
  건너뛰고 ordinal도 소비하지 않는다(`:180-184`).
- 기준 이름 우선순위 video → srt → project → `"voice"`(`ContentViewModel+Export.swift:298-303`).
- **디렉터리** 중복은 `_01` 증가(`:577-594`)지만, 디렉터리 **안의 파일명** 충돌은
  `-1`, `-2` 하이픈 규칙(`:606-618`)이다 — 문서에 없던 차이.
- 남은 범위: 사용자 지정 폴더/이름 지정 UX(대상 폴더는 선택이 아니라 유도값 —
  `ContentViewModel+Export.swift:584`, 피커 없음).

## 7) 성능 가이드

- 타임라인의 반복 연산(도트 패턴/룰러/세그먼트 계산)은 캐시 우선.
- 스윕 멀티선택/롱프레스 이동은 precomputed frame-range context를 재사용해, 드래그
  이벤트마다 정렬/프레임맵을 다시 만들지 않는다.
- 룰러는 `frame tick`, `second tick`, `label`을 서로 다른 최소 픽셀 간격으로 클러스터링하고,
  가시 구간의 첫/마지막 마크를 항상 노출한다.
- 정상 편집 경로에서는 전체 overlap 재계산 대신 base overlap + visible intersection을 쓴다.
- 세그먼트 렌더 윈도우는 frame range 기반, visible block 검색은 이진 탐색.
- 플로팅 네비게이션 오버레이는 드래그 중 center를 즉시 갱신한다. 최소 델타는 `0.01pt`
  (`KeyboardNavigationOverlayPolicy.swift:76 dragUpdateMinimumDelta` — 확인됨).
- 팝업/오버레이 활성 시 불필요한 trackpad gesture 경로를 차단한다.

### 7.1) 입력/렌더 버벅임 완화 규칙

1. 터치 위젯 점 패턴은 점별 draw 호출 대신 단일 path fill + 캐시 재사용.
2. 세그먼트 hit-test는 이진 탐색으로 nearest/contain 판정.
3. 드래그 중 계산은 `base + preview` 합성, 전체 재계산은 commit 시점으로 지연.
4. 화면에 보이는 블록만 그리되, pinned 세그먼트는 lookup 기반으로 최소 보강.
5. 편집모드 진입/해제, 멀티터치 전환, 팝업 표시를 각각 별도 상태머신으로 분리.
6. 텍스트 편집처럼 타이밍과 무관한 변경은 selection resolution context 재계산을 생략하고,
   start/end/index/fps가 변할 때만 재생성한다.
7. 스윕 멀티선택 드래그는 동일 frame 반복 입력을 무시한다.
8. 룰러 틱 렌더는 View 반복 생성 대신 Canvas 기반 라인 렌더.
9. 줌 전환 중 `viewportX`가 non-finite인 프레임은 가시 범위 비율 기반 안전 투영으로 대체.
10. 롱프레스 이동 드래그는 `같은 targetFrame + 같은 방향` 입력을 중복 처리하지 않는다.
11. 장구간 fit-view에서는 visible duration 기반으로 룰러 간격을 자동 확장한다
    (`frame tick` → `second tick` → `label` 순 spacing multiplier).
12. ⚠️ **삭제됨** — 옛 12번("자막 에디터 스크롤바가 세로 스크롤 + 가로 리사이즈를 하나로
    처리하고, 가로 우세 시 resize 모드로 잠금 전환")에 해당하는 방향 우세 판정 코드는
    존재하지 않는다. 위 §5 "에디터/비디오 분할 조절" 참조.
13. 터치 위젯 핀치 직후 짧은 구간에서는 더블탭 편집 진입을 무시한다.
14. 터치 위젯 pan 중 동일 focus frame 이벤트는 중복 전달을 생략한다.
15. 룰러 틱 렌더의 픽셀 dedupe는 `Set + sort`가 아니라 정렬 입력의 단일 패스 dedupe.
16. 폴백 룰러(`WaveformFallbackTimelineView`)는 draw pass마다 `visibleRange`를 1회만
    계산해 frame/second tick 루프에서 재사용한다.

### 7.2) 정책 코드 배치

정책 로직(입력 판단/선택 해석/색상 규칙)은 UI 파일에서 분리하고 UI 파일은 조합만 한다.
타임라인 렌더 파일(`VideoTimelinePanels.swift`)은 `hit-test` / `preview 계산` /
`visual 조합`을 함수로 분리해 state write를 최소화한다. 테스트는 정책 함수 단위로 먼저
고정하고 UI 회귀는 최소 smoke 세트로 유지한다.

C-1 이관 현황(2026-07-29 실측): `*Policy.swift` 파일 수는
`Core/Engine/Policy/` **39**개, `UX/Release/` **18**개로 Core 쪽이 약 2:1 다수다.
다만 **"UI-free 순수 정책은 전부 Core, UI 결합 표시 정책만 UX/Release"라는 서술은
엄밀히는 사실이 아니다.** 정책 파일은 실제로 약 17개 디렉터리에 흩어져 있고
(`Core/Release/Speech/Whisper` 6, `Core/Engine/Presentation` 6, `UX/Common` 5,
`Core/Release/Export` 3, 그 외 1~2씩), 양방향 반례가 있다:

- `SubtitleSegmentArrowVisibilityPolicy.swift`는 UI 비의존 순수 기하 정책인데 `UX/Release/`에 있다.
- `KeyboardNavigationOverlayPolicy.swift`는 오버레이 드래그 표시 관심사인데 `Core/Engine/Policy/`에 있다.

이관 완결을 주장하지 말고, 새 정책을 놓을 때만 위 원칙을 지침으로 쓴다.

### 7.3) 구현 기록 (완료된 최적화 — 2026-07-29 전건 코드 확인)

- `SubtitleSegmentTrackCanvasLayer`의 merge-preview 블록 정렬은 2-pass filter가 아니라
  1-pass stable partition (`SegmentTimelineChromeLayers.swift:215-229`, 조기 종료 `:216`,
  버킷 예약 `:217-220`, 결합 `:229`).
- `visibleTimelineBlocks`는 slice→array 변환 시 capacity 예약 + append
  (`SubtitleFrameTrackView+Layout.swift:241-245`), pinned 블록은 `blockLookup`(`:256-265`).
- 타임라인 블록 렌더는 `VisibleBlockLayout`(`SubtitleFrameTrackView.swift:1240-1253`)의
  사전 계산 `startX/endX`를 `SegmentTimelineRenderBlock(rect:)`으로 전달해 Canvas draw
  루프에서 frame→x 재계산을 제거한다(`:2003-2016`).
- `overlappingIDsForBlocks`는 빈 입력 / 빈 constrained set / 세그먼트 1개 이하를 조기 종료
  (`SubtitleFrameTrackView+Layout.swift:66`, `:67-69`, `:80`).
- 총 프레임 추론은 `FrameClockSync.maxUpperFrame(for:fps:)`로 모아 계산
  (정의 `FrameClockSync.swift:540-548`; 호출 `SubtitleFrameTrackView+Layout.swift:43`,
  `ContentViewModelTimelineCacheSplice.swift:144,480`,
  `ContentViewModel+TimelineFrameSidecars.swift:195`, `SubtitleBoundarySnapFeedback.swift:39`,
  `ContentViewModel+SubtitleDrag.swift:622`).
- `focusedCenterFrame`은 선형 탐색 대신 ID lookup dictionary
  (`SubtitleFrameTrackView+Layout.swift:46-58`, 해석 `:55`, 호출 `SubtitleFrameTrackView.swift:1436`).
- iPad landscape에서 타임라인 텍스트 편집으로 키보드가 떠도 레이아웃은 pad 구조를 유지해
  비디오 위젯 크기가 편집 모드 진입/종료로 흔들리지 않는다.
- 블록 fill/stroke 계산은 `visualStyle` 단일 해석 경로로 통합.

## 8) 검증 체크리스트

- 탭 선택, 롱프레스 이동, 화살표 트림이 서로 간섭하지 않는다.
- 붙이기 1회 멈춤 후 추가 드래그에서만 길이 조절이 시작된다.
- `Delete`가 대상 세그먼트만 제거한다.
- 텍스트 import가 빈 줄을 생성하지 않는다.
- Script 모드에서 세그먼트 길이 증가 시 뒤 세그먼트가 연속 유지된다.
- 자막 세그먼트 텍스트가 길어도 블록 높이에서 계산된 줄 수를 넘지 않고, 초과분은
  단일 tail `...`로 안정적으로 축약된다(§5 표시 규칙 기준).
- 플레이헤드는 확대/축소 중에도 가시 범위에서 중심 유지 우선으로 동작한다.

## 9) 현행 기본값

- 스페셜 터치 위젯은 모드별 키맵 구조를 유지한다(일반/Script 모드 분리).
- 녹음 기본 포맷 `wav`, Settings에서 `m4a` 선택 가능.
- 무음 제거 임계값 기본 `0.2s`, 범위 `0.1 ~ 2.0`
  (`EditorInterfaceSettings.swift:118` `defaultSilenceRemovalThreshold`, 적용 `:165`,
  경계 `:116-117` — 확인됨).
- 세그먼트 이동 롱프레스 `0.4s`.
- 자석 스냅 강도 step 기본 `0`(배율 1.0) → 24~60fps에서 6프레임.
