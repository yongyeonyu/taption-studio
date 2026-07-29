# KPD 작업 추적 (남은 것만 — 완료분은 커밋 시 삭제, 이력은 git log)

> 운영 규칙: 항목이 랜딩 커밋에 실리면 이 문서에서 **지운다**. 문서에 있는 것 = 아직 안 끝난 것.

## 진행 중 (671 대상)

| 트랙 | 상태 |
|---|---|
| **셔틀 크래시 수정 + 초록콩 네모** | 검증 실행 중(테스트 수거 대기). 원인: `setRate(_:time:atHostTime:)` 전제(`automaticallyWaitsToMinimizeStalling=false`) 누락 → AVFoundation 예외 즉사. 무음 폴백 포함 |
| `?` 아이콘 3개 배선 + 자막 파일명 두 줄 | 검증 중. 확정: 비디오 우상단/룰러/터치위젯 3분할, 일반모드·iPad·가로세로, 위젯에 부착(화면좌표 금지) |

## 671에 실림 (로컬 커밋 완료, 푸시 대기)

- 저장 버튼 정정 A안 · 하단 로그 중앙 정렬 · pbxproj 정정 · 화자 이름·이모지 + **S4 동등화 실체화**(어제 커밋이 테스트만 싣고 코드 유실됐던 것)

## 착수 안 함 (672 이후)

| 항목 | 비고 |
|---|---|
| **편집모드 코드편집기화 완성** | 최대 덩어리. Enter=분할, 맨앞 Backspace=병합, 배경 없는 1줄, 편집 가능, 다른 줄 편집 시 그 자막으로 플레이헤드 이동. 668에 절반 랜딩된 상태 |
| 렌더 클록 난립 | `@State private var x = TimelineRenderClock()` 뷰 재생성마다 평가 — 세션당 4천개. 원인 특정됨(`TimelinePlayheadOverlayComponents.swift:373`, `TimelineViewportCanvas.swift:1091`), ObservableObject 발행 금지 주의 |
| 캐럿 호스트 스래싱 | `EditModeSubtitleOverlayWindowPolicy.hostsSubtitleTextEditor`가 키보드 파생 모드를 읽어 상승 700ms간 소유권 왕복. 실기기 판단 필요 |
| 계약 16 위반 | `editor_center_violation` — 레이아웃 전환 순간 ratio 0.5→1.0 |
| 파형 드래그 한 박자 | 진단 완료(파형만 CA 트랜잭션 밖). **실기기 A/B**(`AISS_METAL_PRESENT_MODE=a`) — 덱스 항목 |
| Apple Speech STT2 실구동 | 슬롯 배정 개방됨. STT2 레인=Whisper post-pass라 시스템 엔진 결선은 별건 — **오너 판단 대기** |
| 스크럽 트랜스크립트 아바타 | 이모지만 반영됨. 이미지형 아바타는 성능 계약 보호로 스코프 제외 — 필요시 후속 |
| 기존 테스트 실패 정리 | 팔레트 10→12(KPD 몫) · 화이트모드 6건 · 로그 상태 2건(prune `>=`, coalescing 자릿수) · 파일명 61/62 칩 |
| **반반모드** | 오너 확정: 단독 세션. 경계=터치위젯 상단(트랙패드 따라감), 강조색 분리, 저블루·웜화이트=변형. ⚠️ 설정 이관 함정: `accentTheme` 미지 raw값 throw→전 설정 초기화. UIKit 텍스트뷰는 전역 테마 직독이라 런타임 미러 필요. `whiteModeEnabled` 84곳 |

## 🔍 오너 보고 결함 — 미해결/재확인 (2026-07-30 오전 추가)

| 결함 | 상태 |
|---|---|
| **자막 세그먼트 텍스트 정착 시 블러 (테마 무관)** | 오너 671 스크린샷 2장(민트 67%, 25:14)으로 확정: **핀치 중=선명, 릴리즈 후 정착=뿌옇게·겹친 듯.** 668/669 픽셀 정렬 수정으로 불충분(시뮬 증명 vs 실기기 반증). 유력: 정착 래스터가 canonical 폭에서 구워져 현재 줌으로 CA 스케일됨 → 재조사 진행 중 |
| **소프트키보드 숨김** | 수정 669 랜딩(withhold 게이트), 671 포함. **실기기 미확인** — 671에서 재발 시 즉시 재개 |
| **비디오 플레이어 세로 스크롤이 자막에디터를 스크롤시킴** | 오너 671 정밀화(2026-07-30 오전): "사운드 위젯이 아니라 **비디오 플레이어 화면을 위아래로 스크롤하면** 자막에디터가 스크롤된다." 669의 볼륨 배타성 수정과 **별개 누수 경로** — 비디오 패널의 세로 팬이 에디터로 전파. 669 수정이 과녁을 일부 빗나갔을 가능성. 볼륨 트랙이 남긴 계측(`video_panel_volume_slider_*`, foreign_attach 가드)과 대조해 비디오 패널 제스처 → center-follow 전파 사슬 조사 필요 |
| **클립세그먼트·자막에디터 미세 흔들림** | 신규 항목화. 관련 기존 항목: 파형 한 박자(Metal present, 실기기 A/B), pending L83(드래그 중 자막 미세 흔들림). 클립+에디터 조합은 별도 조사 필요 |

## ⏰ 오너 결정 대기

1. **셔틀 오디오 컷오프** — 현재 2배(`TrackpadShuttleAudioPolicy.maximumAudibleRate`). 선택지 2/5/10
2. **셔틀 역방향 무음 승인** — AVFoundation이 음수 배속 오디오 미지원(기술 한계)
3. **셔틀 방향 반전 제외 유지** 여부
4. **정밀 스크럽 감속 배율 2** (8→16pt/프레임, `preciseScrubSlowdownFactor`)
5. **챕터 미리보기 팝업 삭제 유지** (B안: 목록에 `보기` 버튼 복원 가능)
6. **홈 미디어세션 썸네일** — 프로젝트 미저장 항목의 편집 지점 (A현행/B기록추가/C아이콘)

## 덱스

- 하네스 도장 시점 수정 적용 확인됨. 670 사이클=버전 게이트 FAIL(KPD pbxproj 실수, 정정됨) → **671부터 정상 사이클**
- 백로그 검증 100여 건 + 파형 present-mode A/B + 캐럿 호스트 실기기 판단

## 반복 함정 (커밋 전 확인)

- **pbxproj는 소문자 `ios/taption.xcodeproj/project.pbxproj`로 add** (대문자는 조용히 무시됨)
- 에이전트 **스테이징 금지** — 스테이징된 것은 다음 커밋에 딸려 들어감
- 공유 워크트리 커밋 = **격리 워크트리 HEAD 빌드 증명 후 푸시**
- 범프 시 `versionMatchesCurrentReleaseCheckpoint()` 4리터럴 + 릴리스 노트 헤더 형식

---

# 🔁 덱스 인수인계 (세션 단절 대비 — 매 랜딩마다 갱신, 이 절이 있으면 KPD 세션이 끊겨도 여기서 이어라)

## 현재 좌표 (2026-07-30 03:00 — ⚠️ KPD 세션 한도 도달, 03시 리셋. 이 절이 최종 인수인계)

| 대상 | 상태 |
|---|---|
| 아이패드 | **01.06.38 (670)** 설치됨. ⚠️ **더블탭 셔틀 = 크래시** (아래 참조). 나머지는 사용 가능 |
| `origin/main` | `70830557e` (670 범프) — ⚠️ **이 커밋의 pbxproj는 stale(01.06.36/668)**. 버전 게이트가 막는 게 정상이다. 정정 커밋은 로컬에 있음 |
| 로컬 `main` | origin +7~8 커밋. **671 대기물 전부 포함** (아래 목록) |
| 빌드 락 | `/tmp/.taption-build.lock` — `ios/Scripts/build_lock.sh` 사용 (owner.pid 기록, 죽은 주인 자동 회수) |

## 671 컷 절차 (크래시 트랙 수거 후 그대로 실행)

1. **크래시 트랙 수거**: 미커밋 4파일 — `ios/Taption/UI/Release/TimelinePlayheadView.swift`, `ios/Taption/UI/Release/TrackpadShuttleAudioPlayer.swift`, `ios/Taption/UX/Release/PlayheadKnobShapePolicy.swift`, `ios/TaptionTests/UX/TrackpadShuttleAudioAndKnobShapeTests.swift`. 크래시 원인=`setRate(_:time:atHostTime:)` 호출에 `automaticallyWaitsToMinimizeStalling=false` 전제 누락(크래시 리포트 `scratchpad/log670/crashes/*.ips` 3장, 스택: `TrackpadShuttleController.synchronizeAudio` → `TrackpadShuttleAudioPlayer.setShuttleAudio`). 수정 방향: 전제 설정 + 호출 전 3중 검증(currentItem 존재/CMTime 유효/readyToPlay) + **무음 폴백**(오디오 실패해도 셔틀 프레임 이동은 계속). xcresult 실행 개수·뮤테이션 확인 후 커밋.
2. **격리 검증**: `git worktree add --detach /tmp/kpd-headcheck HEAD` → generic/platform=iOS 빌드 exit 0 확인. **공유 트리 빌드 통과는 증명이 아니다** — 미커밋 파일이 가리는 어긋남이 오늘 5번 나왔다.
3. **범프**: `AppVersion.swift`(current/initialBuildNumber) + **`ios/taption.xcodeproj/project.pbxproj` ← 반드시 소문자 경로로 add** + `ios/TaptionTests/TaptionTests.swift` 4리터럴 + `docs/release_notes/RELEASE_v01.06.39.md`(헤더: `# Taption 01.06.39 (671)` + `- Release app version:` 3줄 형식 필수). `bash ios/Scripts/validate_version.sh` 통과 확인.
4. 커밋 → 푸시 → 기기 빌드(`-derivedDataPath /tmp/taption-device-dd` 전용 경로) → `xcrun devicectl device install app --device 4CEC6BE9-...`.
5. 푸시 후 **KPD 쪽 xcodebuild 전부 정지** → 덱스 사이클 창. 이 문서에서 랜딩분 삭제.

## 671에 이미 커밋된 것 (로컬)

pbxproj 정정 · 저장 버튼 A안(라벨↔동작 계약 테스트 포함) · 하단 로그 중앙 정렬 · 화자 이름·이모지 + S4 동등화 실체화 · `?` 3개 배선 완성 + 파일명 두 줄(레일 32→48) · 추적문서 정리

## 진행 중 트랙 (에이전트, 결과 미수거 시 코드가 워크트리에 남는다)

| 트랙 | 파일 | 상태 |
|---|---|---|
| 셔틀 크래시+초록콩 | 위 4파일 | 테스트 실행 재개시킴 — xcresult 수거 대기 |
| 홈 썸네일 콜드스타트 | 미정(신규) | 착수 직후. 가설: 사진보관함 소스 프로젝트는 완전종료 시 임시작업공간이 비워져 미디어 실파일 부재 → 홈 포스터 조용히 실패. 방향: **저장 시 사이드카에 포스터 JPEG 굽기**(a안) + 계측 추가. `HomeRecentProjectRowMetadata.swift`·`ContentViewModel+FCPXMLSave.swift` 부근 |

## 검증 백로그 (덱스 사이클에서)

- `handoff/pending-tests.md` 100여 행 + 이번 밤 추가분: 셔틀 S1~S12/P1~P6/R1~R2(오디오·촉각은 실기기 전용), 키보드 재현 A/B/C(5초 래치 만료 후 판정), 볼륨 드래그(`uikit_pan_began` 찍히고 scrub 0건), 무음 하이라이트·`I` 양쪽, 텍스트 선명도(유휴 vs 핀치 대조), 파형 present-mode A/B(`AISS_METAL_PRESENT_MODE=a`)
- 화이트모드 실기기 스틸 0장 문제 — `screenshot-requests.md` 다수 대기

## 오너 아침 결정 6건

위 "⏰ 오너 결정 대기" 절 참조 (셔틀 오디오 컷오프/역방향 무음/반전 제외/정밀 감속/챕터 팝업/홈 미디어세션 썸네일)

## 세션 운영 규칙 (오너 확정)

- 질문은 **객관식, 쉽고 자세한 설명** / 애매하면 안전한 쪽 + 되돌리기 쉬운 상수 + 결정 목록 기록
- 모델: 기계적=가벼움, 표준=중간, 원인 미상 디버깅만 무거움 (Agent model 파라미터로 지정)
- 커밋 단위 작게, 로컬↔origin 동기 유지, **랜딩분은 이 문서에서 삭제**
- 에이전트: 커밋·스테이징 금지 / xcresult 실행 개수 증명(Swift Testing 셀렉터 괄호) / 뮤테이션 검출 / "모니터 대기" 턴 종료 금지(침묵 정지 패턴 — pgrep+mtime으로 확인 후 구체 사실 담아 재개)
- 실기기: 오너 사용 중 점유 금지, 야간은 덱스 전용. 로그 회수: `xcrun devicectl device copy from ... --source tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl`, 크래시: `--domain-type systemCrashLogs`


## 🚨 세션 종료 시점 상태 (한도 도달 직전 기록)

1. **덱스가 5분마다 670 사이클을 반복 중이다** (171235Z~180005Z, 무한 루프). 원인: origin/main(70830557e)의 stale pbxproj → 버전 게이트 실패 → 도장 안 찍힘(하네스 수정 정상 동작) → 같은 SHA를 계속 "새 것"으로 봄. **이 푸시(pbxproj 정정 포함)로 게이트가 통과되면 루프가 끊긴다.** 만약 계속 돌면 덱스 사이클 스크립트를 확인해라 — 두 번째 사이클(171235Z)은 게이트 실패 상태에서도 빌드·설치를 진행했다(게이트→설치 사이 단락 의심).
2. **크래시 트랙(더블탭 셔틀) 미완**: 수정 코드가 워크트리에 미커밋으로 남았을 수 있다 — `TimelinePlayheadView.swift`, `TrackpadShuttleAudioPlayer.swift`, `PlayheadKnobShapePolicy.swift`, `TrackpadShuttleAudioAndKnobShapeTests.swift`. xcresult 수거 전에 세션이 끊겼다. **`git status`로 확인하고, 있으면 검증(위 671 절차 1번) 후 커밋해라. 없으면 크래시 리포트(`scratchpad/log670/crashes/*.ips`)와 위 원인 분석으로 재구현 — 수정 자체는 몇 줄이다.**
3. **홈 썸네일 트랙은 착수 직후 죽었다** — 작업물 없음. 위 "진행 중 트랙" 표의 가설·방향 그대로 새로 걸면 된다.
4. 이 푸시에 포함된 것: pbxproj 정정 · 저장 버튼 A안 · 로그 중앙 정렬 테스트 · 화자 이름·이모지+S4 실체화 · `?` 3개 배선+파일명 두 줄 · 추적문서. **주의: 이 HEAD는 격리 빌드 검증을 거치지 않았다**(한도 임박으로 생략). 각 트랙의 포커스드 테스트는 통과 상태였다. 덱스 빌드가 깨지면 마지막 격리 검증 통과 지점은 `093249f44` 직전이 아니라 셔틀 커밋 시점(headcheck8)이다.
5. 오너 기기 = 670(더블탭 셔틀 크래시 있음, 그 외 정상). 아침 결정 6건은 위 절 참조.
