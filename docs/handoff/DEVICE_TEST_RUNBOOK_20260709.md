# Device 테스트 러너북 (2026-07-09) — 오너 iPad 실기기 검증

> 오너가 iPad 실기기로 직접 재현/관찰하고, KPD가 로그/스크린샷으로 판정한다.
> Dex는 (1) 최신 빌드 설치 + (2) 자동 러너 몫(perf/touch/project-open)을 담당한다.
> **전제 빌드:** 브랜치 HEAD `c2be465`(이상) — KPD-053 스크럽 키보드 + KPD-056 `<<`/`>>` 연타 키보드(2차 grace) +
> KPD-055 project-open 계측 + 버그배치 A #1/#2 포함. **이보다 옛 빌드면 신규 항목 무효** → Dex 재설치 후 진행.
>
> **★ 오너 요청 "묶어서": 한 세션에 아래 A항목을 순서대로 다 재현하고, 세션 끝에 로그 1회 export → KPD가 일괄 판정.**
> 시각 항목은 스크린샷 함께. (항목별 왕복 대신 배치 1회.)
>
> 로그 캡처: 각 테스트 후 앱에서 로그 export(`TaptionLogs<시간>.txt`) → KPD에 공유. 시각 항목은 스크린샷.

## A. 오너 수동 (사람 관찰/제스처 필요) — 우선순위 순

### A1. [KPD-053 / 버그배치 A#2] 편집 중 캔버스 스크럽에 키보드 유지 — ✅ 통과(로그 `...215619`)
- 재현: 자막 탭 **편집(키보드 up)** → **캔버스(미니 오버뷰) 좌우 스크럽**. 트랙패드/터치위젯 드래그도.
- 상태: 오너 검증 통과(연타 구간 `is_editing=True` 유지). 회귀 확인용으로만 재실행.

### A1b. [KPD-056] `<<`/`>>` 경계점프 **연타** 시 키보드 유지 ★재검증(2차 grace 수정)
- 재현: 자막 **편집(키보드 up)** 상태에서 `<<` 또는 `>>`를 **빠르게 연타**(수십 회) → 손 뗌.
- 수용(로그): (a) 키보드 유지, (b) 연타 후 `become_attempt` 폭주/렉 없음, (c) `explicit_keyboard_hide_queued`·
  `editor_session_exited` **미발생**. ※ 직전 로그(`...224606`)는 연타 ~1초 후 `explicit_keyboard_hide_queued`로 사라졌음.

### A2. [#8 ipad-keyboard-spurious-popup-stuck-dismissal] 원치 않는 키보드 팝업/안 사라짐
- 재현: 신고된 워크플로우(자막 선택/편집 진입·이탈, LOCK/연속편집)에서 키보드가 의도 없이 뜨거나 남는지.
- 수용: 신고 동작 후 키보드가 안 뜨거나 안 남고, 의도된 편집 진입은 정상. `keyboard_visible`/`keyboard_height`/
  pending explicit hide/retention/first responder/`text_focus` phase로 판정.

### A3. [#9 restore-external-keyboard-input-regression] 외부 키보드 단축키/입력 복원
- 재현: **외부(블루투스/매직) 키보드** 연결 → Space, F2, Ctrl+Delete, Tab, 화살표 반복, modifier+화살표 경계조정,
  Up/Down 행이동, Esc 편집종료, Enter/Shift+Enter, 커서/transfer.
- 수용: `external_keyboard_route_restore` 매트릭스 전 경로 통과(단일 키 이벤트 1개론 불충분).

### A4. [#10 hardware-keyboard-inline-subtitle-edit-mode] 외부 키보드 인라인 편집
- 재현: 외부 키보드 연결 상태로 편집 진입 → 소프트키보드 리프트 없이 노란 편집/커서 상태. 외부 키보드 없을 땐
  정상 소프트키보드 리프트. 연결/해제 전환.
- 수용: `hardware_keyboard_present=true`, 편집 소유/포커스 커밋, 합성 키보드 리프트 없음, 무-하드웨어 대조 통과.

### A5. [FCPXML item#2] 저장→재오픈→recents→autosave 왕복
- 재현: 프로젝트를 **FCPXML로 저장** → 앱 종료 → **프로젝트 브라우저**와 **recents** 양쪽에서 재오픈 →
  클립 spine·자막·선택 클립·플레이헤드 복원 확인. 저장 반복 시 `<name>_<시간>.srt` **백업 1개** 유지.
- 수용: 재오픈 시 편집상태/자막 정상 복원, .srt 백업 정확히 1개 교체, FCP/루마에서도 열림(선택).

### A6. [FCPXML item#3] 클립 트림 시 자막 재싱크
- 재현: 클립 길이조정(트림, ripple) → 자막이 **원본 말(source frame)**에 붙어 이동. 경계 걸친 자막=경계 클립,
  컷 넘는 자막=컷에서 분할.
- 수용: 트림 후 자막이 같은 단어 위 유지, 완전 벗어난 자막 미출력, Taption→FCP→Taption 왕복 프레임정확.

### A7. [#4 manual-vad-cut-boundary] 오디오 확정 컷
- 재현: **토킹헤드(같은 배경) 클립**에서 manual-VAD 스캔 → 시각적으로 veto되던 진짜 편집컷이
  `audio_confirmed`로 살아나는지. 룰러 삼각핸들 드래그/롱프레스로 경계 스냅.
- 수용: 진짜 컷이 speech 경계에 스냅되어 `audio_confirmed`, subtle-change 오탐은 여전히 reject.

### A8. [버그배치 A#1] landscape 재생메뉴 위치
- 재현: landscape 편집모드에서 재생메뉴가 **중앙 기본**, 영상 폭을 좁혀 control이 더 왼쪽일 때만 **좌측 이동**
  (오른쪽으로는 안 감).
- 수용: 시각 확인(중앙 기본 + 좌측만).

### A9. [버그배치 A#5] 편집모드 플레이헤드 알약 핸들
- 재현: 편집모드 진입 → 플레이헤드 알약 핸들이 보이는지.
- 수용: 시각 확인(핸들 표시). ※ 안 보이면 KPD가 `showsPlayheadMarker`/`PlayheadVisualState` 편집모드 분기
  수정 착수(실기기 화면 근거 필요).

### A10. [버그배치 B] 편집 렉 / stale-render / "튕김"
- 재현: 세그먼트 300+ 프로젝트에서 (1) 저줌 0% 드래그 렉, (2) 선택/드래그/스크럽/화이트모드 전환 시 자막트랙
  시각 정상, (3) "튕김" 발생 시점.
- 수용: (1) 체감 렉 개선 + reset 로그 폭주 없음, (2) stale-render 없음, (3) `exit_request_routed`의
  `source`/`seconds_since_last_explicit_seek`로 오터치 vs 라우팅버그 분류.

## B. Dex 자동 러너 (`run_beta_device_test.sh`, 사람 관찰 불필요)

### B1. [#5/#6 perf] reactive-body 저줌 paired proof
- `AISS_NLE_REACTIVE_BODY_TRACE=1`로 flag-off/on 4종(`_TEXT_FOCUS_LOD`/`_STATIC_SURFACE_TRANSFORM`/
  `_LOW_ZOOM_LOD`/`_SEGMENT_SURFACE_LAYER`) 0% 줌 드래그 측정(`analyze_reactive_body_reeval_cost.py`).
  가드레일: 시뮬레이터 무효, proof 전 default-on 금지.
### B2. [#6 touch-latency] touch-to-photon
- 동방향 2지 슬라이스 + 플레이헤드/뷰포트 드래그 physical `touch_event_source=ui_touch`, p95 개선, 시각 drift 없음.
### B3. [#7 project-open] 열기 타이밍 게이트
- 대형 자막 프로젝트 + Photos 백업 프로젝트 각 1개로 `project_open_trace_id` 체인(row touch→shell→first-paint→
  media→waveform→open-complete) 임계 내.

## C. 게이트(선결정 필요, 지금 실행 불가)
- **#11 recognition (Medium 모델)**: license/commercial-use/checksum/byte 결정 선행 → 이후 install/relaunch proof.
- **#13 iPhone/portrait**: Release 타깃에 iPhone 포함 빌드 선행 → 저사양 iPhone proof.
- **#14 STT2 ensemble / #15 RNNoise**: hidden/internal, license·provenance·perf 게이트.
