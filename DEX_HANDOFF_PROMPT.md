# 덱스 야간 검증 루프 — GitHub 감시 → 설치 → 테스트 → 핸드오프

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
  sleep 180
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

### 5. 상태 갱신 후 감시 재개

`.last_tested_sha` 갱신 → 루프 계속. KPD가 밤새 여러 번 푸시하므로 사이클은 반복됩니다.
설치·테스트 중 새 커밋이 또 와도 **진행 중인 사이클을 끝내고** 다음 사이클에서 최신
SHA 하나만 처리하면 됩니다(중간 커밋 건너뛰기 허용).

## 실패 시 행동

- 빌드/설치 실패 → summary.md에 원문 기록, 소스는 건드리지 말 것. KPD가 읽고 수정합니다
- 기기 미연결/잠김 → 전제 미충족으로 기록하고 다음 사이클 대기
- 테스트 FAIL → **제품 실패인지 하네스 전제 문제인지 구분해서** 기록 (build 653의
  교훈: 5건 전부 하네스 문제였음)
