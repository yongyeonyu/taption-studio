# Taption Studio KPD 즉시 작업 지시

> 이 문서는 현재 shift에서 KPD가 바로 이어서 수행할 미완료 작업만 둔다.
> 장기 백로그는 `docs/planning_queue/ACTION_ITEMS.md`, 상시 규칙은
> `AGENTS.md`, 검증 절차는 해당 `.agents/skills/*/SKILL.md`가 소유한다.
>
> 최종 갱신: 2026-08-04 (오전 shift, 원인 확정·수정 반영)
> 현재 기준선: `main` / `99d8e827834f06204eb7ff4784623a33c3d37451`
>   + 미커밋 P0 수정 worktree (커밋·푸시는 오너 지시 대기)
> 신규 후보: `00.00.26 (27)` / `com.taption.studio` (미커밋, 로컬 준비)
> 직전 후보: `00.00.25 (26)` — 실기기 재현 세션 로그로 원인 확정 완료

## P0 — 원인 확정 완료, 실기기 PASS 검증만 남음

`00.00.25 (26)` 실기기 재현 세션(automation session
`962536F5-84D4-4670-9705-F7634B6B9350`, 2026-08-03T20:23~22:57Z, iPad Pro
12.9 6세대)의 container 로그에서 P0-1·P0-3 원인을 확정하고 최소 수정을
적용했다. 전체 분석은
`ios/Reports/20260804-p0-editmode-keyboard-churn-diagnosis/DIAGNOSIS.md`.

### 확정된 원인과 적용된 수정 (미커밋)

1. P0-1 (모드 전환 중복 표면): `editorUIMode`가 순간 키보드 높이(80pt
   문턱)로 분기 정체성을 결정해, UIKit responder 교체의 498→0→498
   collapse가 편집 세션 중 editing→normal→editing 재마운트 바운스를
   유발했다(연필 1회 진입에 host 6개 생성, 전부 같은 store generation이라
   세대 중재 불가). 수정: 세션 생존 + 명시적 Hide 부재 + 소프트웨어
   키보드 경로일 때 collapse를 1초 settle까지 보류
   (`EditorKeyboardLayoutPolicy.defersKeyboardCollapse`,
   `EditorCanvasView+Keyboard.swift`, `EditorCanvasView.swift`).
   명시적 Hide는 기존대로 즉시 적용, owner-667 복구는 settle 후 유지.
2. P0-3 (Hide 후 키보드 재출현): focus-context `.none` teardown이
   `clear()`를 기본 인자(preservingExplicitKeyboardHide=false)로 호출해
   typed-Hide withhold를 지웠고, 36ms 뒤 retention responder가 가드를
   통과해 키보드를 460pt로 재소환했다(22:45:00.789→00.825→01.336 체인).
   수정: 다른 두 teardown과 동일하게 suppression 상태를 전달
   (`EditorCanvasView.swift` onChange(currentKeyboardFocusContext)).
3. 진단 registry 오염: dismantle된 host가 후속 window_detached 이벤트로
   registry에 부활해 `registered_subtitle_host_count`가 단조 증가(2→7,
   12분 뒤에도 유지). 수정: dismantle 요청 이후 재등록 차단
   (`TimelineTrackHostView.swift`). 이제 이 카운트가 "authoritative host
   정확히 하나" 증거로 다시 유효하다.
4. P0-2 (전체 이동 표면): build-26 세션의 단일 이동(1개 자막, 75 입력,
   미변경 종료)은 이상 없음(replacement 정합, mismatch 0, 0.33ms <
   4.167ms). 다만 다단계 재정렬·저배율·Cancel 경로는 미재현 — 실기기
   재검증 항목에 포함.

### P0-2 실기기 FAIL 관찰 (00.00.26 (27), 2026-08-04 09:11 KST 스크린샷)

- 전체 자막 이동 중 replacement(검정 배경·흰 텍스트·빨간 테두리)는 이동
  자막과 영향 자막 모두 정상 표시된다.
- FAIL: 이동 중인 자막의 **원래 위치 파란 선택 테두리**가 첫 move input
  이후에도 캔버스에 남는다(플레이헤드 F 90161 부근, 원래 frame 위치에 파란
  사각형이 인접 replacement 위로 겹침). canonical outline·다이아몬드는
  숨겨졌으나 선택 chrome(파란 선)은 숨김 대상에서 빠져 있다.
- 추적 단서: `subtitle_segment_live_selection_applied` 이벤트의 발행 주체,
  retained host의 selected-segment stroke, static render surface의 selection
  signature(`dynamic_selection_excluded_from_static_signature`), SwiftUI
  fallback 선택 오버레이 중 move 세션 시작 시 숨김에 포함되지 않는 표면을
  찾아 canonical hidden 집합에 선택 chrome을 포함시킬 것.
- 수정 후 같은 흐름(이동 시작→다단계 재정렬→release/cancel)을 재검증하고
  다음 설치는 `00.00.27 (28)`로 올린다.

### P0-1 실기기 FAIL 관찰 (00.00.26 (27), 2026-08-04 09:12 KST 스크린샷)

- 편집 모드 진입(키보드 표시) 후 자막 세그먼트 레인이 깨진다: 플레이헤드
  (F 90161) 위 "남자친구가…" 블록은 정확하지만, 그 좌측 구간의
  "근데 여자애는…"(25:00.15) 블록이 소실되고, 우측에는 현재 구간과 무관한
  다른 시간대 자막("결혼하면 사유가 있어요", "그래서 이 표는 추가되는 게
  아니라 교체돼야 돼요")이 연속 블록으로 표시된다.
- 즉 바운스 제거(D1) 이후에도 편집 host의 세그먼트 투영이 잘못된 frame→X
  또는 stale node 재사용으로 오염된다. 같은 세션 container 로그에서
  `subtitle_mode_transition_retained_text_audit`(이제 registry 정화로 신뢰
  가능), `subtitle_segment_surface_stale_snapshot_suppressed`,
  `subtitle_mode_transition_geometry`의 logical width/offset을 F 90161
  전환과 대조해 host 중복이 아닌 **단일 host 내부 stale/오투영 노드**
  가설부터 검증할 것. 편집 진입 시 viewport 958 vs normal 1366의
  content width lease가 텍스트 노드 재배치에 적용됐는지 확인.
- 이 P0-1/P0-2 FAIL 수정이 오너 배치 잔여 항목(2·3·8)보다 우선한다.
- 2026-08-04 09:4x 로그 분석 확정: window-resident host는 항상 1개
  (registry 수정 정상 작동). 결함은 **한 host의 렌더 클럭에 두 geometry
  발행자가 경합**하는 것 — 09:12 재현에서 편집 host C11252AC가 같은
  타임스탬프에 offset -90913.5(vw 958.22, 노드 7)와 offset
  +479.11(=vw/2, frame 0 중심, vw 958.22, 노드 5)로 번갈아
  vector_render를 수행했고, window_attached 순간의 frame input이
  +479.11이었다. +479.11 발행자가 인트로 자막("안녕하세요…")을 현재
  화면에 겹쳐 그린다. 다음 단계: 같은 구간의
  `timeline_render_clock_segment_consumer_wiring`(19건)과 lifecycle의
  `clock_instance_id`를 대조해 두 발행자(정상 타임라인 vs frame-0 중심
  기본값 — 신규 클럭 인스턴스 초기값 또는 두 번째 lane의
  updateViewportGeometry)를 특정하고, 편집 진입 시 기본값 geometry
  발행을 prepared packet으로 대체하거나 발행자를 단일화한다. 관련
  이중 폭 948.98 vs 958.22도 같은 두 발행자의 차이로 추정.
- clock 11 대조 완료: 나쁜 offset은 정확히 +viewportWidth/2
  (479.11=958.22/2, 474.49=948.98/2) — `centerOnFrame(0)` 형태의 기본값
  geometry가 편집 진입 후에도 SwiftUI update마다 반복 발행된다(32.460,
  32.666, 32.682, 32.935 — 정상 재조정 직후에도 재발행). 다음 창 작업:
  `TimelineTrackHostView.swift`의 `synchronizeRenderClockGeometry()` 호출
  주체와, 같은 renderClock(인스턴스 11)을 쥔 편집 브랜치의 두 번째
  SwiftUI 뷰(기본 초기화된 viewport state 보유)를 찾아 그 뷰의 geometry
  발행을 prepared packet 값으로 시드하거나 발행 자체를 제거한다. frame 0
  으로의 정당한 점프(⏮)와 구분해야 하므로 맹목 필터는 금지.

### 남은 작업 — 실기기 물리 검증 (00.00.26 (27))

- `00.00.26 (27)` 설치본으로 대표 프로젝트에서 재현한다. build-26 로그가
  비교 기준선이다.
- P0-1: 같은 위치 왕복 반복.
  `subtitle_mode_transition_geometry`에서 한 store generation 안에
  editing→normal→editing 바운스가 없어야 하고, 이전 host 본문·테두리
  겹침/빈 표면이 없어야 PASS.
- P0-3: 연필 진입 즉시 편집 상태·커서 공개, 소프트웨어 Hide 후 키보드
  재출현(`keyboard_show`)이 없어야 PASS. 새 이벤트
  `collapse_deferred_for_live_session`, `collapse_settle_scheduled/applied`
  로 settle 동작을 확인한다.
- P0-2: 다단계 재정렬(2개 이상 순서 변경), 저배율 density/strip, Cancel,
  release 각각에서 원위치 잔재 없음을 확인한다.
- 검증 후 같은 세션의 container 로그를
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/collect_device_automation_log.sh`로 수집한다. iCloud
  `TaptionLogs` 업로드는 현재 고장 상태(ACTION_ITEMS 대기열 #7)라 실기기
  판정에 쓰지 않는다.

## 현재 후보 증거 — 서로 별개로 취급

증거 디렉터리: `ios/Reports/20260804-p0-editmode-keyboard-churn-diagnosis/`

- 진단 근거 로그: `Automation/20260804-080212-ipad-pro-129-latest.jsonl` /
  `-input.jsonl` (build 26, 같은 재현 세션)
- 집중 테스트 r3: `focused-tests-r3.xcresult` — 202 total / 202 passed /
  0 failed / 0 skipped (지정 5개 suite + EditorUIModeTests +
  EditorExplicitKeyboardHideStickinessTests + 릴리즈 체크포인트)
- 서명 Release 빌드: `release-build-r1.log` — BUILD SUCCEEDED
- iPad 설치/readback: `ipad-install-r1.log` — 진행 로그 확인 후 판정.
  설치·readback 성공은 물리 동작 PASS를 뜻하지 않는다.
- 버전 검증: `Scripts/validate_version.sh` OK (00.00.26 / 27, 활성 릴리즈
  노트 1개), 문서 검증 OK
- TestFlight: `00.00.26 (27)`은 업로드하지 않았다. 직전 `00.00.25 (26)`
  delivery `4ffc1d77-6a36-4a43-ac69-41fe6fdb8ca0` (VALID, internal only).

## 버전 라벨 안전 규칙

- `00.00.26 (27)`에 포함되지 않은 앱 코드를 추가 수정해 새 기기 설치 또는
  TestFlight 후보를 만들 때는 `taption-release-version` 절차로 다음
  patch/build를 사용한다. 라벨 재사용 금지.
- 테스트, build, 서명, 설치/readback, 물리 관찰, TestFlight 상태를 각각
  별도 증거로 보고한다.

## 오너 요청 대기열 (2026-08-04 batch)

오너가 7건의 수정 요청을 대기열에 등록했다(무음 자막 "+" 버튼, 색상 테마
전면 개편, 학습 팝업 통일, 프로젝트 열기 팝업, 화살표 라운드, 음성 메뉴
겹침, iCloud 로그 업로드 고장). 상세는
`docs/planning_queue/ACTION_ITEMS.md`의 "Queued — owner batch 2026-08-04".
오너의 `한 번에 실행해` / `전체 진행` 지시 전에는 착수하지 않는다.

## 이번 P0 밖의 미해결 물리 게이트

- 비디오 surface의 direct touch와 mouse/trackpad drag가 자막 editor
  scroll을 탈취하지 않는지.
- marker/memo double tap과 shuttle 전환의 소유권.
- iPhone burn-in export의 HEVC, 방향, FPS, 오디오와 첫/중간/마지막 자막
  픽셀.

## 오너 결정 대기

1. `mediaSession` 홈 이탈: 현행 임시저장 유지 또는 자동 프로젝트 생성.
2. 초록콩을 현재 타원/네모 축소형으로 유지할지 원형으로 되돌릴지.
3. 홈 미디어세션 썸네일 기준: 현행, 기록 추가, 아이콘 중 하나.
