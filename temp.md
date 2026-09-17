# temp.md — 미완료 구현 큐

`temp.md`에는 **소스 구현이 남은 항목만** 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

---

## 0. 병렬 세션 조정 (2026-09-17 신설)

세션 간 소유권·블로커는 **`handoff.md`** 가 소유합니다. 이 워크트리는 여러 세션이 공유하므로:

- 편집 전 `git status --short --branch`로 타 세션의 동시 편집을 확인한다.
- **자기 소유 경로만 편집**하고, 소유 경로는 `handoff.md` §2에 신고한다.
- 커밋·스테이징은 소유자별로 분리한다(`git add -A` 금지).

---

## 1. 이어가기 프로토콜 (새 채팅 진입용)

새 채팅에서 `Taption 이어서` / `새 채팅 이어서` / `이어가기 프로토콜 실행`로 시작하면 아래 순서를 따른다.
과거 채팅 요약이나 붙여넣은 인계 문서를 요구하지 않고, **리포지토리와 실측 증거에서 현재 사실을 복구**한다.

### 1. 상태 복구 — 읽기 전용

```bash
cd "/Users/u_mo_c/Documents/taption studio"
git status --short --branch                      # 브랜치·HEAD·upstream 동기화·dirty
git log --oneline -5                             # 최근 커밋
git ls-files --others --exclude-standard         # untracked
cat handoff.md                                   # 병렬 세션 소유권·블로커
```

- 리모트: `upstream` = `https://github.com/yongyeonyu/taption-studio.git`.
- **날짜가 지난 인계 라벨·버전·SHA를 현재 사실로 쓰지 않는다.** 항상 위 명령으로 다시 읽는다.
- 기준값(2026-09-17 19:0x 실측, 이후 변할 수 있음):
  **브랜치 `main`, HEAD `3f1891a7c`, `upstream/main` 동기.**
  최신 릴리스는 **00.02.17 (219)** — 업로드·processing 완료(`650a3291a`).
  `d01997fa2` 이후 23커밋이 더 쌓였다. 이전 temp.md의 "HEAD `d01997fa2`" 기준선은 **폐기**한다.

#### 기기 테스트 인프라 사실 (실측, 문서와 다를 수 있음)

- 실기기 XCUITest 스킴은 **`TaptionPhysicalUITests`**(호스트 앱 `Taption Tests.app`, `com.taption.studio.tests`).
  스킴 `Taption` = 단위+UI(호스트 `Taption.app`). `Taption Tests.xcscheme`은 `<Testables>`가 비어
  **0건 실행인데 SUCCEEDED**로 나온다(함정).
- `TaptionUITests`의 타깃 의존성은 **`Taption.app`** 이다(`project.pbxproj` PBXTargetDependency).
  따라서 `XCUIApplication()`은 `Taption.app`을 띄운다.
- **`ios/Taption/test/` 전체는 `Taption` 타깃의 membershipExceptions로 제외된다.**
  (`project.pbxproj` "Exceptions for \"Taption\" folder in \"Taption\" target")
  → 베타 디바이스 러너·Help 스크린샷 러너·마커 modifier는 **`Taption Tests` 앱에만** 존재한다.
  `Taption Tests` 앱은 `TAPTION_XCUI_EDITOR_HOST=1`에서 **크롬 없는 동일한 `ContentView()`** 를 띄운다
  (`TaptionTestsApp/TaptionTestsApp.swift:60-66`).
- `TaptionTests`는 `TEST_HOST`/`BUNDLE_LOADER`가 `Taption.app`으로 설정돼 **기기 실행 가능**.
- **기기 적대 스위트 판정기**: `ios/Scripts/lib/device_suite_manifest.py --report-dir <dir>`.
  `#filePath`·`currentDirectoryPath`·`repositoryRoot`·`sourceFile`·`Bundle.main.bundlePath`를
  읽는 파일은 기기에서 절대 통과 불가 → allowlist(88)/quarantine(1)/excluded(27)로 분리.
- **xcodebuild exit 65 = "테스트 실패"이지 "빌드 실패"가 아니다.** 판정은 반드시
  `xcrun xcresulttool get test-results tests --path <.xcresult>`로 실행 건수를 확인한다.
- 이전 실패가 남긴 `.xcresult`가 있으면 xcodebuild가 **exit 64로 즉시 종료** → 매 실행 전 삭제.
- `OTHER_SWIFT_FLAGS`의 `$(inherited)`는 **작은따옴표**로 넘긴다(큰따옴표면 셸이 명령 치환).
- 전역 DerivedData를 지우면 SwiftPM 재해석이 샌드박스에 막혀 exit 74로 실패한다. 오염 시 폴더를 지우고
  **명시적 `-derivedDataPath`** 로 빌드한다.
- Swift Testing 선택자는 **`Target/Suite`** 형식. 경로형은 **0건 실행인데 SUCCEEDED**로 나온다.

### 2. 활성 항목 판별

- 이 파일의 미완료 항목 중 **가장 최근 항목**을 우선 확인한다. 현재 최신: `HLP917S003`(도움말 12프레임 애니메이션 — 재생 엔진 완료·캡처 대기), 그다음 `HLP916T001`.
- 항목 상태는 **"구현 완료"와 "검증 완료"를 구분**한다. 구현·빌드만 끝난 항목은 완료로 처리하지 않는다.
- 증거는 `ios/Reports/` 아래 xcresult·로그로만 인정한다. 구두 보고·추정은 사실로 쓰지 않는다.

### 3. 빌드·검증 — 이 Mac의 `xcodebuild` 3중 우회 필수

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

### 4. 금지 사항

- `git add -A` / `git add .` 금지 — 다른 세션 작업이 섞인다. 승인된 경로만 스테이징한다.
- 커밋·푸시·머지·브랜치 삭제·워크트리 정리는 **대표님 명시 요청 없이 실행하지 않는다**.
- TestFlight / App Store Connect 업로드는 외부 쓰기이며 별도 명시 요청이 필요하다.
- 과거 채팅 요약·인계 문서의 날짜 라벨을 현재 SHA·버전·빌드로 신뢰하지 않는다.
- 타 세션의 dirty 작업을 정리·되돌리지 않는다.

---

## 2. 미완료 구현 큐

### `HLP916T001` — 도움말 튜토리얼 미디어 캡처 캠페인

구조·콘텐츠·UI·테스트는 완료. 남은 범위: 단계별 **실제 UI 스크린샷**과 **예시 영상**을 캡처해
스테이징에 생성하고, 검수 후 `Assets.xcassets`의 `help_tutorial_NN_*` imageset과
`HelpTutorialClips.bundle`로 승격한다. **없는 변형에 다른 동작·언어·테마 기록을 대신 쓰지 않는다.**

- **클립 15/15 생성 완료**(2026-09-17 08:3x) — `ios/Reports/DEV917P3/staging/*.mp4`.
  단, 아래 강제 상태 정정으로 **07·14·19·28은 재녹화 대상**이다.
- **스틸 0장 — 원인 3건 확정 및 조치(2026-09-17 19:0x, `[S1]`)**:
  1. **캡처가 엉뚱한 앱을 띄웠다(참 원인).** `TaptionUITests`는 `Taption.app`에 의존하지만,
     마커 씸(`HelpScreenshotScenarioRunner`)은 `Taption` 타깃에서 제외된 `ios/Taption/test/`에 있어
     `Taption Tests.app`에만 존재한다. `XCUIApplication()`은 `Taption.app`을 띄우므로
     **마커가 애초에 발행될 수 없었다.** → `HelpScreenshotCaptureUITests.launchApp`이
     `com.taption.studio.tests` + `TAPTION_XCUI_EDITOR_HOST=1`로 명시 기동하도록 수정
     (기본값이며 `HELP_SHOT_HOST_BUNDLE_ID`로 오버라이드 가능).
     근거: `TaptionTestsApp.swift:60-66`(동일 `ContentView`), `project.pbxproj` membershipExceptions.
  2. **등록부에 튜토리얼 단계가 없었다.** `HelpScreenshotScenarioRegistry.scenarios`는 feature 39장뿐이라
     `TAPTION_HELP_SHOT=help-tutorial-01-welcome`이 `unknown_image_name`으로 거부됐다.
     → `tutorialScenarios`(28단계)를 **별도 테이블**로 추가하고 `scenario(for:)`가
     feature → tutorial 순으로 찾게 했다(키 = step id, 마커 = `help.shot.ready.<step id>`).
     별도 테이블인 이유: feature 39장은 기존 테스트가 Help 카탈로그와 동일성으로 고정한다.
  3. **강제 상태 중복 3쌍.** launch-reproducible 단계 중 일부가 같은 launch env + 같은 crop이어서
     바이트 동일 PNG가 나온다(캡처 호스트의 md5 중복 가드가 정확히 차단). 정정:
     `07-scrub` +`AISS_FORCE_FINE_SCRUB_PLAYHEAD`, `14-select-and-edit` +`AISS_FORCE_SEGMENT_SELECTION_POPUP`,
     `28-finish` → multiclip, `19-trackpad-gestures` → **PARTIAL 강등**(깰 기존 씸 없음, 플레이스홀더 금지).
     → launch-reproducible 15 → **14**.
- **검증 상태(2026-09-17 19:1x)**: 구문·데이터 정합성만 검증 완료(`swiftc -parse` 3종 0 error,
  `bash -n` OK, Python 28/14, Swift↔Python step id 완전 일치).
  **컴파일 검증은 타 세션의 `HelpScreenView.swift:78,159` 빌드 브레이크로 보류 중**
  (`handoff.md` S1-004). 해소 후 위 실행 방법으로 1회 검증빌드 + 캡처를 수행한다.
- **실행 방법 (검수 후 승격)**:
  ```bash
  cd ios
  xcodebuild -project taption.xcodeproj -scheme "TaptionPhysicalUITests" \
    -destination "platform=iOS Simulator,id=83D726FB-473D-4B1C-A8C5-0BC0CEFDA12D" \
    -skipPackagePluginValidation -skipMacroValidation \
    OTHER_SWIFT_FLAGS='...' build-for-testing
  Scripts/capture_help_tutorial.sh --all-immediate
  ```
  스크립트는 `--host-bundle-id`, `--still-scheme`를 받는다. 실패는 fail-closed로 보고한다.
- 허용 경로: `ios/Reports/HelpTutorial/`, `ios/Taption/Assets.xcassets/HelpTutorial*`,
  `ios/Taption/Resources/HelpTutorialClips.bundle`, `ios/Scripts/lib/help_tutorial_registry.py`,
  `ios/Scripts/capture_help_tutorial.sh`, `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift`,
  `ios/Packages/TaptionEditorTestSupport/.../HelpScreenshotScenarioContracts.swift`,
  `ios/TaptionTests/Help/HelpScreenshotScenarioRegistryTests.swift`.
- 실기기·언어·테마 일치 검증은 `test.md` 소유다.

### `HLP917S003` — 도움말 12프레임 실제 UI 애니메이션 (재생 엔진 완료 / 캡처 미생산)

- **구현 완료(2026-09-17, `5e7b66572` + `6fd1fc6f8` + `2af61f24c`)**: 재생 엔진 측(본 세션 `[S3]` 소유).
  - `HelpRecordedEditorPlaybackPolicy` 슬라이드 제네릭·프레임 수 무관으로 재작성(`bundleURL`/`availableFrameCount`/`frame(at:frameCount:)`/`clampedFrame(_:frameCount:)`/`matches`).
  - `HelpRecordedEditorReplayView` 위치 dot·드래그·슬라이더(`0…lastFrame`)·Home/End·틱 루프·`seek`을 프레임 수 인식형으로 교체(하드코딩 119/120 제거).
  - `HelpTopicDetailView` 재생 게이트를 `Self.helpRecordedEditorDirectory(...)` 범용화(ANY 캡처 슬라이드 재생, 미캡처는 `HelpFeatureAnimationView`/`HelpTouchWidgetGestureIllustration` 폴백).
  - `HelpScreenViewTests.twelveFrameCaptureStaysInBoundsAndReversesSymmetrically` 신규 + 120프레임 테스트 `frameCount: 120` 갱신.
  - **함정 복기**: `swiftc -parse`는 교차형 `==` 타입오류를 못 잡아 `:43` `frames.prefix(12) == Array(0..<12)` 버그를 놓쳤음 → MGR-020가 실측 빌드(r10)로 발견, `2af61f24c`로 `Array(frames.prefix(12)) == …`로 해소(동 파일 `:21` 패턴과 일치).
- **남은 구현(소스, `[S1]` 소유 — 본 세션 권한 밖)**: 실제 12프레임 캡처 자산 생산.
  - 실측(2026-09-17 20:3x): `HelpNatureBlue.bundle`/`HelpNatureBlueKO.bundle` 루트에 `frame-000…frame-119.jpg` 120장(터치위젯 레거시)뿐, **`Slides/<slideID>/` 디렉터리 0개**.
  - `bundleURL`은 `slideID == "help-touch-widget-slide-1"`일 때만 루트 반환 → **실제 재생되는 실UI 클립은 1건(120프레임)뿐**. 나머지 예시 슬라이드는 `nil` → 드로잉 폴백.
  - **요구사항("각 예시 항목마다 실제 UI 화면을 12프레임으로") 미충족.** `[S1]` 캡처 파이프라인(`HelpScreenshotCaptureUITests.swift:writeStagedOutputs`, 190~220행)이 단일 `<imageName>.png` 정지화상만 내므로, 출력을 아래 계약으로 바꿔야 함:
    `HelpNatureBlue[KO].bundle/Slides/<slideID>/frame-000.jpg … frame-011.jpg`(12장, 12fps, `frame-%03d.jpg`).
    `<slideID>` ↔ tutorial step id 매핑은 `HelpScreenshotScenarioRegistry.tutorialScenarios`(28단계) 따름.
  - white-mode/비-blue 팔레트는 `bundleURL`이 `nil` 반환(캡처 없음) → 굳이 만들 필요 없음.
- **조율**: `handoff.md` S3-003(캡처 갭)·S3-004(브레이크#7 해소)·§5 B11 블로커(요청). MGR 락 런으로 브레이크#7 검증 대기(제외 목록 `EXCLUDED_SOURCE_FILE_NAMES`에서 `HelpScreenViewTests.swift` 제거 필요).
- 실기기·언어·테마 일치 검증은 `test.md`.

### `HLP908G003` — 도움말: 영어·한국어 외 언어, blue/non-white 외 테마, 동작별 실제 UI 기록

- 남은 구현:
  1. 일반 화면 이동 외 **동작별 실제 UI 기록**(문자 분할 커서·버튼 전후 포함) — `HLP916T001` 캠페인에 포함.
  2. **영어·한국어 외 언어 및 blue/non-white 외 테마 기록.**
  3. **앱 내 원형 터치 표시**(구 `HLP908F004` 잔여): 실제 UI 화면 위에 원으로 터치 동작을 표시하는
     오버레이가 **앱에 없다**(`Taption/UI/Release/Components/Help/*`에 circle/ellipse 렌더링 없음.
     HTML 프리뷰에만 존재). 실제 UI 사진 사용 자체는 구현되어 있다.
- **도움말 번역 카탈로그 현황(2026-09-17 실측)** — 파이프라인은 9개 언어를 지원하나 카피가 없다:

  | 파일 | eng | kor | jpn/spa/fra/deu/por/hin/zho |
  |---|---|---|---|
  | `Language/screens/help.json` | 340/340 | **336/340** | 16/340 |
  | `Language/screens/help_tutorial.json` | 201/201 | **0/201** | 0/201 |

  → 튜토리얼 한국어 201건 + 나머지 7개 언어는 **작성·검수 필요**(`$taption-localize-ui`).
  AGENTS.md: 유료 한국어 공개 릴리스는 런타임 번역이 아닌 **작성·검수된 한국어 카피**를 요구한다.
- 완료된 부분: 영어·한국어 일반 화면 이동의 네이티브 기록 연결, 직접 입력 정지, 마지막 위치 유지,
  다시 보기, 백그라운드 복귀 정지(`ios/Reports/TMP908H001-sync-checkpoint.md`).
- 실제 표시·실기기·동작 줄이기 검증은 `test.md`.

### `TMP908P001` — retained waveform / audio producer 통합

producer·새 자막 편집 매핑과 destination frame-map 발행은 구현 및 집중 검증을 완료했다
(`ios/Reports/TMP908P001-reorder-r3.xcresult`, `-coordinator-r4.xcresult`, `-content-r5.xcresult`).
**남은 범위(미완료)**:

- 전체 retained waveform/audio producer 연결 — 세션 진입 시 canonical 파형 revision·FPS·peak grid·VAD·
  source ID 고정, 실제 producer의 revision 공급, display-tick 예약 및 lift-only canonical 재구성 제거,
  행 탭·선택·플레이어 탐색의 동일 session topology 연결, 취소 즉시 원본 복원 / 확인 handoff,
  독립 오디오 source별 permutation 검증.
- **Mac 별도 복구본**: 실제 복구본 생성과 writer round-trip 미완료.
  소유자 `ios/TaptionTests/Core/Project/TaptionFCPXMLProjectWriterTests.swift`.
- 도움말 변형, kernel 양보·thermal, 실기기 검증.
- 미확인 항목은 완료로 처리하지 않는다.

### `SYN907K001` / `CLP907K005` — 편집 동기화·클립 순서 변경 통합

- `SYN907K001`: 첫 무음 I 끝을 현재 프레임으로 맞추고 뒤 자막 ripple 이동, 일반 무음 축소 시
  남은 구간에 새 무음 + 뒤 시각 유지, 자막 캔버스 화면 이동의 클립 캔버스 이전,
  클립 내부 자막 목록의 하단 스크롤바 확장, 모든 선택 표면의 동일 프로젝트 프레임 공유.
  (2026-09-17 `5f266fc03 fix(timeline): restore the silence-gap pan forwarder dropped in 208` 반영 확인 필요)
- `CLP907K005`: 좌우 기본 탐색 / Move 토글 순서 변경, 진입마다 꺼짐, 길게 눌러 정렬 유지,
  stable ID·세션 revision·프로젝트 프레임 기반 전체 표시 연결, 변경 구간만 갱신.
- 두 항목 모두 **실제 완료 범위는 차기 세션 실측 필요** — 이번 정리에서는 검증하지 못했다.
- 관련 통합 승인 항목(범위 문서로만 남음): `TMP908H001`, `TMP908J001`, `TMP908G001`,
  `INT908A001`, `SYN908B001`. 개별 구현 항목으로 흡수해 관리한다.

### `DUP907K002` — 연속 동일 문장 분할 / 컷 과검출

- 기기 현재 576 / 백업 451개의 연속 동일 문장 분할 정황. 컷 과검출과 전체 문장 복제는 별도 진단.
- 단어 시간+VAD로 단어를 단일 조각에 배정, 부족한 시간은 발화 범위 내 원문 재정렬, 불확실 시 원문 보존.
  **VAD만으로 영상 컷 확정 금지.** 기존 프로젝트 보존, 확실한 분할 중복만 별도 복구본에 반영.
- ETA는 STT와 선택된 컷의 병렬 잔여시간을 반영하고 미상은 계산 중, 모두 완료 시만 00:00.

### `THM907K004` — 분석 커널의 편집·재생 중 양보

- 발열 상태 편집/재생 우선, 분석/프리워밍/캐시 중복 억제, 분석 감속/대기 후 점진 재개.
  OS thermal 제한을 우회하지 않는다.
- **완료(2026-09-17, `33d392452` + 머지 `8f299b7e9`)**: 봉인된 컷 분석 runtime의
  편집·발열 양보 체크포인트(`ContentViewModel+ManualMediaAnalysis.swift` + 경계 테스트).
- **잔여**: 이미 시작된 분석/프리워밍 커널의 실제 중단, passive prewarm 진입 대기 정책,
  정상/발열 상태 측정. 소유자 `AdaptiveResourceGovernor.swift` 및 기존 분석/프리워밍 호출부.

---

## 3. 변경 허용 소유자

(기존 승인 목록 유지 — 아래는 자주 쓰는 핵심만 요약)

- **SYN/CLP**: `ClipReorderModeCoordinator.swift`, `ClipReorderThumbnailProvider.swift`,
  `ContentViewModel+NLEClipReorderMode.swift`, `NLEClipReorderModeEngineAdapter.swift`,
  `NLEClipEditSessionPolicy.swift`, `NLEClipEditProjectionCache.swift`, `NLESubtitleTrimSync.swift`,
  `NLEClipStripView.swift`, `SubtitleFrameTrack*`, `SubtitleFrameTrackGestureManager*`,
  `ContentViewModel+SubtitleSegmentEdit.swift`, `ContentViewModel+SubtitleDrag.swift`,
  `SubtitleBoundary*`, `SubtitleEditing/`, `ContentViewModel+Playback*`, `VideoTimelinePanels.swift`,
  `TimelineLandscapeEditingFrameControls.swift`, `TrackpadSpecialTouchAreaView.swift` + 집중 테스트.
  대표님 추가 승인: `SubtitleTimelineCommittedPresentation.swift`,
  `TimelineClipSurfaceHostView.swift`, `TimelineWaveformGPUScene.swift`, `TimelineRenderClock.swift`,
  `TimelineViewportCanvas.swift`, `TimelineSegmentSurfaceHostView.swift`,
  `SubtitleEditorScrubTranscriptSurface.swift`, `WaveformPanelView.swift`, `DetailedWaveformView.swift`.
- **DUP/ETA**: 기존 컷 분석/자막 최종화/소스 자막 투영/단어 정렬/VAD 소유자와
  `ContentViewModel+AutoCaptionMenuRun.swift` + 집중 테스트. 컷 후보 허용 소유자:
  `ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit/GradualTransitionDetector.swift`
  와 그 테스트.
- **THM**: `AdaptiveResourceGovernor.swift`, 기존 분석/프리워밍 리소스 호출부 + 집중 테스트.
- **UI 문자열**: 해당 `Language/screens/*.json`과 로컬라이제이션 생성 결과.
- **문서**: `temp.md`, `test.md`, `handoff.md`, `docs/project_reference/CODEMAP.md`,
  `docs/project_reference/FEATURE_BOUNDARIES.md`.

### 완료 게이트

집중 테스트·직렬 빌드 후 새 버전 iPad 검증. 실제 프로젝트 보존, Undo/저장/재열기와 단어/프레임 보존 확인.
작업별 240개 이상 입력에서 전체 표시 반영 최대 4.167ms/초과 0 목표; 화면 표시/디코더/정상 및 발열은 별도 판정.
**구현만 완료된 항목은 여기서 삭제하고 미확인 실기기 게이트는 `test.md`로 옮긴다.**

---

## 4. 처리 이력 — 이번 정리에서 삭제한 항목과 근거

대표님 지시(2026-09-17)로 미완료 큐를 실측 대조해 아래 항목을 삭제했다. 근거는 전부 리포지토리 실측이다.

| 항목 | 판정 | 근거 |
|---|---|---|
| `RFR913A008` | 완료 | 도움말 카탈로그 계약·테스트 대조 완료, 기존 점검 섹션이 이미 완료로 기록 |
| `RFR913A009` | 완료 | `6e7913526` — 9개 파일 시퀀스 저장의 write-ahead journal + `committed.json` 복구 계약 구현 |
| `CUT908G002` | **main 반영 완료** | `ec6b9b2f8 Merge feature/cut-runtime-1.3.4 into main`. 앱 연결·버전 핀까지 포함. 남은 것은 실기기 검증 → `test.md`(`CUT908E001~003`) 소유 |
| `AVD917A001` | **구현 완료** | `compositionAudioHasNonUnitScale` 이 `BurnedSubtitleVideoExportRenderer.swift:987·1027·1174`에 존재. 남은 Δ 측정·실자산 잔차 측정·기기 검증은 `test.md`로 이동 |
| `HLP908F003` | 완료 | `HelpSlide` = `imageName` + `description` + `clipName`(`HelpContent.swift:70-84`). 그림 1개+설명 1개 구성 |
| `HLP908F005` | 완료 | `HelpFeatureAnimationView.swift:39` `framesPerSecond = 12`. 12fps 애니메이션 구현 |
| `HLP908F008` | **대체됨** | `ios/Reports/HLP908F008/`의 HTML 프리뷰 산출물(비탑재). 잔여 항목은 `HLP916T001`(실제 UI 캡처) + `HLP908G003`(언어·테마)로 흡수 |
| `HLP908F009` | **대체됨** | 자연 풍경 10초 프리뷰는 도움말 전면 개편(실제 UI 네이티브 튜토리얼)로 대체. 12fps 동기화는 `HLP908F005`로 완료 |
| `HLP908F004` | 부분 완료 → 흡수 | 실제 UI 화면 사용은 완료. **원형 터치 표시만 미구현** → `HLP908G003` 잔여로 이동 |
| `HLP908F006` | 부분 완료 → 흡수 | 9개 언어 카탈로그·`HelpLanguage` 파이프라인은 완료. **카피 미작성** → `HLP908G003` 잔여로 이동 |

### 정리 원칙

- 구현이 완료된 항목은 Git 커밋과 회귀 테스트 결과로만 완료 처리한다.
- 실기기·실제 미디어·TestFlight 증거가 필요한 항목은 이 파일에서 삭제하고 `test.md`로 옮긴다.
- 삭제 사유는 위 표에 남겨 대표님이 이의를 제기할 수 있게 한다.
- `.workbuddy-ai/`는 프로젝트 작업 메타데이터이므로 삭제하지 않는다.
