# 새 채팅에서 이어갈 요청

FINALiER(iOS, `/Users/u_mo_c/Documents/taption studio`, main) 작업을 이어간다.
모든 대답은 한국어, 애매한 것은 전부 객관식(AskUserQuestion)으로 묻는다.

먼저 읽어라: `AGENTS.md`, `.agents/skills/taption-resume-work/SKILL.md`,
`docs/README.md`(문서 소유권 표 — 문서마다 목적 하나),
`docs/planning_queue/ACTION_ITEMS.md`(지속 미완료 목록이 정본),
`ios/Reports/DECISIONS/OPEN_QUESTIONS_2026-10-24.md`(Q1–Q15 결정 기록과 각 항목의
"아직 남은 것"). 마지막 파일은 `ios/Reports/` 가 gitignore(`**/Reports/`)라
**로컬에만** 있다 — 신선한 클론에는 없으니 없으면 그 사실을 보고하고 진행한다.

상태(2026-10-26 아침): main = `bc1ee511a`, 워크트리 클린, upstream/main(`9f516d50`)
보다 28개 앞섬 — 미푸시다. 이번 작업의 본체는 아래 커밋 사슬이고, 앱
`AppVersion.current = "00.03.47"`, `CURRENT_PROJECT_VERSION = 353`(기기 readback으로
일치 확인). `59afc3735` 이후: `50e316182`(상태 표) → `51cb7eeca`(kit에서 timeline clip
record 채택) → `3eb958d43`(의존성 카탈로그 01.04.00) → `87788e5de`(스마트컷 언어 태그)
→ `7dd6e0e91`(검증기 음성 컨트롤) → `260babce1`(형제 앱 경계 + 의도된 차이) →
`4908d70e5`(isDeleted 거짓 주석 교정) → `bc1ee511a`(FEAT-027 실제 진척도 기록).

**이 프롬프트의 SHA 보다 현재 파일이 우선한다.** 시작할 때
`git status --short --branch`, `git rev-parse --short HEAD`, `git log --oneline -5`,
`AppVersion.current` 를 직접 확인한다. 그 사이 커밋이 더 쌓였을 수 있다.
위 표의 SHA는 **구조적으로 항상 한 커밋 뒤처진다** — 표를 고치는 커밋은 자기 자신의
SHA를 담을 수 없기 때문이다. 그래서 표를 다시 맞추는 일을 반복하지 말고, `git log -1`을
정본으로 삼는다.

**세 저장소가 서로를 참조한다.** 하나만 보면 "왜 빌드가 깨지는지" 알 수 없다.

| 저장소 | 위치 | 상태 |
|---|---|---|
| FINALiER | `~/Documents/taption studio` | `bc1ee511a`, 클린 |
| finalier-kit | `~/Documents/finalier-kit` | `6f3510a`, 태그 **`01.04.00`**, 클린 |
| BOKKI Editor | `~/Documents/BOKKI Editor` | `98ff49d`, 클린, origin/main보다 2 앞섬 |

kit은 태그가 곧 HEAD다. BOKKI의 최신 커밋이 `FinalierImport`의 `is_deleted` 가드다 —
그 전까지 import가 플래그를 무시해서 툼스톤이 든 파일의 삭제 클립이 부활했다.

`ios/Packages/FinalierProjectFormatKit` 은 `../../../finalier-kit` 로 가는
**git-tracked 심볼릭 링크**(mode `120000`)다. 형식을 고치는 일은 `ios/` 안의 파일을
고치는 일이 아니다 — kit 저장소를 고치고 태그를 자른다. 그 체크아웃이 옆에 없으면
이 저장소는 패키지를 해석하지 못한다. 의존성 카탈로그(`DependencyVersions.json`,
`finalierprojectformatkit` = `01.03.00`)는 `ios/Packages/*/Package.swift` 만
스캔하기 때문에 심볼릭 링크 형태를 유지해야 한다.

검증된 명령(이 환경에서 실제로 통과한 것만):

```bash
# 앱 단위 테스트. 스킴은 Taption — "Taption Tests" 는 호스트 앱이라 test 액션이 없고 exit 66.
xcodebuild test -project ios/Taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=verify-local,OS=27.0' \
  -derivedDataPath /tmp/taption-dd -disableAutomaticPackageResolution \
  ENABLE_USER_SCRIPT_SANDBOXING=NO OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'

cd ~/Documents/finalier-kit && swift test --disable-sandbox          # 72개

cd "/Users/u_mo_c/Documents/BOKKI Editor" && \
xcodebuild test -scheme BOKKICore -destination 'platform=macOS' \
  -derivedDataPath build/dd OTHER_SWIFT_FLAGS="-disable-sandbox"     # 146개
```

네 플래그는 장식이 아니다. 이유는
`docs/quality_validation/VALIDATION.md` 의 "Nested sandbox"·"Sandboxed `xcodebuild`"
절에 있다. 요약: 이 세션의 셸이 이미 샌드박스 안이라 (a) Xcode 의 run-script 단계가
중첩 샌드박스로 죽고, (b) `~/Library/Developer/Xcode/DerivedData` 에 쓰지 못하고,
(c) 네트워크가 없으면 패키지 해석에서 exit 74 로 죽는다. 셋 다 **소스 결함이 아니다.**
Swift Testing 은 XCTest 요약과 따로 보고하므로 `Executed 0 tests` 줄은 정보가 아니다 —
실제 결과는 뒤따르는 `✔ Test run with N tests in M suites passed` 다.

완료(2026-10-24 밤): **kit `01.03.00`** — 두 곳에 있던 것을 하나로 합쳤다.
`FinalierTimelineMapping`/`FinalierTimelineGeometry`(삭제 클립 표시 알고리즘)와
`FinalierSettingsKeys`/`FinalierSettingsContract`/`FinalierSettingsBuilder`
(`settings.json` 키 계약). 포맷 바이트는 하나도 바뀌지 않았다. 커밋 `74d5e9d`,
주석 태그 `01.03.00`, 테스트 72개. `FinalierProjectFormatKitVersion.current` 와
`FinalierProjectFormatKitTests.swift:185` 의 트립와이어가 같은 값을 고정한다.

완료(2026-10-24 밤): **앱 timeline v2** — `timeline.json` 스키마가
`finalier.timeline.v2`, 클립에 선택 키 `is_deleted`, `readableSchemas = {v1, v2}`.
v1 파일은 키가 없고 "삭제된 것이 없음"으로 읽히므로 이 상향은 교체가 아니라 읽기/쓰기
쌍이다 — 형제 앱이 v2를 쓰기 전에 내보내도 안전하다. `FinalierDeletedClipModelTests`
6건이 층별로 나눠 덮는다(와이어 키 / 키 없는 레코드 / 삭제 클립 왕복 / 매핑된 클립 /
플래그 이전에 저장된 클립 / 레코드 빌더) + 실제 publish→open 1건. 각 층은 혼자서는
조용히 실패하기 때문에 한 테스트로 합치지 않았다.

완료(2026-10-24 밤): **BOKKI kit 전환(7-1·7-2·7-3)** — BOKKI 의 `FinalierExport`/
`FinalierImport` 가 kit 타입으로 패키지를 쓰고 열며, 자기 `FinalierCanonical`·`sha256`·
`rootHash` 를 삭제했고, `FinalierTemplates` 는 값만 남았고, `TimelineMapping`/
`TimelineGeometry` 는 typealias 다(`App/` 이 SwiftPM 타깃이 아니라 이름을 바꾸면
컴파일 검사가 안 된다). 부작용 둘: BOKKI 최소 OS 가 **iOS 18 / macOS 15** 로 올라갔고
(kit 매니페스트가 선언한다), `settings.json` 바이트가 `0.20000000000000001` →
`0.2` 로 바뀌었다(같은 값, 다른 바이트 — kit 코덱이 정본). 엔진 146/146.

바로 할 것(우선순위 순):

1. **FEAT-027 생산자 쪽** — 지금 `is_deleted` 를 `true` 로 쓰는 앱이 없다. Taption
   편집기의 삭제를 "제거"에서 "보존"으로 바꾸고 렌더/내보내기에서 kit 의
   `FinalierTimelineMapping` 으로 숨긴다. BOKKI 는 `FinalierExport` 가 삭제 컷을
   `is_deleted: true` 로 쓰고 `FinalierImport` 가 그 플래그를 읽어야 한다(지금은 무시
   하므로 v2 파일을 가져오면 삭제 컷이 살아난다 — 아직 쓰는 앱이 없어 무해할 뿐이다).
   두 앱에 알고리즘을 두 번 쓰지 않는다. 수용 조건은 `ACTION_ITEMS.md` FEAT-027.
2. **B2 이행** — 심볼릭 링크를 원격 패키지 참조 + 태그 핀으로 바꾼다.
   `XCLocalSwiftPackageReference` → `XCRemoteSwiftPackageReference`, 심볼릭 링크 삭제,
   `build_dependency_version_catalog.py write` 재실행. Swift 소스 수정 0건(pbxproj 전용).
   절차는 `docs/project_reference/boundaries/project-storage.md` 에 적혀 있다.
   kit 이 더 흔들리지 않을 때 하는 편이 낫다.
3. **Q13 후속 두 갈래** — (a) `3·5·7·9` 는 스케일 단계가 아니라 배지/라벨 패딩 패턴
   이므로 컴포넌트 토큰으로 정의한다(32곳). (b) `4·8·12·16·20` 은 토큰이 이미 있는데
   치환이 6개 파일에서 멈췄다(83곳 남음). 둘 다 값이 동일한 치환이므로 렌더링 불변
   이 안전 속성이다.
4. 그 밖의 이월 항목은 `docs/planning_queue/ACTION_ITEMS.md` 가 정본이다. 거기 없는
   것은 이월 목록이 아니다 — 기억이나 옛 대화로 항목을 만들어내지 않는다.

반드시 지킬 것:

- **동결로 지표 개선 금지.** 측정 대상(프레임·서피스·큐)을 끄거나 desync 해서 숫자를
  좋게 만들지 않는다. 개선 전후는 같은 리비전 베이스라인과만 비교한다.
- 대표님이 "자러감 / 모든 권한 허용 / 순서대로 진행" 류로 위임하면 중간에 권한을 묻지
  않는다. 승인이 필요한 항목만 빼고 실행 가능한 것을 한 번에 끝낸다. 다만 애매한
  설계 선택은 객관식으로 묻는다.
- **`git add -A` 금지.** 다른 세션이 같은 트리를 쓴다. 경로를 지정해 스테이징하고,
  스테이징 전에 `git --no-pager diff --stat` 으로 내 것인지 확인한다. `Read` 도구가
  수정 중인 파일에 대해 HEAD 내용을 돌려줄 수 있으므로 `git diff`·`awk` 로 교차 확인한다.
- 셸 `grep` 이 빈 결과를 내는 것은 **부재의 근거가 아니다.** 이 환경에서 실제로
  오진을 만들었다. 두 번째 리더(에디터 검색·`awk`·diff)로 확인한다.
- `ios/Reports/` 는 gitignore 다. 근거·판정·결정 카탈로그는 커밋되지 않는다. 커밋에는
  코드와 `docs/` 만 들어간다.
- pre-commit 훅이 테스트 파일 삭제를 막는다(`scripts/hooks/pre-commit`,
  `ALLOW_TEST_DELETION=1` 로만 우회). 우회하지 말고 원인을 고친다.
- Xcode 빌드·테스트는 `ios/Scripts/build_lock.sh` 로 직렬화한다. 잠금을 bare mkdir 로
  대체하지 않는다. Xcode 27 플래그(`SWIFT_VERSION=5`,
  `-disable-sandbox -enable-experimental-feature Lifetimes -enable-bare-slash-regex`)를
  유지한다. `SourcePackages`·`Package.resolved` 를 패치해 컴파일을 우회하지 않는다.
- 실기기 설치·아카이브·TestFlight 업로드는 지시가 있을 때만. 트리거 문구
  "테스트플라이트 연결해서 빌드업해" 는 `ios/Scripts/build_testflight.sh --authorized`
  를 뜻한다. **`altool` 단계를 종료 코드로 판정하지 않는다 — 401 에서도 0 을 돌려준다.**
  Issuer ID 는 바이트 그대로 쓴다.
- 소스/빌드, 설치/readback, 이름 있는 테스트 실행, 실기기 관찰, App Store 상태는 각각
  별개다. 앞 단계 통과로 뒤 단계를 추정하지 않는다.
- 원본 미디어·사용자 프로젝트·설정·다른 세션의 미커밋 변경을 보존한다.
