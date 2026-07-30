# 덱스 인수인계 프로토콜 (KPD ↔ Dex)

두 세션이 한 저장소에서 교대·병행 작업할 때의 **유일한 규약**이다.
재사용 가능한 운영 절차는
`.agents/skills/taption-device-handoff/SKILL.md`, 현재 KPD→Dex 메시지는
`DEX_HANDOFF_PROMPT.md`가 담당한다. 이 문서는 역할·채널·사이클·판정·자원
규율의 계약만 담으며 충돌 시 이 문서가 이긴다.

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
| `KPD_OWNER_DIRECTIVES.md` | 오너↔KPD | 즉시 진행할 shift 작업·결정·라벨 상태. 완료=삭제. 장기 백로그인 `ACTION_ITEMS.md`와 같은 항목을 중복 기록하지 않음 |
| `DEX_HANDOFF_PROMPT.md` | KPD→Dex | 날짜 헤더의 현재 lane 메시지. 처리된 메시지는 Dex가 삭제 |
| `handoff/<버전>-<빌드>-<UTC>/` | Dex→KPD | 사이클 증거. `summary.md`를 **가장 마지막에** 작성(KPD는 summary 등장=사이클 완료로 판독 시작) |
| `handoff/pending-tests.md` | 양방향 | KPD가 커밋 시 추가, Dex가 검증 후 **삭제**. 남은 행=미검증 |
| `handoff/screenshot-requests.md` | KPD→Dex | 시각 확인 요청. 처리 행 삭제, 재현 불가는 INDEX.md에 사유 |
| `handoff/.last_tested_sha` | Dex 전용 | **설치 성공+readback+검증 판정 완료 후에만** 기록. 단순 감지·빌드·설치 실패에는 기록하지 않음 |
| `docs/release_notes/RELEASE_v*.md` | KPD→Dex | **Evidence status 절 = 그 사이클의 게이트 목록** |

## 3. 설치 사이클 트리거와 라벨 규칙

- 사이클 기준 = **버전 범프 커밋만**(`AppVersion.swift`+릴리스 노트가 바뀐 커밋).
  중간 커밋은 fetch만 하고 통과.
- **라벨 충돌 금지**: 범프 이후 코드 커밋이 origin에 쌓였으면, 그 코드는 **다음 범프
  전에는 기기 설치 금지**. 같은 라벨의 서로 다른 바이너리가 생기면 검증 이력이 오염된다.
- 범프는 `$taption-release-version`의 전체 절차와
  `ios/Scripts/validate_version.sh`를 통과해야 한다. Dex는 설치 전 후보 HEAD
  자체가 그 완전한 범프 커밋인지 확인한다.

## 4. 판정 규율 (Dex)

- **사실 분리**: 코드/빌드, 설치, readback, 자동 테스트, 실기기 관찰은 각각 별개 사실.
  시뮬·빌드 결과로 실기기 동작을 주장하지 않는다.
- 실행 개수는 **xcresult로 증명**(괄호 포함 XCTest 셀렉터 — 괄호 없는 셀렉터는
  0-test false pass).
- **실패 3분류**: ① 제품 FAIL(원문 인용 필수) ② 하네스/전제 미충족(**원인 명기 시에만
  유효** — 호스트 상태와 기기 상태 분리) ③ 회귀 여부는 **같은 소스 revision의
  baseline 대조**로만 판단. 기억한 상시 실패 개수는 판정 근거가 아니다.
- 소스 스캔 스위트(Mac 소스 경로를 읽는 테스트)는 실기기에서 **구조적으로 실패** —
  시뮬 레인으로 라우팅하고 실기기 표에는 전제미충족으로.
- 0건 실행을 PASS로도 FAIL로도 확장하지 않는다.

## 5. 공유 자원 규율

- **빌드 직렬화**: `source ios/Scripts/build_lock.sh` → `taption_build_lock_acquire`.
  락은 `owner.pid` 생존 검사로 죽은 주인을 자동 회수한다. 맨 mkdir 락 재도입 금지.
- **디스크 헤드룸**: 동시 다중 xcodebuild가 볼륨을 채우면 모든 셸이 출력조차 못 쓰는
  ENOSPC 교착에 빠질 수 있다. 빌드 후 자기 DerivedData를
  정리하고, 교착 시 정리 순서: 자기 쪽 `ios/build` → `~/Library/Developer/Xcode/DerivedData`
  → `/tmp` 스크래치 → (최후) 상대 트리. 샌드박스 셸이 전멸해도 비샌드박스 실행 경로는
  살아 있을 수 있다 — 사람 호출 전에 먼저 시도.
- 30분 벤치 픽스처(mp4/srt)는 gitignore라 **주 체크아웃에만** 존재 — 워크트리 XCUI 전 복사.

## 6. 교대 계약

교대 후에도 dirty scope, 즉시 작업, 라벨 위험, 마지막 판정과 미검증 게이트가
루트 채널만으로 복원 가능해야 한다. 교대 순서와 정리 절차는
`$taption-device-handoff`가 소유한다.

## 7. 침묵 정지 대응

턴을 "대기"로 끝낸 에이전트·세션은 스스로 재개하지 않는다. 재개 요청은
프로세스·락·파일 상태를 확인한 구체 사실을 포함해야 한다.
