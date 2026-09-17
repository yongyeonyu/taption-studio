# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

---

## 이어가기 프로토콜 (새 채팅 진입용)

새 채팅에서 `Taption 이어서` / `새 채팅 이어서` / `이어가기 프로토콜 실행`로 시작하면 아래 순서를 따른다.
과거 채팅 요약이나 붙여넣은 인계 문서를 요구하지 않고, **리포지토리와 실측 증거에서 현재 사실을 복구**한다.

### 1. 상태 복구 — 읽기 전용

```bash
cd "/Users/u_mo_c/Documents/taption studio"
git status --short --branch                      # 브랜치·HEAD·upstream 동기화·dirty
git log --oneline -5                             # 최근 커밋
git ls-files --others --exclude-standard         # untracked (미커밋 작업·타 세션 산출물)
```

- 리모트: `upstream` = `https://github.com/yongyeonyu/taption-studio.git`.
- **날짜가 지난 인계 라벨·버전·SHA를 현재 사실로 쓰지 않는다.** 항상 위 명령으로 다시 읽는다.
- 기준값은 매 세션 재확인한다 (아래는 2026-09-17 08:5x 실측이며 이후 변할 수 있음):
  **브랜치 `main`, HEAD `d01997fa2`, upstream 동기, 워킹트리 클린.**
  `fix/export-progress-heartbeat`는 대표님 승인으로 `main`에 병합·푸시 완료(병합 커밋 `d01997fa2`).
  이후 단계는 `main`에 직접 커밋·푸시한다.

#### 기기 테스트 인프라 사실 (2026-09-17 실측, 문서와 다름)
- 실기기 XCUITest 스킴은 **`TaptionPhysicalUITests`**(호스트 앱 `Taption Tests.app`).
  단위 테스트는 스킴 **`Taption`**. `Taption Tests.xcscheme`은 `<Testables>`가 비어 있어
  **0건 실행인데 SUCCEEDED**로 나온다.
- `TaptionTests`는 `TEST_HOST`/`BUNDLE_LOADER`가 `Taption.app`으로 설정돼 **기기 실행 가능**.
  Swift Testing 78 `@Suite`(약 7113 `@Test`) + `XCTestCase` 38개.
- **기기 적대 스위트 판정기**: `ios/Scripts/lib/device_suite_manifest.py --report-dir <dir>`.
  `#filePath`·`currentDirectoryPath`·`repositoryRoot`·`sourceFile`·`Bundle.main.bundlePath`를
  읽는 파일은 기기에서 절대 통과 불가 → allowlist(88)/quarantine(1)/excluded(27)로 분리.
  합 116 = 78 + 38로 정확히 일치. 시뮬레이터에서는 세 목록을 모두 합쳐 돌린다.
- **xcodebuild exit 65 = "테스트 실패"이지 "빌드 실패"가 아니다.** 판정은 반드시
  `xcrun xcresulttool get test-results tests --path <.xcresult>`로 실행 건수를 확인한다.
- 이전 실패가 남긴 `.xcresult`가 있으면 xcodebuild가 **exit 64로 즉시 종료**(아무것도 안 함) → 매 실행 전 삭제.
- `OTHER_SWIFT_FLAGS`의 `$(inherited)`는 **작은따옴표**로 넘긴다(큰따옴표면 셸이 명령 치환).
- 전역 DerivedData를 지우면 SwiftPM이 패키지를 재해석해야 하고, 그 과정의 쓰기가 샌드박스에 막혀
  exit 74로 실패한다. 기본 파생데이터 경로가 오염되면(죽은 `*.lock` 58개 등) 그 폴더를 지우고
  **명시적 `-derivedDataPath`** 로 빌드하면 통한다.
- 시뮬레이터 전 스위트 기준선(2026-09-17): **116스위트 전부 실행 / 리프 테스트 1956건 /
  통과 1950 / 실패 5 / 스킵 1**. 실패 5건은 전부 기존 기준선(ContentViewModelTests 컷 정렬 3건,
  MenuStyleConsistencyTests 소스 스캔, MainActor 타이밍 프로브) → 신규 회귀 0건.

### 2. 활성 항목 판별

- 이 파일의 미완료 항목 중 **가장 최근 항목**을 우선 확인한다.
  현재 최신: `AVD917A001` (A/V 드리프트 수정 — 구현·커밋·푸시 완료, **기기 검증 대기**).
- 항목 상태는 **"구현 완료"와 "검증 완료"를 구분**한다. 구현·빌드만 끝난 항목은 완료로 처리하지 않는다.
- 증거는 `ios/Reports/` 아래 xcresult·로그로만 인정한다. 구두 보고·추정은 사실로 쓰지 않는다.

### 3. 현재 블로커

- **대표님 기기 검증 결과를 기다리는 중**이다. 설치된 빌드(대표님 iPad)에서 133 clips 프로젝트를
  내보내 A/V 싱크가 맞는지 대표님이 육안 확인 후 알려주기로 했다.
- 결과가 들어오면 `AVD917A001`에 기록하고 잔여 항목(Δ 측정, 실자산 규모 잔차 측정)으로 넘어간다.
- **결과 없이 "완전 수정"으로 보고하지 않는다.** 재인코딩 경로도 잔차가 남는다
  (통제실험 0.059~0.788 ms/s, 실자산 규모는 미측정).

### 4. 빌드·검증 — 이 Mac의 `xcodebuild` 3중 우회 필수

시뮬레이터(회귀 확인은 시뮬레이터 우선):

```bash
cd "/Users/u_mo_c/Documents/taption studio/ios" && xcodebuild -project taption.xcodeproj -scheme "Taption" \
  -destination "platform=iOS Simulator,id=83D726FB-473D-4B1C-A8C5-0BC0CEFDA12D" \
  -skipPackagePluginValidation -skipMacroValidation \
  OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox -plugin-path /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins' \
  build
```

실기기(대표님 iPad)는 위와 동일하되 `-destination "platform=iOS,id=00008112-000964980E45401E"`.

- **사전 조건 3가지** — 하나라도 빠지면 실패한다:
  1. `defaults write com.apple.dt.Xcode IDEPackageSupportDisableManifestSandbox -bool YES`
     (되돌리기 `defaults delete com.apple.dt.Xcode IDEPackageSupportDisableManifestSandbox`)
  2. `xcodebuild -downloadComponent MetalToolchain`
  3. 위 `OTHER_SWIFT_FLAGS` 주입 (매크로 플러그인 샌드박스 우회)
- Xcode 빌드는 `ios/Scripts/build_lock.sh`로 직렬화한다(bare `mkdir` 락 금지).
- 스킴은 **`Taption`**이다. `Taption Tests`는 test action이 없다.
- Swift Testing 선택자는 **`Target/Suite`** 형식이다. 경로형(`디렉터리/파일`)으로 쓰면
  **0건 실행인데 SUCCEEDED로 나와** 오인할 수 있으므로 xcresult로 실 실행을 확인한다:
  ```bash
  xcrun xcresulttool get test-results tests --path <.xcresult>
  ```
- 시뮬레이터에는 **기존 실패 21건 기준선**이 있다(소스 스캔 테스트·타이밍 테스트, 내 변경과 무관).
  새 실패인지 기준선인지 대조 없이 "회귀"로 판정하지 않는다.

### 5. 금지 사항

- `git add -A` / `git add .` 금지 — 다른 세션 작업이 섞인다. 승인된 경로만 스테이징한다.
- 커밋·푸시·머지·브랜치 삭제·워크트리 정리는 **대표님 명시 요청 없이 실행하지 않는다**.
- TestFlight / App Store Connect 업로드는 외부 쓰기이며 별도 명시 요청이 필요하다
  (archive·export 승인만으로는 업로드 권한이 아니다).
- 과거 채팅 요약·인계 문서의 날짜 라벨을 현재 SHA·버전·빌드로 신뢰하지 않는다.
- 타 세션의 dirty 작업(Help 튜토리얼 등)을 정리·되돌리지 않는다.

---

## 신규 요청 — 실행 대기

- `HLP916T001` — 도움말 튜토리얼 개편의 **미디어 캡처 캠페인**이 남아 있다. 구조·콘텐츠·UI·테스트는 완료.
  남은 범위: `ios/Scripts/capture_help_tutorial.sh --all-immediate` 로 15개 launch-reproducible 단계의
  실제 UI 스크린샷과 예시 영상을 캡처해 스테이징에 생성하고, 검수 후 `Assets.xcassets`의
  `help_tutorial_NN_*` imageset과 `HelpTutorialClips.bundle`로 승격한다.
  나머지 13단계는 강제 상태 seam이 없어 follow-up으로 남기며 **placeholder로 대체하지 않는다**.
  - **진행(2026-09-17)**: **클립 15/15 실제 생성 완료** — `ios/Reports/DEV917P3/staging/*.mp4`
    (앱을 각 단계 강제 상태로 띄워 `simctl io recordVideo`로 녹화한 실제 UI 영상).
  - **스틸 0장 — 원인 2건 확정**:
    1. **스크립트 버그(수정·커밋 `6143e1a3c`)**: `xcodebuild test`는 `TEST_RUNNER_` 접두어 환경변수만
       테스트 러너 프로세스에 전달한다. `capture_help_tutorial.sh`가 이 계약을 빠뜨려
       `HelpScreenshotCaptureUITests`가 skip → exit 0 → **15단계 전부 거짓 성공**이었다.
       기존 `capture_help_screenshots.sh`는 정상적으로 export하고 있었다.
    2. 수정 후에도 `still: FAILED (marker not reached)` — 앱 쪽 `HelpScreenshotScenarioRunner`에
       **튜토리얼 단계용 마커 seam이 없다**. 위 13단계 follow-up과 같은 갭이며, 스크립트가 아니라
       **앱 작업**이다. 스크립트는 이제 정확히 fail-closed로 실패를 보고한다.
  원인: 단계별 실제 UI 자산이 한 장도 없고, 기존 예시 영상은 터치위젯 슬라이드 1개의
  `HelpNatureBlue*.bundle` 프레임 시퀀스뿐이다. 해결안: 시나리오별 런치 플래그로 실제 에디터를
  해당 단계 상태로 진입시켜 스크린샷(마커 게이트·fail-closed)과 화면 녹화(`simctl io recordVideo`)를 생성한다.
  허용 경로: `ios/Reports/HelpTutorial/`, `ios/Taption/Assets.xcassets/HelpTutorial*`,
  `ios/Taption/Resources/HelpTutorialClips.bundle`, `ios/Scripts/lib/help_tutorial_registry.py`,
  `ios/Scripts/capture_help_tutorial.sh`. 실기기·언어·테마 일치 검증은 `test.md` 소유다.

- `RFR913A008` — **해결 완료(2026-09-16)**. 도움말 카탈로그 계약과 테스트를 대조해 topic 순서/수, slide asset prefix 및 lowercase snake case를 정비하고 생성 리소스를 재생성했다. 현재 기준은 아래 2026-09-16 점검 섹션을 따른다.
- `RFR913A009` — **해결 완료(2026-09-17 확인)**. `main` 커밋 `6e7913526 "Recover a project save that was killed mid-generation"`로
  구현돼 있었다. 9개 파일 시퀀스 저장에 대해 `<name>.assets/.save-journal` write-ahead journal을 두고,
  첫 정식 바이트 이전에 이전 세대를 복사하고 `intent.json`을 발행하며, 마지막 정식 바이트와 스피커 아바타
  설치 이후에만 `committed.json`을 발행한다. 다음 열기는 커밋 마커가 있고 manifest가 검증되면 새 세대를
  유지하고, 아니면 이전 세대를 바이트 단위로 복원한다. 이 항목은 더 이상 미완료가 아니다.

- `TMP908P001` — producer·새 자막 편집 매핑과 destination frame-map 발행은 구현 및 집중 검증을 완료했다(`ios/Reports/TMP908P001-reorder-r3.xcresult`, `TMP908P001-coordinator-r4.xcresult`, `TMP908P001-content-r5.xcresult`). 남은 범위는 전체 retained waveform/audio producer 연결, Mac 별도 복구본, 도움말 변형, kernel 양보·thermal, 실기기 검증이며 미확인 항목은 완료로 처리하지 않는다.

- `AVD917A001` — **자막입힌 영상 내보내기 A/V 싱크 드리프트 수정 (TestFlight 215 근본 원인)**.
  증상: 내보낸 파일에서 영상이 먼저, 음성이 뒤로 갈수록 밀림(앱 재생은 정상).
  원인: `NLEMultisourceCompositionBuilder.audioTimelineMapping`의 클록 스큐 정규화가 컴포지션 오디오 트랙에
  `scaleTimeRange`를 걸 때, `BurnedSubtitleVideoExportRenderer.renderViaAVAssetWriter`의 **압축 패스스루 분기**는
  압축 오디오를 그대로 통과시키고 PTS만 재기록한다. 내용(content)은 원래 속도로 재생되므로 영상과 음성 속도가 달라져
  뒤로 갈수록 싱크가 틀어진다(드리프트 = `(1 − scale)` 초당, 끝에서 최대).
  - **구현 완료(2026-09-17 01:0x KST)**: `BurnedSubtitleVideoExportRenderer.swift`만 변경.
    1. `compositionAudioHasNonUnitScale(_:)` 헬퍼 추가 — `AVCompositionTrack.segments` 각 `AVCompositionTrackSegment`의
       `timeMapping.source.duration != timeMapping.target.duration`이면 true.
    2. `renderViaAVAssetWriter` 분기 조건에 `|| audioHasNonUnitScale` 추가 → 비단위 스케일 시 AAC 재인코딩 강제.
    3. `makePlan`에서도 동일 검사 → `sourceAudioPreservationPolicy` 로그 라벨이 실제 경로와 일치.
    - 변경 허용: 렌더러 단일 파일. 빌더/detached product/runtime asset API 변경 없음(회귀 리스크 최소).
    - 시뮬레이터 빌드 `BUILD SUCCEEDED`(2026-09-16 23:59), 기기 빌드·설치 `BUILD SUCCEEDED`(2026-09-17 01:0x).
    - 커밋: `7e3d89aa3` on branch `fix/export-progress-heartbeat` (216 heartbeat 작업과 동일 브랜치—같은 파일 수정이므로
      머지 시 216 PR과 충돌 가능성 있음, 기준 브랜치 결정은 대표님 승인 대기).
    - 보고서: `ios/Reports/TestFlight215/export-av-drift-root-cause.md` (원인·통제실험 측정표·수정 적용 기록 포함).
  - **남은 항목 (대표님 검증 + 실자산 측정)** — 구현만으로 완료 처리하지 않음:
    1. **대표님 기기 검증 대기**: 설치된 빌드에서 215와 동일 프로젝트(133 clips)를 내보내 A/V 싱크가 맞는지 육안 확인.
       결과는 대표님이 알려주시면 기록.
       - **2026-09-17 블로커**: iPad 저장 공간 부족으로 기기 설치가 불가하다.
         필요 976,749,548 B / 가용 620,679,824 B(여유 64 MB + 정리가능 555 MB) → **약 356 MB 부족**.
         빌드는 성공(`Debug-iphoneos/Taption.app` 938 MB)했고 설치에서 실패한다.
         표면 오류 `IXRemoteErrorDomain 7 / CoreDeviceError 3002 "Failed to stream the app asset
         from remote device"`는 **연결·신뢰 문제가 아니라 저장 공간 부족**에서도 동일하게 나온다 → 오진 주의.
         기기 잠금은 원인이 아니다(두 기기 모두 `passcodeRequired: false`, `unlockedSinceBoot: true`).
         iPad 재부팅만으로 정리가능 555 MB가 여유로 바뀌어 해결될 수 있다.
         근거: `ios/Reports/DEV917P1/device-run-summary.md`.
    2. **실자산 재인코딩 경로 선택 확인**: export 로그의 `source_audio_preservation_policy`가 스케일된 컴포지션에서
       `reencode_edited_audio_aac`로 바뀌는지, `audio_copy=28.71 ms`(패스스루 특징)가 사라지는지 확인.
       패스스루일 때는 수십 초 걸려야 할 AAC 재인코딩이 28ms면 안 됨.
    3. **Δ 측정 필요 (원본 소스 영상 1개)**: Δ = `|mediaDur − audioTrackDuration|` 값이 아직 미측정.
       프로젝트 파일(`source_duration_ms=1269168`, `sourceMediaFrameCount=76074`, fps `60000/1001` → 1269.168초)과
       FCPXML/Waveform peaks는 모두 프레임 기반이라 트랙 duration 차이를 줄 수 없음. 대표님 Photos의 원본
       (`E92B7E37-…`, 약 21분) 1개면 트랙 duration 2개만 읽어 Δ 즉시 확정, 끝 오프셋 예측 가능.
    4. **잔차 측정 (실자산 규모)**: 재인코딩 경로도 잔차가 0이 아님 — 통제실험에서 scale 0.998→+0.059 ms/s,
       1.05→+0.788 ms/s, 0.95→+0.788 ms/s. 실제 자산의 스케일은 훨씬 작을 것으로 추정되나 그 규모에서의 잔차는
       미측정. 1250초로 외삽 시 0.07~1.0초 범위. "완전 수정"으로 보고하지 않음.
  - **검증 방법 (대표님 또는 차기 세션)**: `ios/Reports/TestFlight215/`의 스킬
    `~/.workbuddy-ai/skills/taption-export-av-drift/` (`probe2.swift`, `av_offset.py`, `make_clicks.py`)로
    클릭−플래시 오프셋 측정. 드리프트 프로파일은 `offset(T) = (T / mediaDur) × Δ` 선형 램프.
  - **AV1/WebM 경로는 영향 없음**: 이미 LPCM 디코드를 사용하므로 패스스루 버그 대상 아님.
  - **롤백 경계**: `BurnedSubtitleVideoExportRenderer.swift` 1개 파일 되돌리면 패스스루 원상복구. 다른 소유자 변경 없음.



- `TMP908H001` — 전체 통합 구현 승인: 기존 변경 보존, 편집 동기화 → 컷·자막 보존 → 반복 입력·발열 → 앱 도움말 → 통합 검증. 기존 허용 소유자에 `ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh`의 별도 후보 빌드 경로를 추가 승인했다. 기존 1.3.3 봉인본을 덮어쓰지 않는다. 타임라인은 단일 담당, Luna는 독립 콘텐츠·테스트 읽기 전용 검토. Git commit/push 및 TestFlight 업로드 제외. 원인·해결·완료 기준은 아래 통합 항목을 따른다.
  - `TMP908J001` — 대표님 전체 승인으로 검증된 컷 후보의 로컬 commit·annotated tag 생성 승인 완료. 유선 iPad 실기기 재현·로깅·개선도 승인. 기존 봉인본과 사용자 프로젝트를 보존하고, 현재 설치본 진단과 새 후보 검증은 구분한다. 앞서 제외한 push·업로드는 실행하지 않는다. 기존 태그 검증을 우회하지 않는다.

- `CUT908G002` — 별도 후보 `1.3.4`는 정확도·canonical cold 7 timing·3-slice/API/ABI 검증과 로컬 artifact 보존을 완료했다(`ios/Packages/TaptionCutAnalysisRuntime/Candidates/1.3.4/`). **앱 연결은 구현 완료**: 브랜치 `feature/cut-runtime-1.3.4`에서 shipping runtime root를 1.3.4로 교체하고(binary 25/25·distribution 4/4·profile 1/1 무결성 통과), `DependencyVersions.json` 재생성, 버전 pin 2곳 갱신까지 마쳤다. 증거 `ios/Reports/DEV917C2/cut-runtime-1.3.4-link-summary.md` — 116스위트 1956테스트 기준선과 실패 집합 동일(신규 회귀 0). 원본 봉인 파일·태그와 사용자 프로젝트를 덮어쓰지 않으며 1.3.3은 `main` 커밋으로 복원 가능하다. **실기기 검증·TestFlight·`main` 병합 승인은 남아 있다.**
- `HLP908G003` — 남은 구현: 일반 화면 이동 외 동작별 실제 UI 기록(문자 분할 커서·버튼 전후 포함), 영어·한국어 외 언어 및 blue/non-white 외 테마 기록을 추가한다. 없는 변형에 다른 동작·언어·테마 기록을 대신 사용하지 않는다. 영어·한국어 일반 화면 이동의 네이티브 기록 연결·직접 입력 정지·마지막 위치 유지·다시 보기·백그라운드 복귀 정지는 구현 및 집중 검증 완료(`ios/Reports/TMP908H001-sync-checkpoint.md`); 실제 표시·실기기·동작 줄이기 검증은 `test.md`에 남긴다. 허용: 기존 Help capture/playback 집중 UITest 소유자, Reports 도움말 자산/기존 preview, Help 콘텐츠 및 검증 문서. 원본 프로젝트는 보존한다.

- `TMP908G001` — 전체 미완료 통합 구현 승인. 기존 dirty 작업 보존, 타임라인 단일 담당, 독립 콘텐츠/테스트는 Luna 읽기 전용 검토. 편집 동기화 → 컷/자막 보존 → 반복 입력/발열 → 도움말 → 집중 테스트/직렬 빌드 순서. 원인: display-tick 문서 미리보기와 lift-only 자막 반영 및 세션 행 연결 미완료. 해결: 준비된 revision/frame 데이터를 입력 안에서 발행하고 확인 시 한 번 확정. 아래 기존 허용 소유자와 집중 테스트, Help 소유자/카탈로그/실제 미디어 자산, 기존 preview, 문서만 수정한다. Git push와 신규 TestFlight 업로드는 포함하지 않는다.
- `HLP908F009` — 자연 풍경 10초 구간과 12fps 터치·영상·플레이헤드 동기화 승인. 실제 UI 기반, 재사용 라이선스 확인, 좌우 왕복 시연/직접 입력 시 자동 정지/끝 위치 유지/재시작; 분할은 문자 이동. 기존 두 사진 전환을 실제 연속 프레임으로 대체하고 합성 설명과 실기기 실행 증거를 구분한다.

- `HLP908F008` 진행 상태: 테마 토큰·버튼 규격·원형 표시·탐색 전후·분할 범위 체험·클립 편집모드 미리보기 반영. 나머지 동작별 전후 캡처, 테마 일치 사진, 실제 분할 커서 이동 기록은 미완료. 증거: `ios/Reports/HLP908F008/status.md`; QA blocked 유지.

- `HLP908F008` — 도움말 미리보기 수정 승인: 앱 테마·색상·공통 버튼 크기/패딩/반지름을 재사용하고 터치·버튼 입력에 따른 화면 변화, 정확한 원형 터치 표시, 자막 분할 위치의 이동 가능 범위, 스페셜 버튼의 클립 편집모드 항목을 추가한다. 원인: 이전 미리보기는 임의 CSS 규격과 정적 배경 위 터치 표시만 사용하며 클립 편집모드가 누락됐다. 해결안: 실제 테마 JSON·컴포넌트 토큰을 미리보기에서 해석하고 확보된 실제 UI 상태 화면을 동작 단계에 연결한다. 실제 캡처와 설명용 표시를 구분하며 사진이 없는 결과를 실제 앱 실행으로 주장하지 않는다. 허용 경로: `ios/Reports/HLP908F007/preview/`, `ios/Reports/HLP908F008/`, `temp.md`. 앱 소스·기기·릴리스 변경은 이번 범위가 아니다.




- `HLP908F003` — 각 도움말 탭의 본문은 그림 1개와 설명 1개로 구성한다. 원인/요구: 조작 방법을 그림과 설명으로 함께 이해할 수 있어야 한다. 해결안: HLP908F001의 4개 상단 탭 및 HLP908F002의 왼쪽 탐색 메뉴를 유지하면서 그림·설명 한 쌍을 표시하는 본문 구성을 적용한다. 그림·설명의 구체적인 내용과 왼쪽 메뉴 선택에 따른 전환 단위는 구현 전에 확정하며, 현재는 요구사항만 기록하고 함께 실행 대기한다.

- `HLP908F004` — 도움말의 각 그림은 실제 앱 UI 화면을 사용하고, 터치패드 동작은 해당 화면 위에 원으로 터치 동작을 표시해 설명한다. 원인/요구: 실제 조작 화면과 도움말 그림이 일치해야 하며 터치 위치와 동작을 알아볼 수 있어야 한다. 해결안: HLP908F003의 그림·설명 구성에 실제 UI 화면을 사용하고 터치패드 안내에는 원형 터치 표시를 겹친다. 임의로 그린 대체 UI는 사용하지 않으며, 구체적인 동작별 표현은 실제 지원 동작과 대조한다. HLP908F001~003과 함께 실행 대기한다.

- `HLP908F005` — 터치패드 도움말의 그림 영역은 실제 UI 사진을 기반으로 하는 12fps 애니메이션으로 구성한다. 원인/요구: 정적인 그림만으로는 터치 동작의 시간 흐름을 설명하기 어려우므로 원형 터치 표시의 동작을 애니메이션으로 보여주려는 요청이다. 해결안: HLP908F004의 실제 UI 화면과 원형 터치 표시를 유지하고 터치패드 안내를 초당 12프레임으로 표현한다. HLP908F003의 그림 1개 영역을 해당 애니메이션으로 사용하며 설명 1개 구성은 유지한다. 다른 도움말 그림도 실제 UI 사진을 사용한다. 파일 형식과 재생 제어는 아직 확정하지 않았으며 HLP908F001~004와 함께 실행 대기한다.

- `HLP908F006` — 도움말은 앱에서 지원하는 각 언어로 제공한다. 원인/요구: 도움말의 메뉴·설명과 실제 UI 이미지의 언어가 사용자 선택 언어와 일치해야 한다. 해결안: 실행 시 현재 지원 언어 목록을 확인하고 4개 탭, 왼쪽 메뉴, 본문 설명 및 접근성 문구를 기존 번역 카탈로그로 연결한다. 실제 UI 사진과 12fps 터치패드 애니메이션에 포함된 UI 문구도 해당 언어 화면을 사용해 일치시키고, 언어별 누락·잘림·화면과 설명 불일치를 검증한다. HLP908F001~005와 함께 실행 대기한다.

## 승인된 통합 구현






- `SYN908B001` — 전체 동기화·컷 수정·TestFlight 설치 경로 증명 재개. 원인: 전체 prepared-session 발행/행 매핑이 미연결이며 컷 후보에 실제 오검출이 남고, 설치 버전만으로 배포 경로를 확정할 수 없다. 우선순위: 기존 후보의 설치 증거를 읽기 전용으로 확인, 허용된 세션/컷 소유자 검증, 승인 대기 연결부가 확정되면 전체 표시 연결. 기존 209를 이유 없이 재빌드·재업로드하지 않는다.

- `INT908A001` — 남은 전체 동기화·컷 수정·실기기 검증 계속 진행 승인. 우선순위: (1) 선택/탐색의 중복 seek와 세션 표시 연결 (2) 실제 영상 컷 오검출 및 보수적 자막 복구 (3) 집중 테스트 후 새 후보 실기기 검증. 원인: 208은 부분 구현 checkpoint이며 display-tick/lift-only 경로와 컷 runtime이 남아 있음. 해결: 기존 허용 소유자 안에서 입력 프레임/세션 revision을 단일화하고 원본을 보존해 검증. 타임라인 변경은 주 담당 한 명, 컷 근거/검증 검토는 읽기 전용 Luna 병렬 작업.
  - 추가 범위 승인 완료: `UI/Release/EditorCanvasView.swift`, `EditorCanvasView+Actions.swift`, `EditorCanvasView+TimelineContextFactory.swift`, `EditorCanvasView+TimelinePanelWidgets.swift`, `Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`, `SubtitleEditorPanelView.swift` 및 해당 집중 테스트. 바깥 화면의 선택 콜백이 클립 시작 seek를 실행한 뒤 scrub target seek를 다시 실행하며, 새 retained 자막 행의 실제 터치/접근성은 기존 SwiftUI 행에 남는다. 기존 일반·가로 화면 콜백과 행 소유자를 함께 연결한다.
  - 추가 연결부 승인 완료 (`TMP908G001`): `UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift`의 `SubtitleEditorPanelView` 생성부와 집중 테스트. 준비된 세션 행과 원본 ID/시점 매핑을 전달해 표시·터치·접근성 대상을 일치시킨다. 세션 중 편집 기능을 임의로 끄는 우회는 적용하지 않는다.

- `SYN907K001` — 첫 무음 I는 끝을 현재 프레임으로 맞추고 뒤 자막을 ripple 이동. 일반 무음 축소는 남은 구간에 새 무음을 만들고 뒤 시각 유지. 자막 캔버스 화면 이동을 클립 캔버스로 옮기고 경계/길게 누르기는 유지. 클립 내부 자막 목록은 하단 스크롤바까지 확장하고 세로 스크롤은 탐색만 수행. 모든 선택 표면은 동일 프로젝트 프레임과 클립 중앙 선택을 공유. 기존 스페셜 버튼의 간격/반지름 적용. 원인 후보: 무음 경계 고정 정책, 별도 선택 상태, 기본/수동 스크롤 경쟁. 해결: 명시적 입력 의미와 단일 탐색/스크롤 소유자, 동기적 표시 발행.
- `CLP907K005` — 좌우 기본 탐색, 왼쪽 Move 토글을 켠 경우만 순서 변경; 진입마다 꺼짐, 길게 눌러 정렬 유지. stable ID/세션 revision/프로젝트 프레임으로 전체 표시를 연결하고 변경 구간만 갱신. 원인: display-tick 클립 반영과 lift-only 자막 재구성의 서로 다른 시점. 해결: 입력 내 동일 revision 표시, confirm 한 번 문서/Undo/저장, cancel 원복, 오래된 seek 차단.
- `DUP907K002` — 기기 현재 576/백업 451개의 연속 동일 문장 분할 정황. 컷 과검출과 전체 문장 복제는 별도로 진단. 실제 영상 경계 전후 프레임과 실행된 분석 경로 확인 후 조정. 단어 시간+VAD로 단어를 단일 조각에 배정; 부족한 시간은 발화 범위 내 원문 재정렬, 불확실 시 원문 보존/검토. VAD만으로 영상 컷 확정 금지. 기존 프로젝트 보존, 확실한 분할 중복만 별도 복구본에 반영. ETA는 STT와 선택된 컷의 병렬 잔여시간을 반영하고 미상은 계산 중, 모두 완료 시만 00:00.
  - 컷 후보 허용 소유자: `ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit/GradualTransitionDetector.swift`와 `Tests/TaptionCutAnalysisKitTests/GradualTransitionDetectorTests.swift`. 실제 의심 경계 6개 중 A 구간 223은 실제 hard cut이므로 보존하고 나머지 점진 전환 후보 5개를 기존 moving-dissolve 양성/63 경계 ladder와 비교했다. 균형 조건을 강화한 1.3.4 후보는 정확도·7회 timing·API/ABI·3 slice 검증과 로컬 artifact 보존을 완료했다. shipping 1.3.3 태그·봉인 바이너리는 그대로 두며, 앱 연결과 실기기 검증은 별도 미완료다.
- `THM907K004` — 발열 상태 편집/재생 우선. 분석/프리워밍/캐시 중복을 억제하고 분석 감속/대기 후 점진 재개. OS thermal 제한을 우회하지 않음.
  - 잔여: 이미 시작된 분석/프리워밍 커널의 편집·재생 중 양보 및 정상/발열 상태 측정. passive prewarm 진입 대기 정책과 실제 kernel 중단은 별도이다.

### 변경 허용 소유자

대표님은 CLP907K005의 변경 구간 즉시 표시를 위해 공통 렌더러
`Core/Engine/Presentation/SubtitleTimelineCommittedPresentation.swift`,
`UI/Release/TimelineClipSurfaceHostView.swift`, `UI/Release/TimelineWaveformGPUScene.swift`,
`UX/Release/TimelineRenderClock.swift`, `UI/Release/TimelineViewportCanvas.swift`까지
변경 허용 범위를 확대 승인했습니다. 동일 입력의 transient revision을 전달하며
canonical setter를 매 입력에 호출하는 우회는 금지합니다.
추가 승인 완료: `UI/Release/TimelineSegmentSurfaceHostView.swift`는 현재
canonical 자막 ID/행 개수와 다른 live topology를 거부하며,
`UI/Release/SubtitleEditorScrubTranscriptSurface.swift`는 canonical 행만 재배치합니다.
단어 분할로 새 ID가 생긴 세션 표시를 같은 입력에서 적용하려면 두 소유자에도
세션 시작/종료 및 변경 구간 반영을 연결합니다. 대표님의 추가 승인으로 두 경로도
CLP907K005 변경 허용 목록에 포함합니다.

추가 승인 완료: `UI/Release/WaveformPanelView.swift`와
`UI/Release/DetailedWaveformView.swift`는 기존 Canvas 파형의 소유자입니다.
기존 파형은 canonical 시간축을 한 번에 그리므로 GPU의 클립별 source/destination
프레임 매핑만 바꾸면 두 표시 경로가 불일치합니다. 두 소유자에도 동일한 세션
매핑과 클립 구간별 그리기를 연결합니다. 두 파일을 CLP907K005 허용 목록에 포함합니다.
실제 클립 세션의 발행 경로와 전체 클립/파형 연결은 아직 미완료입니다.
클립 retained 소비자는 삭제로 줄어든 destination-total frame map을 받아 삭제된 노드를 제외하고 새 길이로 투영한다. 취소/확인·stale clock 집중 테스트 2개가 통과했다(`ios/Reports/TMP908P001-clip-domain-r2.xcresult`). 전체 producer 연결 전 나머지 소비자의 길이 변경 일치와 독립 오디오 검증이 필요하다. 원본 revision/frame domain을 유지하고 완료되지 않은 producer를 활성화하지 않는다.
파형은 기존 GPU/Canvas를 각각 재구현하지 않고, 편집 동안 동일한 retained 파형
표시가 둘을 덮는 경로로 통합합니다. producer 활성화 전 다음을 완료해야 합니다.
- 세션 진입 시 canonical 파형 revision·FPS·peak grid·VAD를 고정하고 경로 준비를
  끝냅니다. 이후 이동 입력은 경로를 만들지 않고 위치만 바꿉니다. source ID/cache
  revision 검증에 맞는 실제 producer의 revision 공급과 VAD/source 도메인 고정이 남았습니다.
- 기존 coordinator에서 세션 ID/단어별 topology/클립 프레임 매핑을 함께 발행합니다.
  display-tick 예약과 lift-only canonical 재구성을 제거하는 일은 아직 남았습니다.
- 새 자막 ID의 표시뿐 아니라 실제 행 탭/선택/플레이어 탐색도 같은 세션에 연결합니다.
  retained 자막 표시와 아래 canonical hit target의 행 개수가 다르면 안 됩니다.
  `ClipReorderPlan.PreviewResult`, adapter `PreviewPlan`, session topology의 원본
  ID 매핑을 실제 producer와 행 편집·탐색 입력까지 전달하는 연결이 남았습니다.
- 취소는 원본 파형을 즉시 복원하고, 확인은 최종 매핑의 파형이 준비될 때까지 유지한
  뒤 같은 cache revision으로 넘깁니다. 현재 일반 종료/확인 handoff는 연결되지 않았습니다.
- 독립 오디오 트랙이 섞인 cache를 영상 클립 이동과 함께 잘라 옮기지 않도록 source
  도메인을 확인합니다. 모든 오디오가 동일 permutation을 따르는 경우만 통합 cache를
  재사용하고, 그 외에는 source별 매핑이 필요합니다.

확인한 기존 Clip Edit 연결부는 `ios/Taption/ContentView.swift`의 세션 시작/입력 콜백, `TimelineContexts.swift`의 기존 자막 선택 콜백이며 SYN/CLP 허용 경로에 포함한다. 공통 동작은 기존 콜백을 재사용한다.
실제 영상은 대표님이 제공한 Downloads 원본에서 프레임 번호/PTS를 확인해 읽기 전용으로 검증하며 원본과 프로젝트를 수정하지 않는다. 터치 위젯 외곽은 `TimelineTrackpadView.swift`의 기존 border 소유자이다.
별도 복구본의 저장·재열기 검증 소유자는 기존 `ios/TaptionTests/Core/Project/TaptionFCPXMLProjectWriterTests.swift`이다. 원본 bundle과 기기 저장본은 읽기 전용이며 지정된 새 출력만 생성한다. 실제 복구본 생성과 writer round-trip은 아직 미완료다.

- 문서: `temp.md`, `test.md`, `docs/project_reference/CODEMAP.md`, `docs/project_reference/FEATURE_BOUNDARIES.md`, 해당 편집 동작 계약.
- SYN/CLP: `ClipReorderModeCoordinator.swift`, `ClipReorderThumbnailProvider.swift`, `ContentViewModel+NLEClipReorderMode.swift`, `NLEClipReorderModeEngineAdapter.swift`, `NLEClipEditSessionPolicy.swift`, `NLEClipEditProjectionCache.swift`, `NLESubtitleTrimSync.swift`, `NLEClipStripView.swift`, `SubtitleFrameTrack*`, `SubtitleFrameTrackGestureManager*`, `ContentViewModel+SubtitleSegmentEdit.swift`, `ContentViewModel+SubtitleDrag.swift`, `SubtitleBoundary*`, `SubtitleEditing/`, 기존 탐색 연결부 `ContentViewModel+Playback*`, `VideoTimelinePanels.swift`, `TimelineLandscapeEditingFrameControls.swift`, `TrackpadSpecialTouchAreaView.swift`와 해당 집중 테스트.
- DUP/ETA: 기존 컷 분석/자막 최종화/소스 자막 투영/단어 정렬/VAD 소유자와 `ContentViewModel+AutoCaptionMenuRun.swift`, 해당 집중 테스트. 실제 경로 확인 후 정확한 파일을 확정하며 원본 프로젝트 변경 금지.
- PLY: `SharedEditorBottomMenuViews.swift`, `GlobalKeyboardShortcutView.swift`, 재생/키보드 반복 정책 및 집중 테스트.
- PLY 터치 순서 검증: 기존 `ios/TaptionUITests/SubtitleSplitTrackpadTapUITests.swift`에 정상 0.8초 hold의 양방향 scissors 모드 전환 검사를 추가한다. 순수 정책 테스트와 UIKit/SwiftUI 실제 입력 순서를 구분한다.
- THM: `AdaptiveResourceGovernor.swift`, 기존 분석/프리워밍 리소스 호출부와 집중 테스트. 신규 패키지/외부 서비스 없음.
- UI 문자열: 해당 `Language/screens/*.json`과 로컬라이제이션 생성 결과. 소스 동결 후 새 기기 후보 버전의 네 소유자와 활성 릴리스 노트.

### 완료 게이트

집중 테스트·직렬 빌드 후 새 버전 iPad 검증. 실제 프로젝트 보존, Undo/저장/재열기와 단어/프레임 보존 확인. 작업별 240개 이상 입력에서 전체 표시 반영 최대 4.167ms/초과 0 목표; 화면 표시/디코더/정상 및 발열은 별도 판정. 구현만 완료된 항목은 여기서 삭제하고 미확인 실기기 게이트는 `test.md` 유지.

---

## 2026-09-16 13:35 작업 재개 점검 — 커밋·푸시·TestFlight 전 단계

### 점검 기준과 현재 Git 상태

- 기준 커밋: `f1f4a9659 Complete help rework and export diagnostics`.
- 현재 브랜치: `main`; `upstream/main`보다 1커밋 앞선 상태.
- 직전 커밋에 포함된 소유 범위: 도움말 전면 개편, 도움말 다국어 카탈로그, context-help 배지 제거, 자막 번인 하단 배치 수정, export PTS/thermal 계측, 50% thermal duty-cycle, first-responder 스택 오버플로 수정, MainActor 테스트 더블 수정 및 회귀 테스트.
- 현재 남아 있던 소스 변경 7개를 검토한 결과 전부 같은 도움말 제거/정리 작업의 잔여분이며, 무관한 임시 변경으로 되돌리지 않는다.

### 이번 점검에서 검토한 7개 변경 — 모두 반영 대상

1. `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/EditorThemeColorMath.swift`
   - 삭제된 context-help 배지 전용 색 토큰 3개 제거.
2. `ios/Taption/UX/Common/EditorChromePalette.swift`
   - 위 배지 전용 palette accessor 3개 제거.
3. `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift`
   - 설정 화면의 살아 있는 정보 버튼은 삭제된 배지 색이 아닌 `infoAccentColor`를 사용하도록 변경.
4. `ios/Taption/Core/Common/Help/HelpLanguage.swift`
   - 한국어 도움말을 전체 목록 동일성으로 비교하지 않고 topic ID subset으로 매핑. 부분 도움말도 한국어를 유지하며 누락 ID가 있을 때만 fail-closed로 원문을 반환.
5. `ios/Taption/UX/Release/EditorTouchWidgetPopupZOrder.swift`
   - 퇴역한 context-help 배지 레이어를 z-order 계약에서 제거하고 trackpad surface → voice panel 순서만 유지.
6. `ios/TaptionTests/UX/EditorAccentCyanSweepSourceTests.swift`
   - 삭제된 `ContextHelpPopupView.swift`와 전용 색 토큰을 찾던 소스 스캔 단정을 삭제하고 파일 부재 계약으로 변경.
7. `ios/TaptionTests/UX/TaptionStudioSoftVisualSystemTests.swift`
   - 삭제된 도움말 팝업을 공통 popup owner 목록과 스타일 검사 목록에서 제거.

### 이번 점검에서 확인된 완료 항목

- Help 회귀: 시뮬레이터 **4 suites / 40 tests / 0 failures**.
- 소유 범위 회귀: 시뮬레이터 **10 suites / 120 tests / 0 failures**.
- `build-for-testing`: `TEST BUILD SUCCEEDED`.
- `git diff --check`: 통과.
- `RFR913A008`의 기존 도움말 기대치 불일치(주제 수/순서, asset prefix, 대소문자)는 카탈로그 계약에 맞춰 수정·재생성 완료. 해당 항목은 더 이상 미완료로 보지 않는다.
- 이전에 잘못 사용된 경로형 Swift Testing selector는 0건 실행을 성공으로 오인할 수 있어 폐기한다. 이후 suite 이름(`Target/Suite`)으로만 실행한다.

### 실제로 남은 작업 — 완료로 오인하지 말 것

#### A. 도움말 실기기·콘텐츠 검증

- `HLP908G003`: 일반 화면 이동 외 동작별 실제 UI 기록(문자 분할 커서·버튼 전후), 영어·한국어 외 지원 언어, blue/non-white 외 테마 기록을 추가하고 각 화면의 언어·테마·동작 일치를 실기기에서 확인한다.
- `HLP908F008` / `HLP908F009`: 자연 풍경 10초 구간과 12fps 터치·영상·플레이헤드 동기화, 실제 분할 커서 이동, 양방향 scissors 전환, 직접 입력 시 자동 정지, 끝 위치 유지 및 다시 보기/백그라운드 복귀를 실제 UI에서 확인한다. 설명용 절차적 미니어처와 실제 캡처를 혼동하지 않는다.
- 미확인 게이트: Reduce Motion, 표시 언어 전환, 실제 이미지 캡처 품질, VoiceOver/accessibility label·hint·focus order.

#### B. 편집 세션과 waveform/audio producer 연결

- `TMP908P001` / `TMP908G001` / `CLP907K005` / `SYN907K001`: retained waveform/audio producer의 실제 session ID, canonical revision, FPS, peak grid, VAD, source ID 및 destination frame-map 발행을 완성한다.
- display-tick 예약과 lift-only canonical 재구성을 제거하고, 새 자막 ID의 표시뿐 아니라 행 탭·선택·플레이어 탐색까지 동일 session topology와 stable ID로 연결한다.
- 취소 즉시 원본 복원, 확인 시 최종 매핑 유지, 독립 오디오 source별 permutation 검증, 저장·재열기 및 Undo round-trip을 실기기/실제 프로젝트로 확인한다.
- 전체 producer 연결과 실제 편집 세션 연결은 아직 미완료이며, 현재 통과한 집중 테스트만으로 완료 처리하지 않는다.

#### C. 프로젝트 저장 원자성

- `RFR913A009`: 프로세스 강제종료 중 FCPXML/sidecar 다중 파일 세대가 부분 혼합되지 않도록 복구 journal 또는 세대 저장/reader 계약을 설계·구현하고 kill/reopen round-trip으로 검증한다.

#### D. 컷 분석 후보의 앱 연결

- `CUT908G002`: 1.3.4 후보의 정확도·canonical cold-7 timing·API/ABI·3-slice 검증과 로컬 artifact 보존은 완료됐고, **앱 연결도 완료**했다(브랜치 `feature/cut-runtime-1.3.4`, 116스위트 1956테스트 기준선 동일·신규 회귀 0). 기존 1.3.3 봉인본은 `main` 커밋으로 보존된다.
- 후보 runtime 실기기 검증, 사용자 프로젝트 보존 확인, 새 후보의 TestFlight 검증, `main` 병합 승인이 남아 있다. 실기기는 iPad 저장 공간 약 356MB 부족과 기기 `unavailable`로 이번 런에서 수행하지 못했다.

#### E. 반복 입력·발열·성능

- `THM907K004`: 분석/프리워밍 kernel의 편집·재생 중 양보와 정상/발열 상태 측정, passive prewarm 진입 대기 및 실제 중단 정책 검증이 남아 있다.
- export thermal duty-cycle 변경은 구현 및 시뮬레이터 집중 테스트까지 완료했지만, 장시간 4K 실제 출력의 wall-clock 개선·A/V span delta·thermal log는 실기기에서 별도 확인해야 한다.

#### F. 이번 릴리스 운영 게이트

- 마지막 성공적으로 배포된 빌드는 **00.02.12 (214)**이며, 이번 릴리스 후보는 중복을 피하기 위해 **00.02.13 (215)**로 절단했다.
- 이번 후보의 version agreement와 release-note contract는 통과했고, candidate-cut 커밋 후 `main` push를 수행한다.
- push 이후 build 215 archive → app-store export → App Store Connect API/altool 업로드 → processing/VALID 확인 → Internal TestFlight group 연동을 수행한다.
- App Store Connect release: version 00.02.13/build 215 **업로드 완료(2026-09-16 19:12 KST)**. 대표님이 제공한 Issuer ID로 `altool` 인증(`--list-apps` 성공) 후 `IPA_PATH=ios/Reports/TestFlight215/Export/Taption.ipa`로 업로드, 로그 `ios/Reports/TestFlight215/upload.log`. Delivery UUID `7847f3a7-1813-4772-81a2-763d123d1af6`, Apple ID `6797375445`. processing은 **VALID** 확인 완료. Internal 그룹(`bd60bcb3-e583-4915-b605-6b1deb16712b`)은 `hasAccessToAllBuilds: true`로 자동 포함되며 명시적 POST는 422 `ENTITY_UNPROCESSABLE`로 거부됨(정상 동작). 215이 그룹 목록 1위로 조회됨.
- App Store Connect REST API 인증 시 `xcrun altool --generate-jwt` 토큰은 401 `NOT_AUTHORIZED`로 거부된다. ES256 JWT를 직접 서명하되 서명은 **DER가 아니라 raw 64-byte `r||s`**로 변환해야 한다(`openssl dgst -sha256 -sign` 후 DER 파싱). 미래 업로드 시 이 방식을 재사용한다.
- 남은 릴리스 게이트: TestFlight 클라이언트 실제 설치 확인과 실기기 동작 검증은 `test.md` 소유이며 아직 수행하지 않았다.

### 정리 원칙

- 구현이 완료된 항목은 Git 커밋과 회귀 테스트 결과로만 완료 처리한다.
- 실기기·실제 미디어·TestFlight processing/install 증거가 필요한 항목은 이 파일에서 삭제하지 않고 `test.md` 또는 release evidence에 남긴다.
- `.workbuddy-ai/`는 프로젝트 작업 메타데이터이므로 삭제하지 않는다. Git working tree를 클린하게 만들 때는 ignore 처리한다.
