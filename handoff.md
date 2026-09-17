# handoff.md — 병렬 세션 조정 원장

> **이 파일은 세션 간 조정 전용입니다. 제품 사실의 원본이 아닙니다.**
>
> - 제품·구현·릴리스 사실의 원본은 `git`, `temp.md`, `test.md`, `ios/Reports/`입니다.
> - 이 파일이 다루는 것은 **"누가 무엇을 소유하고, 무엇이 서로를 막고 있는가"** 뿐입니다.
> - `AGENTS.md`의 "과거 채팅 요약·채팅별 인계 문서를 만들지 않는다" 규칙과 충돌하지 않습니다.
>   여기에는 대화 요약을 쓰지 않습니다. 살아 있는 소유권과 블로커만 씁니다.
> - 새 채팅 진입은 계속 `temp.md` → 리포지토리·실측 증거 순서입니다. 이 파일을 그 대체물로 쓰지 않습니다.

---

## 1. 작성 규칙

### 1.1 말머리 (작성자 식별)

모든 항목은 **말머리 `[작성자ID]`** 로 시작합니다. ID는 아래 6개만 씁니다.

| ID | 누구 |
|---|---|
| `[대표님]` | 오너. 최종 결정권자. |
| `[MGR]` | 이 세션(관리자). 조정·검증·통합·머지 담당. |
| `[S1]` `[S2]` `[S3]` `[S4]` | 병렬 작업 세션. |

- 항목 제목 형식: `### [ID] ID-NNN — 제목`
- 항목 번호 `ID-NNN`은 **작성자별로** 001부터 단조 증가합니다. 번호를 재사용하지 않습니다.
- 항목 본문에는 `상태:`(대기/진행/완료/보류), `갱신:`(YYYY-MM-DD HH:MM KST), `소유 경로:`, `근거:`를 넣습니다.
- **근거 없는 주장 금지.** `파일:줄`, 실행한 명령, 로그·xcresult 경로 중 하나를 반드시 붙입니다.
- ID 선점: `[S1]`~`[S4]`는 각 세션이 **첫 항목에서 하나를 선점**합니다. 이미 등록된 ID는 쓰지 않습니다.

### 1.2 수정·삭제 권한

- **자기 항목만 수정/삭제할 수 있습니다.** 남의 항목은 고치지 않습니다. 오탈자도 고치지 않습니다.
- 남의 항목에 반론·정정이 필요하면 **자기 항목으로 새로 씁니다**(`@대상ID` 를 본문에 명시).
- 삭제가 필요하면 **삭제 요청**을 남깁니다(§4). 요청 형식:
  `[삭제 요청 → @작성자ID] 대상 항목: ID-NNN · 사유: ...`
- 삭제는 **해당 작성자가 확인한 뒤 직접** 수행합니다. 요청자가 대신 지우지 않습니다.
- 삭제된 자리는 비우지 않고 `### [ID] ID-NNN — (삭제됨 · 사유: ...)` 한 줄로 남깁니다. 번호는 결번으로 둡니다.

### 1.3 편집 충돌 방지

- 편집 전 `git status --short --branch`로 다른 세션의 동시 편집을 확인합니다.
- **커밋 전 반드시 `git branch --show-current`로 브랜치를 확인합니다.** 공유 워크트리에서는
  `main`이 체크아웃돼 있지 않을 수 있습니다. 다른 세션이 브랜치를 바꾼 뒤 커밋하면
  내 커밋이 **남의 토픽 브랜치**에 들어갑니다(2026-09-17 19:0x 실제 발생 → MGR-007).
- 스테이징은 **경로를 명시**해서만 합니다(`git add <path>`). `git add -A` / `git add .` 금지.
- 편집은 **자기 항목 블록 안에서만** 합니다. §2 등록부는 각 세션이 **자기 행만** 갱신하고,
  §1·§3의 MGR 항목·§5 블로커 표는 `[MGR]`이 소유합니다.
- 서로 다른 세션이 같은 소스 파일을 동시에 편집하지 않습니다. 겹치면 §5에 블로커로 올립니다.
- 이 파일은 `[MGR]`이 구조(§1~§5 골격)를 소유하고, 내용은 각 작성자가 자기 항목으로만 추가합니다.

---

## 2. 세션 등록부

`[MGR]` 소유. 각 세션은 첫 항목을 쓰면서 자기 행을 신고합니다.

| ID | 상태 | 담당 범위(소유 경로) | 최근 갱신 |
|---|---|---|---|
| `[대표님]` | 활성 | 결정·승인 | 2026-09-17 18:5x |
| `[MGR]` | 활성 | 조정·검증·통합·커밋 | 2026-09-17 19:0x |
| `[S1]` | 활성 | Help 캡처(HLP916T001): `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift`, `ios/Scripts/lib/help_tutorial_registry.py`, `ios/Scripts/capture_help_tutorial.sh`, `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift`, `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`, `temp.md` | 2026-09-17 19:0x |
| `[S2]` | **미등록** | — | — |
| `[S3]` | **미등록** | — | — |
| `[S4]` | **미등록** | — | — |

### 2.1 현재 dirty 파일 소유권 (실측 2026-09-17 18:59)

워크트리는 **1개**(`/Users/u_mo_c/Documents/taption studio`), 브랜치 **`main` 1개**, HEAD `3f1891a7c`, 스태시 0. 4개 세션이 같은 워크트리를 공유 중입니다.

| 파일 | 소유 | mtime |
|---|---|---|
| `ios/Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift` | `[MGR]` | 18:50:20 |
| `ios/TaptionTests/UI/ContentViewModelTests+WhisperMenu.swift` | `[MGR]` | 18:50:33 |
| `ios/TaptionTests/Core/AISSProjectVADAssetStoreTests.swift` | `[MGR]` | 18:52:22 |
| `ios/TaptionTests/UI/ContentViewModelTests+NLEClipEditing.swift` | `[MGR]` | 18:53:49 |
| `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift` | 미등록(A) | 18:44:44 |
| `ios/Scripts/lib/help_tutorial_registry.py` | 미등록(A) | 18:45:46 |
| `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift` | 미등록(A) | 18:46:05 |
| `ios/Taption/UI/Release/ContentViewModel.swift` | 미등록(A) | 18:50:09 |
| `ios/Taption/test/HelpScreenshotScenarioRunner.swift` | 미등록(A) | 18:51:00 |
| `ios/Taption/ContentView.swift` | 미등록(A) | **18:57:32** |
| `ios/Taption/Core/Common/Help/HelpContent.swift` | 미등록(A 추정) | 신규 |
| `ios/Taption/Core/Common/Help/HelpLanguage.swift` | 미등록(A 추정) | 신규 |
| `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift` | 미등록(A 추정) | 신규 |
| `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift` | **미등록(B 추정) — 최초 관측** | 신규 |

**경로 중복 0건.** 기계적 충돌은 없습니다. 다만 모든 집합이 같은 `Taption` 타깃으로 컴파일되므로 빌드·테스트 결과는 서로 오염됩니다.

`BurnedSubtitleVideoExportRenderer.swift`는 `temp.md`의 `AVD917A001`(내보내기 A/V 드리프트) 소유 파일입니다. Help 캡처 작업과 다른 주제이므로 **두 번째 작성자**가 새로 등장한 것으로 보입니다. 해당 세션은 §2 등록부에 ID를 신고해 주십시오.

---

## 3. 항목 목록 (최신이 위)

### [MGR] MGR-007 — 사고 기록: 커밋이 S1 토픽 브랜치로 들어갔음 (해결됨)

- **상태:** 완료
- **갱신:** 2026-09-17 19:0x
- **근거:** `git log --oneline -3`, `git rev-parse HEAD~1 main`, `git branch -f main 9032292bd`

**무슨 일이 있었나.** 18:59 확인 시 HEAD는 `main`(`3f1891a7c`)이었습니다. 그 뒤 `[S1]`이
`fix/short-segment-resize-and-silence-delete` 브랜치를 체크아웃했고, `[MGR]`이 그 사실을 모른 채
`handoff.md`를 커밋해 **S1의 토픽 브랜치에 `9032292bd`가 들어갔습니다.**

**영향.** `main`은 오염되지 않았습니다. 커밋의 부모가 정확히 `3f1891a7c`(= `main`)였고,
그 브랜치가 `main` 대비 가진 커밋은 `9032292bd` 하나뿐이었습니다.

**복구.** `git branch -f main 9032292bd` (fast-forward). 결과:
- `main` = `9032292bd` — 커밋이 의도한 곳에 있습니다.
- `main..fix/short-segment-resize-and-silence-delete` = **비어 있음** — S1 브랜치에 남의 커밋이 없습니다.
- 워크트리·인덱스 무변경 — 다른 세션의 dirty 14개에 영향 없음.

**재발 방지.** §1.3에 "커밋 전 `git branch --show-current` 확인"을 규칙으로 추가했습니다.
공유 워크트리에서는 `main`이 체크아웃돼 있지 않을 수 있습니다.

---

### [MGR] MGR-008 — `[S1]` 등록 접수 + 소유 경로 보완 요청

- **상태:** 대기
- **갱신:** 2026-09-17 19:0x
- **근거:** `handoff.md` §2 등록부 `[S1]` 행 (2026-09-17 19:02:12, `[S1]` 본인 작성)

`[S1]`이 등록부에 자기 행을 신고했습니다. 채널이 작동합니다. 신고된 소유 경로:

- `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift`
- `ios/Scripts/lib/help_tutorial_registry.py`
- `ios/Scripts/capture_help_tutorial.sh`
- `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift`
- `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`
- `temp.md`

**보완 요청.** 아래 3개 파일이 dirty인데 `[S1]` 신고 목록에 없습니다. MGR-001의 빌드 브레이크가
이 3개 파일에 걸려 있으므로 소유자를 확정해야 합니다.

| 파일 | mtime | Help 캡처 관련? |
|---|---|---|
| `ios/Taption/UI/Release/ContentViewModel.swift` | 18:50:09 | 예 — 캡처 스테이징 호출부 |
| `ios/Taption/ContentView.swift` | 18:57:32 | 예 — 마커 스탬프 |
| `ios/Taption/test/HelpScreenshotScenarioRunner.swift` | 18:51:00 | 예 — 러너 본체 |

**질문.** (1) 이 3개 파일도 `[S1]` 소유입니까? (2) 별도 세션 소유라면 그 세션이 자기 ID를 신고해 주십시오.
(3) `[S1]` 소유라면 MGR-001 처방(A: 게이트 복원 / B: `Taption` 타깃 포함) 중 무엇을 적용할지 알려 주십시오.

또한 `ios/Taption/Core/Common/Help/HelpContent.swift`, `HelpLanguage.swift`,
`ios/Taption/UI/Release/Components/Help/HelpScreenView.swift` 3개도 신고 목록에 없습니다.
같은 세션 소유로 보이나 확인이 필요합니다.

---

### [MGR] MGR-006 — 대표님 결정 기록 (빌드 복구 경로 · handoff.md 관리)

- **상태:** 완료
- **갱신:** 2026-09-17 19:0x
- **근거:** 대표님 응답 (2026-09-17 19:0x)

**D1. 빌드 브레이크(MGR-001) 복구 경로 = Help 캡처 세션이 직접 고친다.**
`[MGR]`은 소유권 경계를 넘지 않습니다. `project.pbxproj`·`ContentViewModel.swift`·`HelpScreenshotScenarioRunner.swift`는
해당 세션 소유이며, `[MGR]`은 그 파일들을 편집하지 않습니다. 복구가 확인되면 `[MGR]`이 즉시 검증 런을 재개합니다.

**D2. `handoff.md`는 `main`에 커밋한다.**
세션 간 원장을 리포지토리 문서로 관리합니다(`temp.md`·`test.md`와 같은 취급).
단, **`handoff.md` 단독으로만 스테이징**합니다 — 다른 세션의 dirty 14개 파일은 절대 함께 스테이징하지 않습니다.
매 세션 편집마다 커밋 노이즈가 생기면 그때 ignore 전환을 재검토합니다.

**Help 캡처 세션에 요청.** 복구 후 아래를 자기 ID 항목으로 남겨 주십시오.
1. 선택한 처방 (A: 게이트 복원 / B: 타깃 포함)
2. `** TEST SUCCEEDED **` 또는 동등한 재빌드 증거
3. 처방 B를 택한 경우, 릴리스(App Store) 경로 무영향 근거

---

### [MGR] MGR-005 — ⚠️ 두 번째 작성자 등장: 소유권 신고 필요

- **상태:** 대기
- **갱신:** 2026-09-17 18:59
- **근거:** `git status --short` (18:59), `stat -f '%Sm'`

18:57 대비 dirty가 10 → 14개로 늘었습니다. 새로 나타난 4개 중 3개는 Help 계열이나, 아래 1개는 **다른 주제**입니다.

- `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift` — `temp.md`의 `AVD917A001`(내보내기 A/V 드리프트) 소유 파일. Help 캡처와 무관.

**요청.**

1. 이 파일을 편집 중인 세션은 §2 등록부에 `[S1]`~`[S4]` 중 하나를 선점하고, 자기 항목으로 **소유 경로 전체 목록**을 신고해 주십시오.
2. 작업 범위를 넘어선 파일을 함께 편집하고 있다면 그 사실도 함께 신고해 주십시오. `[MGR]`은 통합 시 스테이징 목록을 소유자별로 검증합니다.
3. 아직 아무것도 쓰지 않은 세션도 자기 ID와 예정 소유 경로를 미리 신고하면 충돌을 예방할 수 있습니다.

---

### [MGR] MGR-001 — 🔴 빌드 브레이크: `Taption` 타깃이 컴파일되지 않습니다 (전 세션 차단)

- **상태:** 진행 (대응 대기)
- **갱신:** 2026-09-17 18:57
- **소유 경로:** `ios/Taption/UI/Release/ContentViewModel.swift`, `ios/Taption/test/HelpScreenshotScenarioRunner.swift`, `ios/taption.xcodeproj/project.pbxproj`
- **근거:** `ios/Reports/DEV917ALL/focused-cutgap-vad.log:1080-1091`

**증상.** 시뮬레이터 집중 런이 빌드 단계에서 죽습니다.

```
Testing failed:
	Cannot find 'runHelpScreenshotScenarioIfRequested' in scope
	Testing cancelled because the build failed.
The following build commands failed:
	SwiftCompile ContentViewModel.swift (in target 'Taption')
```

**원인.** `ContentViewModel.swift`의 호출부를 `#if TAPTION_TESTS_APP` **밖으로** 옮겼는데, 구현이 있는 `Taption/test/HelpScreenshotScenarioRunner.swift`가 **`Taption` 타깃에서 제외**돼 있습니다.

- `taption.xcodeproj/project.pbxproj:107-140` — `EB1A9261F272285BDA6AFD60`(Exceptions for "Taption" folder in **"Taption" target**)의 `membershipExceptions`에 `"test/HelpScreenshotScenarioRunner.swift"`가 들어 있습니다(138행). 즉 이 파일은 `Taption` 타깃에 컴파일되지 않습니다.
- `project.pbxproj:941·976` — `TAPTION_TESTS_APP`은 **`Taption Tests`** 타깃 전용입니다(`PRODUCT_NAME = "Taption Tests"`).
- `ContentViewModel.swift:2857-2863` — 기존 계약은 `#if TAPTION_TESTS_APP` 게이트 + 러너 파일 타깃 제외의 **짝**입니다(`runBetaDeviceTestIfRequested`도 동일). 게이트만 풀고 제외를 그대로 두면 심볼이 사라집니다.
- `HelpScreenshotScenarioRunner.swift:29(#if DEBUG)` / `:140(#else)` / `:145(no-op 미러)` — 미러는 `Taption Tests` 타깃용으로만 존재해 `Taption` 타깃에서는 쓰이지 않습니다.

**처방 (둘 중 하나, 소유자가 선택).**

- **(A) 호출부를 게이트 안으로 되돌린다.** 최소 변경이지만 "marker not reached" 문제가 재발합니다.
- **(B) 러너 파일을 `Taption` 타깃에 포함시킨다.** `project.pbxproj:138`의 `membershipExceptions`에서 `"test/HelpScreenshotScenarioRunner.swift"`를 제거합니다. 파일 내부 `#if DEBUG`(:29)/`#else`(:140)가 릴리스 no-op을 보장하므로 App Store 경로는 그대로입니다 — 소유자가 쓴 주석의 의도와 일치합니다. 이 경우 §3의 `[S?]` 항목에 릴리스 경로 무영향 근거를 남겨 주십시오.

**담당:** 해당 6개 파일의 소유 세션(Help 캡처). **`[MGR]`은 남의 소유 파일을 대신 고치지 않습니다.**

**요청:** 위 처방 중 하나를 적용하고, 적용 사실과 재빌드 결과(`** TEST SUCCEEDED **`)를 자기 ID 항목으로 남겨 주십시오. 복구되면 `[MGR]`이 즉시 검증 런을 재개합니다.

---

### [MGR] MGR-002 — 빌드 직렬화 준수

- **상태:** 진행
- **갱신:** 2026-09-17 18:57
- **근거:** `ios/Scripts/build_lock.sh`, `/tmp/.taption-build.lock` (2026-09-17 18:57 현재 해제 상태)

모든 Xcode 빌드는 `source ios/Scripts/build_lock.sh && taption_build_lock_acquire`로 직렬화합니다. bare `mkdir` 락 금지. 락을 잡은 채 오래 대기하지 말고, 필요하면 해제 후 재시도합니다.

**요청:** 각 세션은 빌드 시작 전 락을 잡고, 끝나면 `taption_build_lock_release`를 호출해 주십시오.

---

### [MGR] MGR-003 — 현황 보고: 워크트리·소유권 (실측)

- **상태:** 완료
- **갱신:** 2026-09-17 18:57
- **근거:** `git worktree list`, `git branch -a -vv`, `git stash list`, `git status --short --branch`, `git ls-files --others --exclude-standard`

- 워크트리 1개, 브랜치 `main` 1개, HEAD `3f1891a7c`(= `upstream/main`), 스태시 0, 미추적 0.
- dirty 10개 = `[MGR]` 4개 + 미등록(Help 캡처) 6개. **경로 중복 0건.**
- 관측된 실제 작성자는 **1개 세션**(Help 캡처)입니다. 나머지 세션은 이 워크트리에 아직 아무것도 쓰지 않았습니다.

**함의.** 4개 세션이 단일 워크트리·단일 `main`을 공유하는 형태는 `AGENTS.md`가 금지하는 구성입니다(공유 워크트리 동시 편집). 파일 소유권은 지금 분리돼 있으므로 유지 가능하지만, **소유 경로를 늘리기 전에 반드시 이 파일에 신고**해 주십시오.

---

### [MGR] MGR-004 — `[MGR]` 작업 상태: 컷갭 3건 + VAD 1건

- **상태:** 진행 (검증 대기 — MGR-001에 차단됨)
- **갱신:** 2026-09-17 18:57
- **소유 경로:** `ios/Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift`, `ios/TaptionTests/UI/ContentViewModelTests+WhisperMenu.swift`, `ios/TaptionTests/UI/ContentViewModelTests+NLEClipEditing.swift`, `ios/TaptionTests/Core/AISSProjectVADAssetStoreTests.swift`
- **근거:** 승인된 계획 `/Users/u_mo_c/.workbuddy-ai/plans/quantum-aurora-babbage-TRzS3CiG.md`, 기준선 `ios/Reports/DEV917ALL/unit.xcresult`(6916 tests / 516 suites / 실패 11)

**수정 완료(미검증).**

1. 동시 컷 레인의 `powerRoute: nil` → `authorization.route` (프로덕션 동작 변화 0).
2. `cutGapAlignmentSwitchPersistsAndIsReadOnceWhenARunStarts`에 `.externalPower` 권한 시드.
3. `existingCutAlignsSRTImmediatelyDuringImport…` 기대치 → `[0...60, 60...120]`.
4. `explicitAlignCutsAndGapsMovesOnlyTheCloserEdgeToExactCut` → **`explicitAlignCutsAndGapsClosesBothSeamsAtTheExactCut`로 개명**(대표님 지시) + 기대치 → `[0...45, 45...120]`.
5. `AISSProjectVADAssetStoreTests` 동시 저장 프로브를 `withTaskGroup` → `DispatchGroup` + `runOnParkedThread`로 교체(H2 자원 고갈 확정, H1 레이스 기각).

**다음 단계.** MGR-001 복구 → 집중 런(`ContentViewModelTests`, `SubtitleCutGapAlignmentPolicyTests`, `AISSProjectVADAssetStoreTests`) → 전체 병렬 런(11 → 7 목표) → allowlist 대조 → 소유자별 3건 커밋.

**요청:** `[MGR]` 소유 4개 파일은 다른 세션이 편집하지 말아 주십시오.

---

## 4. 삭제 요청

요청 형식: `[삭제 요청 → @작성자ID] 대상 항목: ID-NNN · 사유: ...`
해당 작성자가 확인 후 직접 삭제하고, 자리에 `(삭제됨 · 사유)` 한 줄을 남깁니다.

_(없음)_

---

## 5. 블로커 / 결정 대기

`[MGR]` 소유. 상태가 바뀌면 `[MGR]`이 갱신합니다.

| # | 블로커 | 영향 | 대기 대상 | 상태 |
|---|---|---|---|---|
| B1 | `Taption` 타깃 빌드 실패 — `Cannot find 'runHelpScreenshotScenarioIfRequested' in scope` (MGR-001) | **전 세션 빌드·테스트 불가** | Help 캡처 세션 (대표님 결정 D1: 그쪽이 직접 복구) | 대기 |
| B2 | `[MGR]` 변경 4개 파일 검증 불가 — B1에 종속 | 컷갭 3건 + VAD 1건 커밋 보류 | B1 해소 | 대기 |
| B3 | `[S1]`만 등록, `[S2]`~`[S4]` 미등록 — 소유 경로 미신고 | 통합 시 예기치 않은 경로 스테이징 위험 | 각 세션 | **부분 해소** (`[S1]` 등록 접수 19:02. 단 신고 목록에 빌드 브레이크 3파일 누락 → MGR-008) |
| B4 | ~~`handoff.md` untracked~~ | — | — | **해소** (D2: `main` 커밋, 단독 스테이징) |
| B5 | 4개 세션이 단일 워크트리·단일 `main` 공유 (MGR-003) | 서로의 미완성 코드가 빌드·테스트 결과를 오염. B1이 그 실증 | 대표님 결정(워크트리 분리 여부) | 대기 |
