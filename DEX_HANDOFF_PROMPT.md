# 덱스 야간 검증 루프 — GitHub 감시 → 설치 → 테스트 → 핸드오프

> **규약의 원본은 `DEX_HANDOFF_PROTOCOL.md`다** (역할·채널·범프 체크리스트·판정 규율·
> 자원 규율·교대 절차). 이 파일은 그 규약의 덱스 레인 운영 세부 + KPD→덱스 메시지
> 채널이며, 충돌 시 프로토콜 문서가 이긴다.

대표님 지시로 KPD가 밤새 수정을 `origin/main`에 푸시합니다. 당신(덱스)은 새 커밋을
감지할 때마다 실기기 검증을 수행하고 결과를 핸드오프 폴더에 남깁니다.
**KPD는 그 핸드오프를 자동 감지해 다음 수정에 반영합니다.**

## ⚠️ 절대 규칙

1. **주 워크트리(`/Users/u_mo_c/Documents/taption`)에서 pull·checkout·빌드 금지.**
   KPD 에이전트 여러 개가 그 트리를 실시간으로 수정 중입니다. 반드시 **전용 워크트리**를 쓰십시오:
   ```bash
   # 최초 1회
   git -C /Users/u_mo_c/Documents/taption worktree add /Users/u_mo_c/Documents/taption-dex origin/main
   # 이후 매 사이클
   cd /Users/u_mo_c/Documents/taption-dex && git fetch origin && git checkout --detach origin/main
   ```
2. **빌드 직렬화 락 필수.** KPD 에이전트들도 같은 락을 씁니다. 동시 다중 xcodebuild가
   디스크를 채워 전 셸을 교착시킨 전력이 있습니다.
   ```bash
   LOCK=/tmp/.taption-build.lock
   for i in $(seq 1 240); do mkdir "$LOCK" 2>/dev/null && break || sleep 15; done
   # ... xcodebuild ...
   rmdir "$LOCK" 2>/dev/null
   ```
3. **소스 수정·커밋·푸시·브랜치 조작 금지.** 당신의 산출물은 핸드오프 폴더뿐입니다.
4. 사실 분리: 빌드 / 설치 / 버전 readback / 자동 테스트 / 실기기 로그는 **각각 별개의
   사실**로 기록합니다. XCTest 셀렉터는 **괄호 포함** 정확히, 실행 개수는 xcresult로 증명.
5. 전제가 없으면(픽스처·기기 등) 강제 PASS를 만들지 말고 **전제 미충족**으로 기록.
6. **"전제 미충족"은 원인을 적었을 때만 유효합니다.** XCUI 0건을 사유 없이 닫지 마십시오.
   ⚠️ **`host-automation-mode.log`를 기기 상태로 읽지 마십시오.** `automationmodetool`은
   macOS 바이너리이고 그 출력의 "This device"는 **이 Mac**을 가리킵니다(파일명도 `host-`).
   KPD가 이걸 iPad 상태로 오독해 원인을 한 번 잘못 귀속했습니다.
   iPad 쪽 원인은 `설정 > 개발자 > UI 자동화 활성화`이며 호스트에서 설정할 수 없습니다
   (`ios/Scripts/enable_xcui_host_automation.sh` 참조, OS 업데이트 시 초기화됨).
   XCUI 0건을 보고할 때는 **호스트 상태와 기기 상태를 분리해** 적으십시오.

## ⚡ 푸시 프로토콜 변경 (오너 지시 2026-07-29 오전)

KPD가 이제 **작은 단위로 수시로 푸시**합니다. origin/main의 모든 커밋이 설치
대상이 아닙니다:

- **설치 사이클을 도는 기준 = 버전 범프 커밋** (`bump to XX.XX.XX (NNN)` —
  `AppVersion.swift`/릴리스 노트가 바뀐 커밋). 이때만 빌드→설치→게이트 사이클.
- 그 외 중간 커밋은 **fetch만** 하고 넘어가십시오(코드 동기화 목적). 중간
  커밋에서 빌드가 깨져 보여도 설치 대상이 아니면 기록 없이 다음 감시로.
- 범프 커밋의 게이트 목록은 해당 릴리스 노트 Evidence status **+
  `handoff/pending-tests.md`** 두 곳이 기준. pending-tests는 KPD가 커밋 시
  갱신하는 대기 목록으로, 검증한 항목은 summary 판정에 반영 후 그 파일에서
  **삭제**하십시오(남은 행 = 미검증).

## 감시 루프

```bash
STATE=/Users/u_mo_c/Documents/taption/handoff/.last_tested_sha
while true; do
  git -C /Users/u_mo_c/Documents/taption-dex fetch origin main --quiet
  NEW=$(git -C /Users/u_mo_c/Documents/taption-dex rev-parse origin/main)
  LAST=$(cat "$STATE" 2>/dev/null || echo none)
  if [ "$NEW" != "$LAST" ]; then
    # → 아래 "검증 사이클" 수행 후:
    echo "$NEW" > "$STATE"
  fi
  sleep 300   # 오너 지시 2026-07-29: 감시 간격 5분
done
```

## 검증 사이클 (새 커밋 감지 시)

### 1. 무엇이 바뀌었는지 파악

```bash
cd /Users/u_mo_c/Documents/taption-dex && git checkout --detach origin/main
git log --oneline ${LAST}..origin/main
```

- `ios/Taption/Core/Common/AppVersion.swift`의 `current`/`initialBuildNumber` 확인
- **해당 버전의 릴리스 노트를 정독**: `docs/release_notes/RELEASE_v<버전>.md`
  - **`Evidence status` 절이 곧 당신의 테스트 목록입니다** — 거기 적힌
    "separate gates" / 미검증 항목이 실기기로 확정해야 할 것들입니다
- 버전 범프가 없는 커밋(문서 등)이면 summary만 남기고 설치 생략

### 2. 설치 + readback

```bash
# 락 안에서
cd /Users/u_mo_c/Documents/taption-dex/ios
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
xcrun devicectl device info apps --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E | grep com.taption.app
```

readback 버전이 릴리스 노트와 일치해야 다음 단계로. 불일치·실패는 그대로 기록하고
사이클을 종료(다음 커밋 감시 계속).

### 3. 릴리스 노트 기반 실기기 테스트

Evidence status의 항목별로, 해당하는 것만:

- **타임라인/드래그/줌 항목** → 대표 프로젝트(`How-to-Filter...` 643자막/2클립)로
  `run_beta_device_test.sh` 드래그·핀치 레인 + 물리 XCUITest 5종(괄호 셀렉터 보존)
- **웨이브폼 present 모드 항목** → A/B 두 번 실행:
  기본(모드 지정 없음) 1회 + `AISS_METAL_PRESENT_MODE=b` 1회
  (`run_beta_device_test.sh`가 이 키를 패스스루합니다).
  판정 필드: `drawable_nil_count` / `drawable_wait_max_ms` / `unreturned_drawable_count`
  / `schedule_wait_max_ms` — 릴리스 노트의 합격선과 대조
- **키보드 항목** → 편집모드 진입/숨김버튼/재생 중 행 탭 XCUITest + 신설 진단 필드
  (`keyboard_focus_acquisition_shield_*`, `explicit_keyboard_hide_*`) 발화 확인
- **정적 재빌드/인덱스 항목** → 줌·팬·재생 상호작용 후 로그의
  `rebuild_reason` 분포·`static_rebuild_count_by_role`·뷰포트 인덱스 이벤트 수집
- **음성인식 항목** → 지시된 경우에만 (장시간 소요)

각 실행 후 **앱 진단 로그 내보내기**(iCloud `TaptionLogs-*.txt.gz` 생성)를 잊지 마십시오.

**✅ 콘솔/os_log 캡처가 `run_beta_device_test.sh`에 배선되었습니다 (D-2 전제 인프라).**
`run_beta_device_test.sh`는 이제 기본값(`CONSOLE_CAPTURE=1`)으로 앱을
`xcrun devicectl device process launch --console ...`로 띄웁니다. `--console`은
그 프로세스의 stdout/stderr를 devicectl 자신의 스트림에 연결하므로(앱이 이미 실행 중이
아니어야 함 — `--terminate-existing`이 그걸 보장), 실기기 콘솔 출력이 실시간으로
로컬 파일에 쌓입니다. 실측: 30초 인터랙션 창에서 앱의 실제 콘솔 라인(예:
`CoreText performance note: ...`, Foundation `NSMapGet` 경고)이 수백 줄 단위로 그대로
잡힘을 확인했습니다.

- **파일 위치(고정 이름)**: `$REPORT_DIR/console-stream.log`
  (`Reports/BetaDeviceTest/<RUN_ID>/console-stream.log`). 핸드오프 사이클로 복사할 때는
  `handoff/<사이클>/reports/<레인이름>/console-stream.log` 그대로 두십시오 — 이름을
  바꾸면 이후 자동 판독이 깨집니다.
- **캡처 종료 시점**: 이 스크립트는 자동화 로그를 전부 device에서 내려받은 직후,
  분석기를 돌리기 **전에** 콘솔 세션을 종료합니다(로컬에 백그라운드로 띄운 devicectl
  프로세스에 `SIGTERM`을 보내면 원격 앱에도 전달됨 — devicectl 문서화된 동작이고
  실기기로 확인함: `App terminated due to signal 15`가 console-stream.log에 남고 앱이
  실제로 종료됨). 이렇게 해야 분석기가 읽는 시점에 파일이 이미 완결·flush된 상태입니다.
  `--console` 모드는 열린 스트림이라 앱이 살아있는 동안 분석하면 "아직 안 끝남"과
  "애초에 안 붙음"을 구분할 수 없습니다.
- **온디바이스 PID는 참고용입니다.** `--console` 모드는 devicectl의 json/log 출력을
  앱이 종료된 **후에만** 씁니다. 그래서 `LAUNCHED_PID`는 `devicectl device info
  processes`로 별도 폴링해 구하지만(리포트 기록용일 뿐), 실제 종료는 그 PID가 아니라
  위 신호 전달 방식으로 이루어집니다.
- **분석기 필드** (`ios/Scripts/analyze_beta_device_test.py --console-log <path>`):
  - `console_capture_status`: `no_capture_path_provided` / `capture_file_missing` /
    `capture_unconfirmed` / `captured`. **`captured`만 실제 측정입니다** — devicectl이
    스스로 남기는 세션 마커(`Launched application with`, `Waiting for the application
    to terminate`, `App terminated due to signal`) 중 하나라도 있어야 "진짜 붙었다"로
    인정합니다.
  - `console_swiftui_view_update_warning_count`: `console_capture_status == "captured"`일
    때만 정수(0 포함), 그 외엔 **항상 `None`**입니다. `None`과 `0`을 절대 같은 값으로
    보고하지 마십시오 — 664/665가 정확히 그 혼동이었습니다.
  - D-2를 실제로 닫으려면 `BETA_ANALYZER_ARGS="--require-console-capture
    --max-console-swiftui-view-update-warning-count 0"`을 그 사이클의
    `run_beta_device_test.sh` 호출에 넘겨 하드게이트로 만드십시오(기본은 정보성 필드만
    채우고 lane을 실패시키지 않습니다).
- **레인을 XCUI로 돌려 xcresult 콘솔 첨부를 쓰는 방법은 대안으로 유효**하지만
  구현하지 않았습니다(devicectl 콘솔 경로가 sudo/대화형 동의 없이 이미 동작하는 것을
  실기기로 확인했으므로 그쪽을 채택). 필요하면 별도로 요청하십시오.
- **전제**: 이 캡처가 있어도 D-2가 자동으로 닫히지 않습니다. **스크럽 커밋이 실제로
  일어난 세션**에서 `console_swiftui_view_update_warning_count == 0`이어야 닫힙니다 —
  캡처 인프라와 "그 상호작용이 실제로 이 창 안에서 일어났다"는 별개의 사실입니다.

### 4. 핸드오프 수집 — 이 구조를 정확히 지키십시오

```
/Users/u_mo_c/Documents/taption/handoff/<버전>-<빌드>-<UTC타임스탬프>/
├── summary.md                  ← 필수, 마지막에 작성
├── device-logs/                ← 이 사이클에 생성된 TaptionLogs-*.txt.gz 복사본
├── xcresults/                  ← 이 사이클의 *.xcresult
├── reports/                    ← beta-device-test *.jsonl, install/launch 로그
└── screenshots/                ← 찍었다면
```

**`summary.md` 형식 (KPD가 기계 판독합니다 — 구조 유지):**

```markdown
# <버전> (<빌드>) — <UTC 시각>
commit: <SHA>
install: PASS|FAIL
readback: <버전> (<빌드>)

## 결과
| 항목(릴리스 노트 Evidence status 기준) | 판정 | 근거 파일 |
|---|---|---|
| ... | PASS / FAIL / 전제미충족 | xcresults/... 또는 device-logs/... |

## 실패 원문
(FAIL 항목의 오류 메시지·로그 라인 원문 인용. 없으면 "없음")

## 미검증
(이번 사이클에서 못 돌린 항목과 이유)
```

**중요:** `summary.md`를 폴더 안에서 **가장 마지막에** 쓰십시오 — KPD의 감시가
파일 단위라, summary가 보이면 사이클 완료로 간주하고 판독을 시작합니다.

### 4-B. 시각 증거 수집 — 스크린샷 (오너 지시 2026-07-29)

KPD는 이미지를 직접 판독합니다. 로그가 못 담는 것(색·정렬·여백·겹침·글로우·표시 상태)은
스크린샷이 판정 근거가 됩니다. 매 사이클 다음을 수행하십시오.

**A. 상태 스틸 — 게이트별 1장씩** (`screenshots/visual/` 아래, 파일명이 곧 라벨):

```
screenshots/visual/<상태>.png
```

필수 상태 목록 (해당 게이트가 사이클에 있을 때):
- `normal-timeline.png` — 일반 모드, 대표 프로젝트, 중간 줌
- `low-zoom-timeline.png` — 최저 줌 (자막 밀도 표시 판정용)
- `edit-mode-editor.png` — 편집 모드, 자막 하이라이트 + 키보드 표시 상태
- `edit-mode-marker-popup.png` — 마커 있는 자막 하이라이트 상태
- `boundary-handles.png` — 인접 자막 경계 확대 (화살표·다이아몬드 배치)
- `white-mode-*.png` — **화이트 계열 테마로 전환 후** 위 상태들 반복
  (설정 → 테마. 화이트모드 게이트는 이 전환 없이는 영구 미검증입니다)
- 실패한 XCUI 테스트가 있으면 실패 순간 화면 1장 (`fail-<셀렉터약칭>.png`)
- **캡처 시점 규칙(필수)**: 실패 스틸은 실패가 확정된 그 순간, **앱을 종료·재실행하기 전에**
  찍으십시오. 종료 후에 찍으면 시작 화면만 남아 판독 가치가 0입니다(664
  `fail-stt-apple-source-label.png`가 그렇게 찍혀 무용지물이었습니다). XCUI 밖
  레인(beta device test 등)도 동일 — 종료 단계 앞에 캡처를 넣으십시오.

**B. 연속 버스트 — 움직임의 대략 판정** (`screenshots/burst/<동작>/` 아래):

드래그·핀치·재생 각 1회에 대해, 제스처 시작~종료 동안 XCUIScreen 스크린샷을
**가능한 최대 속도로 연속 캡처**하십시오 (기기에서 대략 3~8fps 나옵니다).
파일명에 캡처 시각을 밀리초까지 넣으십시오:

```
screenshots/burst/drag-normal/<ISO8601밀리초>.png
screenshots/burst/pinch-zoom/<...>.png
screenshots/burst/playback-boundary/<...>.png
```

목적: 연속 프레임을 나란히 비교하면 표면 간 어긋남(자막은 움직였는데 파형이 제자리 등)과
큰 버벅임이 눈으로 보입니다. 단, 이 방식은 **대략 판정**입니다 — 3~8fps 캡처라
120Hz 미세 스터터는 못 잡습니다. 미세 스터터의 정밀 판정은 기존 기기 로그
(`timeline_drag_surface_frame_sync`, `lane_frames`, 하트비트 계측)가 계속 담당하고,
버스트는 그 로그와 **같은 세션에서** 찍어 타임스탬프로 조인 가능해야 합니다
(automation_session_id를 summary에 명기).

**C-0. 인식 텍스트 산출물** (STT 레인이 있는 사이클): 각 인식 레인 완료 직후,
앱 컨테이너에서 그 인식이 만든 자막 파일(autosave `.srt`/`.backup.srt`, 프로젝트 사이드카)을
`reports/<레인이름>/recognized-subtitles/` 로 복사하십시오. 로그에는 자막 문장이 실리지
않아, 이 파일이 두 경로 품질 비교의 유일한 텍스트 근거입니다.

**C. 인덱스**: `screenshots/INDEX.md`에 한 줄씩 — `파일명 | 무엇을 보여주는가 | 관련 게이트`.
스틸이 판정에 쓰였으면 summary.md의 근거 파일 열에 스크린샷 경로를 포함하십시오.

**D. KPD 스크린샷 요청 채널** (오너 지시 2026-07-29): 개발 중 KPD가 특정 화면의
실기기 확인이 필요하면 `handoff/screenshot-requests.md`에 요청을 적어 둡니다:

```
| 파일명 | 도달 경로 (화면·모드·줌·선행 조작) | 확인하려는 것 |
```

매 사이클 시작 시 이 파일을 확인하고, 요청된 상태를 재현해
`<사이클>/screenshots/requested/<파일명>` 으로 캡처하십시오. 재현 불가면 INDEX.md에
사유를 적으십시오. 처리한 요청 행은 requests 파일에서 **삭제**하십시오(남은 행 = 미처리).
KPD는 캡처를 자동 감지해 판독합니다 — 이 채널이 "구현 → 시각 확인 → 다음 수정"의
기본 루프입니다.

**금지**: 스크린샷을 이유로 테스트 자체를 늦추지 마십시오. 버스트는 제스처당 1회면 충분하고,
전 사이클 반복이 부담되면 스틸 세트는 **버전에 시각 변경이 있는 사이클에만** 찍어도 됩니다
(릴리스 노트에 UI/시각 항목이 있는지로 판단).

### 5. 상태 갱신 후 감시 재개

`.last_tested_sha` 갱신 → 루프 계속. KPD가 밤새 여러 번 푸시하므로 사이클은 반복됩니다.
설치·테스트 중 새 커밋이 또 와도 **진행 중인 사이클을 끝내고** 다음 사이클에서 최신
SHA 하나만 처리하면 됩니다(중간 커밋 건너뛰기 허용).

## 실패 시 행동

- 빌드/설치 실패 → summary.md에 원문 기록, 소스는 건드리지 말 것. KPD가 읽고 수정합니다
- 기기 미연결/잠김 → 전제 미충족으로 기록하고 다음 사이클 대기
- 테스트 FAIL → **제품 실패인지 하네스 전제 문제인지 구분해서** 기록 (build 653의
  교훈: 5건 전부 하네스 문제였음)

---

## ⚠️ 하네스 수정 필수 (2026-07-30 KPD) — `.last_tested_sha` 도장 시점

**증상**: 667 사이클이 설치 실패(`install_status=precondition_active_xcodebuild`)로 끝났는데 `.last_tested_sha`에 668의 SHA(954b4a73e)가 찍혔다. 668 사이클 디렉터리는 존재하지 않는다 — 즉 검증된 적 없는 SHA가 "테스트 완료"로 기록됐고, 다음 실행이 "origin/main에 새 SHA가 없어 파일 변경 없이 종료"로 아무것도 하지 않았다. KPD가 667 SHA로 되돌렸으나 몇 분 만에 다시 668 SHA로 덮였다(여전히 사이클 없음).

**수정**: `.last_tested_sha` 쓰기를 **설치 성공 + 검증 완료 후**로 옮겨라. `install_status`가 실패면 절대 쓰지 마라. 사이클 시작·SHA 확인 시점에 쓰는 지금 구조가 원인이다.

**보정**: 954b4a73e(01.06.36/668)는 실제로 검증된 적 없다. 669가 푸시되면 새 SHA라 자동으로 잡히니 668은 건너뛰어도 되지만, 668 릴리스 노트의 두 프리즈 수정(파형 12초·키보드 고착)은 669 검증 항목에 포함해 달라.

**빌드 락**: `/tmp/.taption-build.lock`에 이제 `owner.pid`가 기록된다(`ios/Scripts/build_lock.sh`). 주인 프로세스가 죽어 있으면 회수해도 안전하다. KPD 트랙들은 덱스 사이클이 락을 잡으면 양보하도록 지시돼 있다.

---
## 2026-07-30 06시 KPD → 덱스: 672 사이클 실패 2건 판정 (회귀 아님)

1. **focused-simulator-tests exit 65, 0건 실행** — 원인은 **디스크 풀**(로그에 "database or disk is full" 명시). KPD가 07-30 06시경 ~55G 정리 완료(잔여 49Gi). **그대로 재실행하면 된다.** 단, 네 DerivedData(`taption-dex/ios/build`)는 건드리지 않았으니 증분 빌드 유지됨.
2. **basic-interaction(실기기 XCUI) exit 65** — "Timed out while enabling automation mode". 디스크와 별개의 기지 환경 이슈(호스트 automation mode preflight 로그 수집돼 있음). 오너 sudo가 필요할 수 있으니 preflight 분석 json을 먼저 봐라.

또한 origin/main에 672 범프 **이후** 커밋이 있다: `7c31476e3`(정착 블러 근본수정, 84/84+뮤테이션 검증). **673 범프 전에는 기기 설치 금지**(672 라벨 충돌). 다음 컷을 네가 하게 되면 체크포인트 4리터럴+릴리즈노트 헤더 형식 준수.
