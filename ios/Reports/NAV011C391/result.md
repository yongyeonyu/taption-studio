# NAV011C391 · 메인 재생 자막·클립·컷 경계 이동

일반/편집 모드의 `<<` / `>>`가 현재 플레이헤드 기준 가장 가까운 자막 시작·끝, 비디오 클립 시작·끝, 검출/수동 컷 경계에 멈추도록 수정했다. 같은 프레임은 한 번만 방문하고 경계 위에서는 그 이전·다음 경계로 이동한다. 기존 마커와 타임라인 시작/끝도 유지한다.

## 원인과 변경

- 편집 모드의 `EditingSubtitleTransportNavigationPolicy`는 인접 자막의 시작만 선택했다. 일반 모드의 통합 경계 정책을 함께 사용하도록 변경하고, 실제 목적 프레임의 자막만 caret 대상으로 선택한다. 무음의 컷도 이동 대상으로 유지하며 자막을 만들지 않는다.
- 일반 재생 `ContentViewModel+Playback.swift`는 NLE clip edge만 넣고 컷 후보를 빠뜨렸다. 컷 후보 프레임을 합치고 기존 컷 revision을 캐시 키에 포함해 추가/이동/삭제가 즉시 반영되게 했다.
- `EditorCanvasView+LandscapeEditingFrames.swift`는 편집 상태와 키보드 보존을 유지하며 정확한 목적 프레임을 전달한다. 같은 자막 내 이동은 기존 responder를 유지하고, 다른 responder를 취득할 때는 `ProgrammaticCaretRestoreSelection`으로 컷 프레임을 보존한다. 일반 모드의 중심 정렬에도 같은 컷/마커 목록을 전달한다.
- 기존 프레임·seek·focus 소유자를 재사용했다. 컷 판정, 원본/FPS, 자막 타이밍, 저장 형식은 변경하지 않았다. 편집 모드의 인접 자막 전용 기대는 이번 대표님 요구로 교체했다.

## 집중 검사

- Simulator build/test exit0, exact29/29 PASS, 실패·스킵·누락0. xcresult의 각 selector를 요청 목록과 대조했고 zero-execution gate를 통과했다.
- 자막 내부 clip/cut 순서, 중복 경계, 무음/자막 없음, 양 끝, marker, 60000/1001fps의 정확한 프레임, 컷 캐시 추가·이동·삭제, 기존 selection/half-open 범위와 콜백 동기 게시를 검사했다.
- 컷 후보를 빼면 목적지가 30에서60으로 달라지는 negative control을 포함했다. 원래 NLE clip edge 동작도 재검증했다.
- 동결된 6개 소스/테스트 파일 해시가 모든 실행 후 동일하다. owner-aware build lock과 기존 컴파일 플래그/DerivedData를 사용했다.

## 실제 시뮬레이터 버튼

TaptionFIX006C351(iOS27), 기존 30초 통제 영상/자막과 실제 NLE 분할 fixture를 사용했다. 실행 로그는 두 clip, 450프레임 clip 경계, 총900프레임을 확인한다. 자막 표시 경계는 앱의 가져오기 결과330/660프레임이다.

- 일반 모드 `>>`: 330 → 450 → 660. `<<`: 660 → 450.
- 연필 편집 모드 `<<`, `>>`: 450 → 330 → 450. 1초 후에도450 유지, editingSession1/focusedReg1/textResponder1.
- 편집 모드 무음/끝 왕복: 450 → 660 → 900 → 660 → 450. editor/timeline row count3 유지. 자막 자동 생성 없고 돌아온 후 caret·편집·키보드 유지.
- 실제 `button.video.prevCut`/`button.video.nextCut` 입력 후 화면의 프레임 값을 독립 기대값과 대조했다. RemoteControl selector1/1 PASS, 명시적 quit로 세션/빌드 lock을 정상 종료했다.

검수 근거: `commands/39102~39104-result.json`, `commands/39103-editing-cut.jpg`, `runtime-verdict.json`, `ui-selector-verdict.json`.

## 제한/보존

시뮬레이터는 `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`인 통제 입력이다. UI playhead/경계/편집 상태 관측이며 실제 영상 decoder 재생이나 실물 키보드 증거는 아니다. 검출 컷의 추가/이동/삭제는 집중 모델 검사로 검증하고, 화면에서는 NLE clip 경계를 직접 확인했다.

대표님이 사용 중인 iPad에는 연결·설치·재실행·UI 자동화를 하지 않았다. 사용자 프로젝트·57/78 대기열을 읽거나 쓰지 않았다. 새 후보 버전/TestFlight는 추가하지 않았고, 다음 기기 설치 후 실제 버튼 검증을 temp.md에 유지한다.
