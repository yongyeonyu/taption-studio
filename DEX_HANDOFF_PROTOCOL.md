# 덱스 인수인계 프로토콜 (KPD ↔ Dex)

두 세션이 한 저장소에서 교대·병행 작업할 때의 **유일한 규약**이다.
운영 세부(콘솔 캡처 배선, 스크린샷 레인 등)는 `DEX_HANDOFF_PROMPT.md`가 담당하고,
이 문서는 역할·채널·사이클·판정·자원 규율의 계약만 담는다. 둘이 충돌하면 이 문서가 이긴다.

## 1. 역할과 소유권

- **Dex** = 개발 팀장. 방향 결정 + 검증 레인 소유: 전용 워크트리 빌드, 실기기 설치,
  게이트 판정, PASS 선언. 산출물은 `handoff/` 폴더뿐 — 소스 수정·커밋·푸시 금지.
- **KPD** = 구현 레인 소유: 주 트리에서 수정·커밋·`origin/main` 푸시.
- **워크트리 불가침**: KPD=주 트리(`~/Documents/taption`), Dex=`~/Documents/taption-dex`.
  상대 트리에서 pull/checkout/빌드/정리 금지(디스크 풀 최후수단에서도 상대 DerivedData는 마지막).
- 주 트리는 다중 트랙이 실시간 수정한다 — 편집 직전 fresh read, 최종 검증은 HEAD 기준.

## 2. 채널 — 파일이 곧 프로토콜

| 파일 | 방향 | 규칙 |
|---|---|---|
| `KPD_OWNER_DIRECTIVES.md` | 오너↔KPD | 남은 작업의 **단일 추적 문서**. 완료=삭제, 이력=git log. 문서에 있는 것=아직 안 끝난 것 |
| `DEX_HANDOFF_PROMPT.md` | KPD→Dex | 운영 매뉴얼 + 날짜 헤더 메시지. 처리된 메시지는 Dex가 삭제 |
| `handoff/<버전>-<빌드>-<UTC>/` | Dex→KPD | 사이클 증거. `summary.md`를 **가장 마지막에** 작성(KPD는 summary 등장=사이클 완료로 판독 시작) |
| `handoff/pending-tests.md` | 양방향 | KPD가 커밋 시 추가, Dex가 검증 후 **삭제**. 남은 행=미검증 |
| `handoff/screenshot-requests.md` | KPD→Dex | 시각 확인 요청. 처리 행 삭제, 재현 불가는 INDEX.md에 사유 |
| `handoff/.last_tested_sha` | Dex 전용 | **설치 성공+검증 완료 후에만** 기록. 실패 사이클에 찍으면 그 SHA는 영원히 미검증으로 남는다(667/668 사고) |
| `docs/release_notes/RELEASE_v*.md` | KPD→Dex | **Evidence status 절 = 그 사이클의 게이트 목록** |

## 3. 설치 사이클 트리거와 라벨 규칙

- 사이클 기준 = **버전 범프 커밋만**(`AppVersion.swift`+릴리스 노트가 바뀐 커밋).
  중간 커밋은 fetch만 하고 통과.
- **라벨 충돌 금지**: 범프 이후 코드 커밋이 origin에 쌓였으면, 그 코드는 **다음 범프
  전에는 기기 설치 금지**. 같은 라벨의 서로 다른 바이너리가 생기면 검증 이력이 오염된다.
- **범프 체크리스트**(순서 고정, 어느 세션이 컷하든 동일):
  1. `ios/Taption/Core/Common/AppVersion.swift` — patch +1, build +1
  2. `ios/taption.xcodeproj/project.pbxproj` — ⚠️ git 추적 경로는 **소문자 taption**.
     대문자 경로로 `git add`하면 macOS 대소문자 무시 FS에서 **조용히 no-op**(669/670 사고)
  3. `ios/TaptionTests/TaptionTests.swift` — 체크포인트 4리터럴
  4. `docs/release_notes/RELEASE_v<버전>.md` — 헤더 `# Taption <버전> (<빌드>)` +
     백틱 불릿 3줄 + Evidence status 절
  5. `cd ios && Scripts/validate_version.sh` (4리터럴·노트 형식까지 검사함)
  6. 컷 전 **격리 워크트리에서 HEAD Release 빌드** 증명 — 공유 트리 빌드는 증명이 아니다
  7. 커밋 후 `git show`로 pbxproj 버전 문자열 grep 재확인

## 4. 판정 규율 (Dex)

- **사실 분리**: 코드/빌드, 설치, readback, 자동 테스트, 실기기 관찰은 각각 별개 사실.
  시뮬·빌드 결과로 실기기 동작을 주장하지 않는다.
- 실행 개수는 **xcresult로 증명**(괄호 포함 XCTest 셀렉터 — 괄호 없는 셀렉터는
  0-test false pass).
- **실패 3분류**: ① 제품 FAIL(원문 인용 필수) ② 하네스/전제 미충족(**원인 명기 시에만
  유효** — 호스트 상태와 기기 상태 분리) ③ 회귀 여부는 **baseline 대조**로만 판단
  (전체 스위트는 origin/main 자체가 상시 ~14건 실패).
- 소스 스캔 스위트(Mac 소스 경로를 읽는 테스트)는 실기기에서 **구조적으로 실패** —
  시뮬 레인으로 라우팅하고 실기기 표에는 전제미충족으로.
- 0건 실행을 PASS로도 FAIL로도 확장하지 않는다.

## 5. 공유 자원 규율

- **빌드 직렬화**: `source ios/Scripts/build_lock.sh` → `taption_build_lock_acquire`.
  락은 `owner.pid` 생존 검사로 죽은 주인을 자동 회수한다. 맨 mkdir 락 재도입 금지.
- **디스크 헤드룸**: 동시 다중 xcodebuild가 볼륨을 채우면 **모든 셸이 출력조차 못 쓰는
  ENOSPC 교착**에 빠진다(2026-07-30 실화, 잔여 119MiB). 빌드 후 자기 DerivedData를
  정리하고, 교착 시 정리 순서: 자기 쪽 `ios/build` → `~/Library/Developer/Xcode/DerivedData`
  → `/tmp` 스크래치 → (최후) 상대 트리. 샌드박스 셸이 전멸해도 비샌드박스 실행 경로는
  살아 있을 수 있다 — 사람 호출 전에 먼저 시도.
- 30분 벤치 픽스처(mp4/srt)는 gitignore라 **주 체크아웃에만** 존재 — 워크트리 XCUI 전 복사.

## 6. 교대(인수인계) 시점 체크리스트

**나가는 세션:**
1. 미커밋 편집은 커밋하거나, 불가하면 `KPD_OWNER_DIRECTIVES.md` 해당 행에 파일 목록과
   상태를 정확히 기록(추측 금지).
2. `KPD_OWNER_DIRECTIVES.md` 최신화 — 특히 **범프 이후 미설치 커밋**과 라벨 경고.
3. 상대 세션에 넘길 판정·지시는 `DEX_HANDOFF_PROMPT.md`에 날짜 헤더로.
4. 자기 스크래치·DerivedData 정리(§5).

**들어오는 세션(복원 순서):**
1. `git status --short --branch` → HEAD, origin/main, `AppVersion.current`, 기기 설치 버전
   (`handoff/` 최신 사이클 summary의 readback)을 각각 별개 사실로 확보.
2. `KPD_OWNER_DIRECTIVES.md`(남은 일) → 최신 `handoff/*/summary.md`(마지막 판정) →
   `DEX_HANDOFF_PROMPT.md`(미처리 메시지) 순으로 읽는다.
3. origin/main SHA ≠ 기기 설치 커밋이면 **§3 라벨 규칙부터 적용**.
4. 완료된 항목을 다시 하지 않는다 — 문서에 없는 것은 끝난 것이다(이력은 git log).

## 7. 침묵 정지 대응

턴을 "대기"로 끝낸 에이전트·세션은 스스로 재개하지 않는다. pgrep·락 상태·파일 mtime으로
실체를 확인한 뒤 **구체 사실을 담아** 재개 메시지를 보낸다. "아직인가요?"는 금지.
