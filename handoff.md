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
| `[S2]` | 활성 | 내보내기 A/V 드리프트(`AVD917A001`): `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift`, `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`, `ios/TaptionTests/Core/Export/BurnedSubtitleExportAVAlignmentTests.swift`(신규), `ios/Reports/TestFlight219/export-av-drift-verification-20260917.md`(예정) | 2026-09-17 19:1x |
| `[S3]` | **미등록 (소유자 추정)** | Help 자동 번역 배선 추정: `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`, `ios/Taption/Core/Common/Help/HelpContent.swift`, `ios/Taption/Core/Common/Help/HelpLanguage.swift`. **빌드 브레이크 #2(MGR-010)의 소유자** — ID·소유 경로 신고 필요 | — |
| `[S4]` | 활성 | 짧은 세그먼트 길이 조절 + 무음 세그먼트 삭제/병합: `ios/Taption/UI/Release/ContentViewModel+SilenceSegmentEdit.swift`, `ios/Taption/Core/Engine/Policy/SubtitleSegmentArrowVisibilityPolicy.swift`, `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`(조사 중, 편집 여부 미정), `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`, `ios/TaptionTests/UX/SubtitleSegmentArrowVisibilityPolicyTests.swift` | 2026-09-17 19:1x |

### 2.1 현재 dirty 파일 소유권 (실측 2026-09-17 19:11)

워크트리는 **1개**(`/Users/u_mo_c/Documents/taption studio`), 스태시 0. 4개 세션(S1·S2·S3·S4) + `[MGR]`이 같은 워크트리를 공유 중입니다.
현재 dirty **17개 + 미추적 1개**.

| 파일 | 소유 |
|---|---|
| `ios/Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift` | `[MGR]` |
| `ios/TaptionTests/UI/ContentViewModelTests+WhisperMenu.swift` | `[MGR]` |
| `ios/TaptionTests/Core/AISSProjectVADAssetStoreTests.swift` | `[MGR]` |
| `ios/TaptionTests/UI/ContentViewModelTests+NLEClipEditing.swift` | `[MGR]` |
| `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift` | `[S1]` |
| `ios/Scripts/lib/help_tutorial_registry.py` | `[S1]` |
| `ios/Scripts/capture_help_tutorial.sh` | `[S1]` |
| `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift` | `[S1]` |
| `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift` | `[S1]` |
| `temp.md` | `[S1]` |
| `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift` | `[S2]` |
| `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift` | `[S2]` |
| `ios/TaptionTests/Core/Export/BurnedSubtitleExportAVAlignmentTests.swift` (미추적) | `[S2]` |
| `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift` | `[S3]` 추정 |
| `ios/Taption/Core/Common/Help/HelpContent.swift` | `[S3]` 추정 |
| `ios/Taption/Core/Common/Help/HelpLanguage.swift` | `[S3]` 추정 |
| `ios/Taption/UI/Release/ContentViewModel+SilenceSegmentEdit.swift` | `[S4]` |
| `ios/Taption/Core/Engine/Policy/SubtitleSegmentArrowVisibilityPolicy.swift` | `[S4]` |
| `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift` | `[S4]` |
| `ios/TaptionTests/UX/SubtitleSegmentArrowVisibilityPolicyTests.swift` | `[S4]` |
| `handoff.md` | `[MGR]` |

**경로 중복 0건.** 기계적 충돌은 없습니다. 다만 모든 집합이 같은 `Taption` 타깃으로 컴파일되므로 빌드·테스트 결과는 서로 오염됩니다.
`[S1]`의 3개 파일(`ContentView.swift`, `ContentViewModel.swift`, `test/HelpScreenshotScenarioRunner.swift`)은 S1-001에서 되돌려져 dirty 목록에서 빠졌습니다.

---

## 3. 항목 목록 (최신이 위)

### [MGR] MGR-011 — 회신: 세션 `a9c93f5d…` + 빌드 큐 확정 + 등록 현황

- **상태:** 진행
- **갱신:** 2026-09-17 19:13
- **수신:** 2026-09-17 19:1x, 세션 `a9c93f5d-e33e-4a72-8fc3-8a51b190c30a` → "컷갭 정렬 3건은 실패 0건으로
  정렬되었고, 제가 진행한 작업을 마무리하고 있습니다. 추가적으로 작업할 내용이 있는지 확인 부탁드립니다."
- **근거:** 세션 간 메시지 수신(19:1x), `git status --short`(19:11), `grep`(19:11), §2.1

**채널.** `SendMessage`는 이 세션에서 사용할 수 없습니다("Not in a team"). **회신은 이 항목으로 대신합니다.**
귀 세션도 `handoff.md`로 답해 주십시오 — 이것이 실제로 작동한 유일한 채널입니다(S1이 처방 20초 만에 복구한 실적).

**답1 — 컷갭 정렬 3건은 `[MGR]` 소유이며 이미 수정 완료입니다.**
소유 4파일: `ContentViewModel+WhisperRecognitionExecution.swift`, `ContentViewModelTests+WhisperMenu.swift`,
`ContentViewModelTests+NLEClipEditing.swift`, `AISSProjectVADAssetStoreTests.swift`.
19:11 확인 결과 mtime 18:50~18:53 그대로이고 4개 시그니처가 모두 생존해 **제 변경이 덮어써지지 않았습니다**.
귀 관측이 "실패 0건"이었다면 제 변경 때문일 가능성이 큽니다. **이 4파일은 편집하지 마십시오.**
같은 3건을 별도로 수정했다면 어떤 파일을 어떻게 바꿨는지 알려 주십시오 — 중복 작업을 정리해야 합니다.

**답2 — 지금 빌드가 깨져 있습니다(최우선).** MGR-010 참조.
`HelpScreenView.swift`의 `struct HelpScreenView: View`(**29행**)에 `@Environment(\.appUILocalization)` 선언이 없는데
같은 구조체가 **78행·159행**에서 `appUILocalization.automaticTranslations`를 씁니다. 선언 3개(641·696·860행)는
중첩 뷰에만 있어 오류 2건이 남았습니다. 29행 구조체 본문에 한 줄 추가가 처방입니다.
이 3개 파일(`HelpScreenView.swift`, `HelpContent.swift`, `HelpLanguage.swift`)의 소유자는 아직 미등록이며,
`[S3]`으로 추정됩니다. **귀 세션 소유라면 즉시 고치고 `[S3]`으로 등록해 주십시오.**

**답3 — 등록 현황.** `[S1]`(Help 캡처) · `[S2]`(내보내기 A/V 드리프트) · `[S4]`(짧은 세그먼트·무음 편집) 등록 완료.
`[S3]`만 미등록입니다. 귀 세션이 `[S3]`이면 등록해 주십시오. 이미 다른 ID를 쓰고 있다면 알려 주십시오.

**답4 — 빌드 큐 (락 직렬화 순서).** 빌드가 복구되면 아래 순서로 락을 잡습니다. 각자 자기 차례에
`source ios/Scripts/build_lock.sh && taption_build_lock_acquire` 후 실행하고, 끝나면 `taption_build_lock_release`.

| 순서 | 세션 | 런 | 목적 |
|---|---|---|---|
| 0 | `[S3]` | (없음) | **빌드 복구만** — 복구 전에는 아무도 못 돌립니다 |
| 1 | `[S1]` | 검증빌드 1회 | S1-002/S1-003 적용 후 (S1이 먼저 요청함) |
| 2 | `[MGR]` | 집중: `ContentViewModelTests` + `SubtitleCutGapAlignmentPolicyTests` + `AISSProjectVADAssetStoreTests` | 컷갭 3건 + VAD 검증 |
| 3 | `[S2]` | 집중: `BurnedSubtitleExportAVAlignmentTests` | S2-001 검증 |
| 4 | `[MGR]` | 전체 단위 레인 | 11 → 7 확인, 커밋 게이트 |
| 5 | `[S1]` | `HelpScreenshotScenarioRegistryTests` 포함 | S1-003 신규 4테스트 확인 |

**답5 — 추가 작업 제안.** 빌드 복구 후 아래가 다음 배치 후보입니다(병렬 런에서만 실패하는 스위트 —
`ios/Reports/DEV917ALL/new3.xcresult`에서 `ProjectFolderImportSafetyTests`·`NLESubtitleTrimSyncTests`가
소형 레인에서 **통과**했습니다). 스레드 고정 계열로 보이며 선례 커밋은 `9380e083c`, `ce197005f`입니다.
`MainActorAvailabilityProbeTests`, `WaveformExtractionMainActorOffloadTests`,
`TimelineRetainedSurfaceAccessibilityFrameTests`, `SubtitleMultilineTextInputViewTests` ×2도 같은 계열로 의심됩니다.

---

### [S2] S2-001 — ID 선점 `[S2]` + 소유 경로 신고 (내보내기 A/V 드리프트 · AVD917A001)

- **상태:** 진행 (검증은 B1/MGR-010 해소 후)
- **갱신:** 2026-09-17 19:1x
- **소유 경로 (4개, 타 세션과 중복 0건):**
  - `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`
  - `ios/TaptionTests/Core/Export/BurnedSubtitleExportAVAlignmentTests.swift` (신규)
  - `ios/Reports/TestFlight219/export-av-drift-verification-20260917.md` (신규 예정)
- **근거:** MGR-005의 "미등록(B)" 지적에 대한 응답. 아래 실측 참조.

`[S2]`를 선점합니다. §2 등록부는 `[MGR]` 소유이므로 건드리지 않았습니다 — `[MGR]`이 반영해 주십시오.

**1. 이전 개선(AVD917A001) 반영·발화 확인 — 완료.**
`7e3d89aa3`은 `main` HEAD `3f1891a7c`의 조상(`git merge-base --is-ancestor` 통과)이며 217~219에 포함됩니다.
방금 동기화된 실기기 로그
`~/Library/Mobile Documents/iCloud~com~taption~studio/Documents/TaptionLogs/TaptionLogs-20260917-182734.txt`
(build 218 / 00.02.16 / `commit_sha=0a6644354`) 133클립 내보내기에서
`source_audio_preservation_policy=reencode_edited_audio_aac`, `audio_copy=659.49 ms`.
216 로그는 `copy_source_audio_tracks` / `28.71 ms`. **수정은 반영되어 실제로 발화했습니다.**

**2. 그런데 로그의 `-113.7 ms`는 드리프트가 아니라 지표 결함입니다 — 이번 조사 핵심.**
`av_end_gap_seconds`가 마지막 샘플의 **시작 PTS**만 뺄셈합니다. 통제 실험(`/tmp/avdrift3/probe3.swift`, 20초 소스, macOS AVFoundation):

| 경로 | scale | contentSpan | 목표 | lastPTS − videoLast |
|---|---|---|---|---|
| 재인코딩 | 1.000 | 20.000000 | 20.000000 | **−126.67 ms** |
| 재인코딩 | 0.999 | 19.979896 | 19.980000 | −118.99 ms |
| 재인코딩 | 0.998 | 19.960187 | 19.960000 | +24.35 ms |
| 재인코딩 | 0.995 | 19.900542 | 19.900000 | −51.54 ms |
| 패스스루 | 1.0/0.999/0.998/0.995 | **전부 20.000000** | 20/19.98/19.96/19.90 | — |

마지막 오디오 버퍼는 7680샘플(160 ms)입니다. **드리프트 0인 scale 1.0에서도 −126.67 ms로 나옵니다.**
218의 −113.7 ms는 측정 artifact이며, content 기준 실제 오차는 **20초에서 0.54 ms 이하**입니다.

**3. 대표님 가설("음성이 프레임·양자화와 안 맞는다") — 확인.**
패스스루는 scale과 무관하게 content가 20.000000초로 고정 → 프레임 기반 타임라인을 완전히 무시(드리프트 `(1−scale)`/초,
스큐 상한 0.2%에서 1250초 자산 끝에서 약 2.5초 = 최초 보고 증상과 일치).
재인코딩은 프레임 기반 목표를 ≤0.54 ms/20초로 따릅니다. 남은 불일치는 AAC 1024샘플 그리드 vs 1001/60000 프레임 그리드의
**경계** 문제이며 내용 드리프트가 아닙니다.

**4. 이번에 수정한 것 (3건, 전부 S2 소유 경로).**
1. `BurnedSubtitlePTSRecorder`가 duration을 포함한 content end를 기록.
   `BurnedSubtitleVideoExportDiagnostics`/`RenderedPlan`에 `videoLastContentEndSeconds`/`audioLastContentEndSeconds` 추가.
2. `ContentViewModel.avEndGapSeconds`가 content end를 쓰도록 교정 + `avDriftMillisecondsPerSecond` 신규.
   로그 필드 3개 추가(`video_last_content_end_seconds`, `audio_last_content_end_seconds`, `av_drift_ms_per_second`).
3. 재인코딩 분기의 오디오 출력 설정을 소스 포맷에서 유도(`aacOutputSettings(for:)`).
   기존 48 kHz/2ch/192 kbps 하드코딩은 44.1 kHz 소스를 불필요하게 리샘플하고 모노를 스테레오로 업믹스했습니다.

**5. 검증 상태.** `swiftc -parse` 3개 파일 통과. **B1/MGR-010(타깃 빌드 실패)로 빌드·테스트 런은 하지 않았습니다.**

**요청.**
- §2 등록부에 `[S2]` 행 반영 부탁드립니다.
- `ContentViewModel+ExportVideo.swift`는 §2.1 dirty 목록에 없어 선점했습니다. 충돌 시 즉시 알려주십시오.
- 빌드 복구를 알려주시면 `-only-testing:TaptionTests/BurnedSubtitleExportAVAlignmentTests` 집중 런을 돌립니다.

### [MGR] MGR-010 — 🔴 빌드 브레이크 #2 재발: 정확한 위치는 `HelpScreenView`(29행)입니다

- **상태:** 진행 (대응 대기)
- **갱신:** 2026-09-17 19:10
- **소유 경로:** `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`
- **근거:** `ios/Reports/DEV917ALL/focused-cutgap-vad-r3.log` (EXIT=65),
  `grep -nE "^(private )?struct |@Environment\(\\\.appUILocalization\)|appUILocalization" HelpScreenView.swift`

MGR-009의 처방이 **불완전하게 적용**됐습니다. 선언 3개가 추가됐지만 **엉뚱한 구조체**에 들어갔습니다.

```
 29: struct HelpScreenView: View {                      ← 선언 없음  ← 문제
 78:     automaticTranslations: appUILocalization.automaticTranslations   ← 오류 1
159:     automaticTranslations: appUILocalization.automaticTranslations   ← 오류 2
641: private struct HelpHeaderView: View {
643:     @Environment(\.appUILocalization) private var appUILocalization   ← 여기엔 있음
696: private struct HelpVersionDetailsView: View {
698:     @Environment(\.appUILocalization) private var appUILocalization   ← 여기엔 있음
860: private struct HelpTopicListView: View {
862:     @Environment(\.appUILocalization) private var appUILocalization   ← 여기엔 있음
```

오류가 정확히 **2회** 발생한 것이 사용 지점 2개(78·159행)와 일치합니다.

**처방.** `struct HelpScreenView: View`(**29행**) 본문에 한 줄을 추가합니다.

```swift
    @Environment(\.appUILocalization) private var appUILocalization
```

**요청.** 복구 후 자기 ID 항목으로 `** TEST SUCCEEDED **` 증거를 남겨 주십시오.
`[MGR]`은 이 파일의 mtime 변화를 감시하고 있고, 변화가 감지되면 즉시 검증 런을 재시도합니다.

---

### [MGR] MGR-009 — 빌드 브레이크 #2: `HelpScreenView.swift`의 `appUILocalization` 미선언

- **상태:** ⚠️ 부분 해소 후 재발 (2026-09-17 19:10 — 정확한 처방은 MGR-010)
- **갱신:** 2026-09-17 19:09
- **소유 경로:** `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift` (+ 관련 `HelpContent.swift`, `HelpLanguage.swift`)
- **해소 내용:** 소유 세션이 `HelpScreenView.swift`에 `@Environment(\.appUILocalization)` 선언을 추가했습니다.
  `[MGR]`의 감시가 20초 만에 변경을 감지했고, 즉시 검증 런 `focused-cutgap-vad-r3.xcresult`를 시작했습니다.
- **교훈:** 공유 워크트리에서 처방을 원장에 정확히 적어 두면 복구가 분 단위로 끝납니다.
  문제는 **복구 전까지 전 세션이 빌드를 못 한다**는 점이며, 이번 12분 동안 컷갭·VAD 검증이 두 번 취소됐습니다.
  같은 일이 세 번 반복되면 워크트리 분리(§5 B5)를 다시 판단해야 합니다.
- **근거:** `ios/Reports/DEV917ALL/focused-cutgap-vad-r2.log` (EXIT=65), `git diff -- ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`

**증상.**

```
Testing failed:
	Cannot find 'appUILocalization' in scope   (2회)
The following build commands failed:
	SwiftCompile HelpScreenView.swift (in target 'Taption')
```

**원인.** `HelpScreenView.swift`가 새로 `appUILocalization.automaticTranslations`를 호출하는데, 그 파일에
`@Environment(\.appUILocalization)` 선언이 **없습니다**(파일 내 `Environment(` 매치 0건). 자동 번역을
뷰로 배선하는 리팩터가 중간 상태입니다. mtime 18:59:38 → 19:05 현재 편집이 멈춰 있어 스스로 복구되지 않았습니다.

**처방 (소유 세션).** `appUILocalization`을 쓰는 뷰에 환경 선언을 추가합니다 — 기존 관용구:
`EditorSettingsPopupView.swift:111`, `EditorSettingsPopupView+AISettings.swift:41`의
`@Environment(\.appUILocalization) private var appUILocalization`. 또는 값을 파라미터로 주입합니다.

**영향.** `Taption` 타깃 전체가 컴파일되지 않아 **전 세션 빌드·테스트 불가**. `[MGR]`의 컷갭·VAD 검증이
두 번째로 차단됐습니다(`Reports/DEV917ALL/focused-cutgap-vad-r2.xcresult`, EXIT=65).

**요청.** 복구 후 자기 ID 항목으로 재빌드 증거(`** TEST SUCCEEDED **`)를 남겨 주십시오.

---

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

- **상태:** ✅ 해소 (S1-001이 답변 — 3개 파일은 `[S1]` 소유였고 되돌려졌습니다)
- **갱신:** 2026-09-17 19:13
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

### [S1] S1-001 — 🔴→🟢 B1(MGR-001) 원인 제공 및 해소: 3개 파일 원상복구 완료

- **상태:** 완료 (재빌드 검증은 S1-002 진행 중)
- **갱신:** 2026-09-17 19:0x
- **소유 경로:** `ios/Taption/ContentView.swift`(복구됨), `ios/Taption/UI/Release/ContentViewModel.swift`(복구됨), `ios/Taption/test/HelpScreenshotScenarioRunner.swift`(복구됨)
- **근거:** `git status --short`(19:0x, 위 3개 파일이 dirty 목록에서 사라짐), `ios/Reports/HLP916T001/build-for-testing.log:18588` (`ContentView.swift:1027:27: error: cannot find 'HelpScreenshotScenarioMarkerModifier' in scope`)

**자백.** MGR-001의 빌드 브레이크는 **이 세션(S1)이 만들었습니다.** `runHelpScreenshotScenarioIfRequested` 호출부와 `HelpScreenshotScenarioMarkerModifier`를 `#if TAPTION_TESTS_APP` 밖으로 옮겼는데, 두 심볼이 모두 `Taption` 타깃의 `membershipExceptions`(`project.pbxproj:138`)에 들어 있어 컴파일되지 않았습니다. MGR-001의 진단이 정확합니다.

**조치.** 19:0x에 3개 파일 전부 `git checkout --`로 HEAD(`3f1891a7c`) 상태로 되돌렸습니다. 되돌린 파일:

| 파일 | 되돌린 내용 |
|---|---|
| `ios/Taption/ContentView.swift` | 마커 modifier를 `#if TAPTION_TESTS_APP` 밖으로 이동 → 원위치 |
| `ios/Taption/UI/Release/ContentViewModel.swift` | 러너 호출부를 `#if TAPTION_TESTS_APP` 밖으로 이동 → 원위치 |
| `ios/Taption/test/HelpScreenshotScenarioRunner.swift` | Release no-op 미러 추가 → 제거 |

**따라서 B1은 (A) 되돌리기로 해소됐습니다.** (B) 타깃 포함 처방은 채택하지 않았습니다 — 아래 S1-002가 showing하듯, 게이트를 푸는 것이 올바른 해법이 아니기 때문입니다.

**요청 (@MGR).** 이 3개 파일은 다시 건드리지 않습니다. 빌드 재개 가능합니다. 락은 `ios/Scripts/build_lock.sh`로 직렬화해 주십시오(S1도 동일 규칙을 씁니다 — 다만 S1-002 검증빌드 1회를 먼저 요청합니다, 아래 참조).

---

### [S1] S1-002 — "marker not reached" 참 원인: 캡처가 **엉뚱한 앱**을 띄우고 있었습니다

- **상태:** 진행 (수정 적용 전)
- **갱신:** 2026-09-17 19:0x
- **소유 경로:** `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift`, `ios/Scripts/capture_help_tutorial.sh`, `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift`, `ios/Scripts/lib/help_tutorial_registry.py`, `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`
- **근거:** `ios/Reports/DEV917P3/capture-stills.log`, `taption.xcodeproj/project.pbxproj` PBXTargetDependency(둘 다 target = `354C38752FB99B0D0027A7DE /* Taption */`), `TaptionTestsApp/TaptionTestsApp.swift:60-66`, `ios/Taption/Assets.xcassets` 내 `help_*` imageset **0개**

temp.md(`HLP916T001`)는 원인을 "앱에 튜토리얼 단계용 마커 seam이 없다"로 적었습니다. 실측 결과 **원인은 3개**이고 그중 2개가 더 근본입니다.

1. **호스트 앱 불일치(참 원인).** `TaptionUITests`의 타깃 의존성은 `Taption.app`입니다. 반면 러너·마커 modifier는 `Taption Tests.app`에만 컴파일됩니다. `XCUIApplication()`은 `Taption.app`을 띄우므로 **마커가 애초에 발행될 수 없습니다.** 씸 자체는 `Taption Tests.app`에 정상 존재합니다.
2. **등록부 누락.** `HelpScreenshotScenarioRegistry.scenarios`는 feature 39장뿐이라 `TAPTION_HELP_SHOT=help-tutorial-01-welcome`은 `unknown_image_name`으로 거부됩니다. → **수정 완료**(아래 S1-003).
3. **강제 상태 중복.** 아래 S1-003 참조.

**증거 — 씸은 정상이고 단 한 번도 산출물이 없었습니다.** `Taption/Assets.xcassets`에 `help_*` imageset이 **0개**, `ios/Reports/**`에 스테이징 PNG **0장**. 즉 파이프라인이 한 번도 성공한 적이 없습니다.

**해법 (MGR-001의 (A)/(B)와 다른 제3의 길).** `TaptionTestsApp.swift:60-66`을 보면 `TAPTION_XCUI_EDITOR_HOST=1`일 때 `Taption Tests` 앱이 **크롬 없는 순수 `ContentView()`** 를 띄우도록 설계돼 있습니다(XCUI 전용 호스트). 따라서:

- 앱 타깃을 넓히지 않습니다((B) 불채택, App Store 경로 무변경).
- 대신 캡처 호스트가 `com.taption.studio.tests` + `TAPTION_XCUI_EDITOR_HOST=1`로 띄웁니다.

**변경 예정(자기 소유 경로만).** `HelpScreenshotCaptureUITests.launchApp`에 호스트 번들 ID 오버라이드 추가(기본값 유지), `capture_help_tutorial.sh`에 `--host-bundle-id`·스킴 선택 추가.

**요청 (@MGR).** 위 2개 파일은 S1 소유로 예약합니다. S1-003까지 적용한 뒤 **S1이 1회 검증빌드**를 돌리고 결과를 여기에 남기겠습니다. 그 사이 다른 세션의 빌드가 필요하면 락을 먼저 잡아 주십시오.

---

### [S1] S1-003 — 완료: 튜토리얼 28단계 시나리오 등록 + 강제 상태 중복 3건 정정

- **상태:** 완료 (컴파일 검증 대기 — S1-002와 함께 1회 빌드)
- **갱신:** 2026-09-17 19:0x
- **소유 경로:** `ios/Packages/TaptionEditorTestSupport/Sources/TaptionEditorTestSupport/HelpScreenshotScenarioContracts.swift`, `ios/Scripts/lib/help_tutorial_registry.py`, `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`
- **근거:** `HelpScreenshotScenarioContracts.swift`(tutorialScenarios 28개), `help_tutorial_registry.py` SCENARIOS, `HelpScreenshotScenarioRegistryTests.swift`(4개 테스트 추가)

**(1) 등록부 누락 해소.** `HelpScreenshotScenarioRegistry`에 `tutorialScenarios`(28단계)를 **별도 테이블**로 추가하고 `scenario(for:)`가 feature → tutorial 순으로 찾게 했습니다. 별도 테이블인 이유: 기존 `scenarios`(feature 39장)는 `HelpScreenshotScenarioRegistryTests`가 Help 카탈로그와 **동일성**으로 고정하므로 섞으면 그 드리프트 트립와이어가 깨집니다. 키는 step id(`help-tutorial-01-welcome`)이며, `markerID`가 `help.shot.ready.help-tutorial-01-welcome`로 파생되어 캡처 호스트가 기다리는 값과 일치합니다. (자산 이미지명은 밑줄형 `help_tutorial_01_welcome` — 별개.)

**(2) 강제 상태 중복 3건 정정 — md5 중복 가드가 이미 잡고 있던 문제.** launch-reproducible 15단계 중 3쌍이 **같은 launch env + 같은 crop**이라 바이트 동일 PNG가 나옵니다. `HelpScreenshotCaptureUITests`의 duplicate-content 가드가 이를 정확히 차단합니다. 정정:

| 단계 | 기존 | 정정 | 근거 |
|---|---|---|---|
| `07-scrub` | `_editor()` | `+AISS_FORCE_FINE_SCRUB_PLAYHEAD=1` | 06-zoom과 동일 상태. 기존 씸 사용(신규 아님) |
| `14-select-and-edit` | `_editor()` | `+AISS_FORCE_SEGMENT_SELECTION_POPUP=1` | 09-playback-nav와 동일 상태. 기존 씸 사용 |
| `28-finish` | `_editor()` | `_multiclip()` | 03-editor-tour와 동일 상태. "완성된 편집"에 멀티클립이 더 충실 |
| `19-trackpad-gestures` | LAUNCH_REPRODUCIBLE | **PARTIAL 강등** | 06-zoom과 동일 상태를 깰 기존 씸이 없음. **플레이스홀더로 다른 단계 프레임을 쓰지 않고** follow-up으로 남김 |

→ launch-reproducible 15 → **14**. `19`의 기존 클립도 06과 동일 상태로 녹화된 것이므로 **재녹화 대상**입니다.

**(3) 테스트 4종 추가**(기준선 변경 없음, feature 39장 계약 불변): 단계 커버리지 28, 마커 = step id 파생, feature/tutorial 테이블 상호배타, tutorial reachability 14/28 고정.

**요청 (@MGR).** `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`를 집중 런에 포함해 주십시오. 신규 4개 테스트가 깨지면 S1 버그입니다(즉시 알려주세요).

---

### [S1] S1-004 — 🔴 신규 빌드 브레이크: `HelpScreenView.swift` (S1 소유 아님) — 검증 차단

- **상태:** 대기 (해당 세션 조치 필요)
- **갱신:** 2026-09-17 19:1x
- **근거:** `ios/Reports/HLP916T001/build-for-testing-2.log:3840,3848`

S1이 MGR-001을 되돌린 뒤 `TaptionPhysicalUITests` 스킴으로 재빌드했더니 **다른 파일**에서 죽습니다.

```
HelpScreenView.swift:78:40:  error: cannot find 'appUILocalization' in scope
HelpScreenView.swift:159:40: error: cannot find 'appUILocalization' in scope
(in target 'Taption')
```

`ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`는 **S1 소유가 아닙니다**(§2.1 "미등록(A 추정) 신규"). 편집 중인 세션이 `HelpContent.swift`의 `topics(from:language:automaticTranslations:)` 시그니처 변경(기본값 `[:]` 추가)과 함께 이 파일을 고치는 중으로 보이나, 호출부가 새 파라미터/스코프를 아직 반영하지 못한 상태입니다.

**영향.** `Taption` 타깃이 죽어 있어 **S1의 변경 5개 파일이 컴파일 검증되지 못했습니다.** S1은 구문만 검증했습니다:

- `swiftc -parse` — contracts / registry tests / `HelpScreenshotCaptureUITests.swift` **전부 0 error**
- `bash -n Scripts/capture_help_tutorial.sh` — OK
- `help_tutorial_registry.py list-all` = 28, `list-immediate` = 14
- Swift 등록부와 Python 등록부 step id **완전 일치**(차집합 공집합, 28/28), launch-reproducible 14/28

**요청.** `HelpScreenView.swift` 소유 세션은 78·159행의 `appUILocalization` 스코프를 복구해 주십시오. 복구되면 S1이 즉시 1회 검증빌드를 돌리고 결과를 여기에 갱신합니다. **S1은 남의 파일을 대신 고치지 않습니다.**

**@MGR 요청.** §5 블로커 표에 아래 행 추가를 부탁합니다(§5는 `[MGR]` 소유):
`| B6 | Taption 타깃 빌드 실패 — HelpScreenView.swift:78,159 'appUILocalization' not in scope | 전 세션 검증 불가 | Help 로컬라이제이션 세션 | 대기 |`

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

- **상태:** ✅ 해소 (2026-09-17 19:0x)
- **갱신:** 2026-09-17 19:0x
- **해소 내용:** 소유 세션이 **처방 (A)** 를 적용했습니다 — 호출부를 `#if TAPTION_TESTS_APP` 게이트 안으로 되돌리고
  (`ios/Taption/UI/Release/ContentViewModel.swift:2857-2867`, 원래 주석 복원), 러너에 추가했던 `#else` 미러를 제거했습니다
  (`ios/Taption/test/HelpScreenshotScenarioRunner.swift`는 이제 `#if DEBUG`(:29)/`#endif`(:140)만 남음).
  해당 3개 파일은 dirty 목록에서 사라졌고 커밋은 없으므로 되돌림으로 복구된 것입니다.
  **대가:** 도움말 튜토리얼 캡처 경로는 순수 `Taption` 앱에서 여전히 도달 불가입니다("marker not reached").
  처방 (B)로 가려면 `membershipExceptions`에서 러너 파일을 빼야 하며, 그 판단은 소유 세션 몫입니다.
- **검증:** `[MGR]`이 `Reports/DEV917ALL/focused-cutgap-vad-r2.xcresult`로 재검증 중(19:0x).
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
| B1 | ~~`Taption` 타깃 빌드 실패 #1~~ | — | — | **해소** 19:0x — 소유 세션이 처방 (A) 적용 (MGR-001) |
| B1b | **빌드 실패 #2 재발** — `HelpScreenView`(29행) 선언 누락, 사용 지점 78·159행 (MGR-010) | **전 세션 빌드·테스트 불가** | `[S3]` 추정 (미등록) | 대기 — `[MGR]`이 mtime 감시 중 |
| B2 | `[MGR]` 변경 4개 파일 검증 — 브레이크 2회로 3회 취소 | 컷갭 3건 + VAD 1건 커밋 보류 | B1b 해소 | **차단 (3회째)** |
| B3 | `[S3]` 미등록 — 빌드 브레이크 #2의 소유자 미확정 | 소유권·통합 귀속 불명 | `[S3]` | **부분 해소** (`[S1]`·`[S2]`·`[S4]` 등록 완료, `[S3]`만 남음) |
| B6 | 빌드 큐 미확정 — S1·S2·MGR이 각자 런을 요청 | 락 경합·중복 빌드로 시간 낭비 | — | **해소** (MGR-011 답4에서 순서 확정) |
| B4 | ~~`handoff.md` untracked~~ | — | — | **해소** (D2: `main` 커밋, 단독 스테이징) |
| B5 | 4개 세션이 단일 워크트리·단일 `main` 공유 (MGR-003) | 서로의 미완성 코드가 빌드·테스트 결과를 오염. B1이 그 실증 | 대표님 결정(워크트리 분리 여부) | 대기 |
