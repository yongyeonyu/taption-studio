# temp.md — 미완료 구현 큐

`temp.md`에는 **소스 구현이 남은 항목만** 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

이어가기 절차(상태 복구 → 증거 확인 → 다음 미검증 지점)는 **`.agents/skills/taption-resume-work/`** 가 소유합니다. 이 파일에 프로토콜을 중복 기재하지 않습니다.

---

## 0. 병렬 세션 조정

세션 간 소유권·블로커는 **`handoff.md`** 가 소유합니다. 이 워크트리는 여러 세션이 공유하므로:

- 편집 전 `git status --short --branch`로 타 세션의 동시 편집을 확인한다.
- **자기 소유 경로만 편집**하고, 소유 경로는 `handoff.md` §2에 신고한다.
- 커밋·스테이징은 소유자별로 분리한다(`git add -A` 금지).
- **커밋 전 `git branch --show-current`로 브랜치를 확인한다.** 공유 워크트리에서는 다른 세션이
  브랜치를 바꿔둔 채일 수 있고, 그러면 내 커밋이 남의 토픽 브랜치로 들어간다(2026-09-17 실제 발생).

### 빌드가 남의 미완성 파일 때문에 막힐 때

소스를 건드리지 않고 **빌드 그래프에서만** 제외한다:

```bash
EXCLUDED_SOURCE_FILE_NAMES='BrokenFileA.swift BrokenFileB.swift'
```

- 파일명 기준이라 고유하면 안전하다. 커밋 전에는 반드시 제외를 풀고 한 번 더 빌드한다.
- **`-skip-testing:<Target>`은 우회가 되지 않는다.** 실행만 거르고 그 타깃은 여전히 빌드된다
  (`Taption.xcscheme` TestAction에 `TaptionTests`+`TaptionUITests`가 둘 다 `skipped="NO"`).
- 소유자에게는 **정확한 `path:line:col` + 기전 + 최소 처방**을 `handoff.md`로 넘긴다. 모호한 보고는 멈춘다.

---

## 1. 다음 채팅용 후속 프롬프트

아래를 새 채팅에 그대로 붙여넣으면 이어서 진행할 수 있습니다.

```text
Taption 작업을 이어서 진행해줘. 리포지토리는
/Users/u_mo_c/Documents/taption studio, 리모트는 upstream
(https://github.com/yongyeonyu/taption-studio.git), 작업 브랜치는 main이야.

먼저 .agents/skills/taption-resume-work/ 를 읽고 그 절차대로 현재 사실을 복구해줘.
temp.md(미완료 구현 큐)와 handoff.md(세션 소유권·블로커), test.md(실기기 검증 게이트)를
확인하고, ios/Reports/ 의 최신 증거로 어디까지 검증됐는지 확인해.

우선순위는 이 순서야:

1) HLP917S003 잔여 — 캡처 파이프라인이 슬라이드마다 12프레임을 내도록 고쳐줘.
   `HelpScreenshotCaptureUITests.writeStagedOutputs`가 현재 단일 PNG만 낸다.
   계약: `HelpNatureBlue[KO].bundle/Slides/<slideID>/frame-000.jpg … frame-011.jpg`
   (12장, 12fps, `frame-%03d.jpg`). `<slideID>` 매핑은 `tutorialScenarios`(28단계)를 따른다.
   소유 경로와 상세는 temp.md §2에 있어.
   (2026-09-19 실측: 두 번들 루트에 `frame-000…119.jpg` 120장뿐, `Slides/` 디렉터리 0개.)

2) HLP908G003 — 영어·한국어 외 언어, blue/non-white 외 테마, 실제 iPad 표시와
   동작별 기록을 `test.md`의 물리 기기 게이트와 분리해 정리해줘. 시뮬레이터 캡처
   성공을 물리 기기 PASS로 보고하지 마.
   번역 현황은 temp.md §2 표를 최신 실측으로 다시 읽어라(아래 표는 2026-09-19 갱신).

빌드는 이 Mac에서 4중 우회가 필요해:
  -derivedDataPath /tmp/DD917 (빠뜨리면 샌드박스에 막혀 EXIT=65인데 error: 0건이 된다)
  + defaults write com.apple.dt.Xcode IDEPackageSupportDisableManifestSandbox -bool YES
  + OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox -plugin-path
    /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins'
  빌드는 ios/Scripts/build_lock.sh로 직렬화해. 전체 명령은 .agents/skills/taption-resume-work/ 참고.

커밋·푸시는 내가 명시적으로 요청할 때만 해. 작업이 끝나면 결과와 증거 경로를 보고해줘.
```

---

## 2. 미완료 구현 큐

### `DVC920A001` — main 커밋·푸시 후 iPad 설치 (실행 승인)

- **현황/원인**: 232 이후 진단 로그와 59.94fps 테스트 fixture 수정이 미커밋이고, 큐·검증 기록은 이전 상태다. iPad focused 검사는 통과했으나 WebM/AV1 검사는 첫 구간 `[0,300)`에서 진행 없이 멈춰 완료 증거가 아니다.
- **해결방안**: 현재 허용 범위만 고정하고 00.02.30 (233) 후보를 만든 뒤 버전 검증, main 커밋·푸시, 정확한 후보의 iPad 설치·버전 readback을 한다. WebM/AV1 정지와 제품 entitlement 기반 백그라운드 동작은 미완료로 보존한다.
- **변경 범위**: BGR runtime 및 focused XCTest, 버전 소유 파일 4종, `temp.md`, `test.md`; 검증 증거는 기존 `ios/Reports/REL920D001/`에 둔다.

### `BGR920A001` — 자막 번인 백그라운드 렌더링·중단 복구 (실행 승인)

- **현재 원인**: 기존에는 번인 출력 작업·진행률이 편집기 `ContentViewModel`에 묶여 있어 화면 종료·모델 해제가 export를 취소했다. 입력 composition도 살아 있는 메모리 객체라 재실행 기록으로 쓸 수 없었다. 소유 코드는 `ContentViewModel+ExportVideo.swift`, `ContentViewModel+Playback.swift`, `ContentViewModel.swift`, `BurnedSubtitleVideoExportRenderer.swift`다.
- **해결방안**: 앱 전역 coordinator/job store에 시작 시점의 편집 매핑과 로컬 입력 복사본을 저장한다. 10초 안팎의 유리수 프레임 구간을 원자적으로 게시하고, 저장된 구간 이후부터 재개한다. 전체 타임라인 오디오는 한 번 연속 처리한 뒤 형식별로 최종 조립한다.
- **확정 동작**: 앱 전체 단일 작업, 대기열 없음; 대상 프로젝트만 편집 잠금; 앱 재실행 시 사용자가 직접 멈춘 작업은 정지 유지하고 불명확한 OS 만료는 이어하기 요청; 완료 결과는 Photos 자동 저장 또는 앱 보관 및 알림. 자막 없는 영상 내보내기는 제외.
- **변경 허용**: `docs/project_reference/CODEMAP.md`, `FEATURE_BOUNDARIES.md`, 이 항목, `handoff.md`의 `[MGR]` 소유 행/새 MGR 항목, `test.md`의 BGR 게이트; `ios/Taption/Core/Release/Export/BackgroundBurnedExportJobStore.swift`(신규), `BurnedSubtitleVideoExportRenderer.swift`, `SubtitleVideoExportRenderer.swift`, `ios/Taption/Core/Common/Models/SubtitleStyleSettings.swift`, `ios/Taption/Core/Release/Media/AV1WebMExportCoordinator.swift`, `ios/Taption/UI/Release/Features/BackgroundBurnedExport/`(신규), `ContentViewModel+BackgroundBurnedExport.swift`(신규), `ContentViewModel+ExportVideo.swift`, `ContentViewModel+Playback.swift`, `ContentViewModel.swift`, `ios/Taption/Core/Common/Utilities/SpeakerAvatarLibrary.swift`, `ios/Taption/Core/Common/Utilities/SpeakerAvatarPackStore.swift`(job-scoped imported-pack raster lookup), `ios/Taption/ContentView.swift`, `ios/Taption/TaptionApp.swift`, `ios/Taption/Info.plist`, `ios/Taption/Taption.entitlements`, 현지화 원본 및 생성 산출물, focused XCTest 파일, `ios/Reports/BGR920A001/` 증거.
- **현재 구현**: store/coordinator와 화면 제어, 대상 프로젝트 잠금, OS 실행 권한 분기, 구간별 저장·재개, 연속 오디오, 형식별 조립, 결과 전달 경로를 연결했다. 출력 코덱·프로파일·해상도·색 정보·비트 깊이·비트레이트·성능 모드와 오디오 포맷을 시작 시점에 고정하며, `.ttf/.otf` 폰트와 가져온 아바타 파일을 작업 리소스로 보존한다. MP4/MOV 구간 포맷 서명은 첫 완료 구간과 일치하지 않으면 저장을 거부한다. 빈 compressed Reader sample은 제외하고 timing 배열이 없는 단일 CFR frame은 원본 PTS와 정확한 FPS duration으로 복원한다. iPad의 `/var`·`/private/var` 경로 별칭도 존재하는 상위 폴더 기준으로 정규화한다.
- **최근 실행 결과(후속 변경 전)**: 2026-09-20 iPad Pro 12.9-inch 6세대/iOS 27.0에서 focused XCTest **20 실행 / 20 통과 / 0 실패 / 0 건너뜀**(JobStore 17, Coordinator 2, Runtime 1). `[0,300)` 저장 후 `[300,360)`부터 재개해 MP4 360프레임과 48 kHz 오디오 펄스 12개를 1프레임+1샘플 이내로 확인했다. `ios/Reports/BGR920A001/BGR920A001-ipad-current-final.xcresult`.
- **후속 후보 검증(2026-09-20):** iOS generic app build 성공, `TaptionTests` focused target build-for-testing 성공, `HardwareVideoEncoderTimingTests` Mac 실행 **1/1 통과**. 첫 테스트 컴파일에서 Runtime XCTest의 경로 확장자와 없는 frame-count helper 오류 2건을 수정한 뒤 다시 빌드했다. app XCTest 실행과 실제 iPad 출력은 아직 pending이다. iPad에는 `00.02.28 (231)`이 설치되어 있고 `00.02.29 (232)` 후보는 아직 설치되지 않았다. 현재 Mac 여유 공간은 17GiB다.
- **남은 일**: 후속 XCTest 실기기 실행, 재개 후 실제 폰트·아바타 스타일 비교, 제품 entitlement가 포함된 백그라운드·화면 잠금·강제 종료·재실행 및 GPU 미지원 분기 검증이 남았다. 이번 기기 XCTest는 임시 entitlement의 전경 렌더 증거이며 백그라운드 GPU 실행 증거가 아니다.
- **완료 조건**: 저장 완료 구간만 재사용, 중단 없는 결과와 다회 재개 결과의 프레임·자막·A/V 정확성 동일; 강제 종료/사용자 일시정지/시스템 만료 상태 우선순위, MP4·MOV·WebM, Photos 실패·중복 저장 검증; iPad/iPhone 백그라운드·잠금·프로젝트 전환·재실행 및 Photos 시각 확인. AVS920D001 Reader 정지는 별도 회귀 게이트로 둔다.

### `AVS920D001` — 자막 번인 A/V 콘텐츠 싱크 규명·개선 (실행 승인)

- **현상**: 60000/1001 소스에서 [42107,43237) 1130프레임 삭제 후 출력 음성 지연. 원본 76074, 출력 74944프레임, 연결 시각 702.485117초.
- **원인 분석**: 실제 출력과 기본 spectral 오디오 처리 재현에서 같은 PCM 지연(약 978ppm, 종료 근처 1.219초)을 측정했다. PTS 재작성은 효과가 없고, near-unit scaled edit의 resampling은 지연을 제거했다. 디코더 내부 구현 원인까지 확정한 것은 아니다.
- **해결방안**: 기존 0.2% clock normalization 범위에 varispeed를 적용하고 큰 배속 편집의 spectral 처리는 유지한다. timeDomain 후보는 합성 XCTest 오차 변화폭 17.583ms로 기준 16.683ms를 초과해 채택하지 않았다. 실제 iPad 프로젝트8개 음성 구간은 -1.0~+0.125ms로 개선됐다. 231전체 회귀는13실행/12통과/1실패(44.1kHz Reader타임아웃)이며 Photos재생 관찰이 남아 완료로 처리하지 않는다.
- **변경 허용**: 번인 renderer 및 ExportVideo 로그, VideoOutputKit 인코더/진단과 해당 테스트, NLE composition의 재현 관련 테스트, AVS 전용 Scripts/테스트 fixture, 이 항목 및 test.md의 관련 판정, ios/Reports/AVS920D001. 실기기 후보 시 버전 소유자 4종.
- **완료 조건**: 정확한 출력 프레임, 이벤트 오차 ≤ 1프레임+1샘플, 고의 오류 검출, 수정 전후 XCTest, 실제 프로젝트 Photos 확인. 증거 없는 항목은 미완료 유지.

- **AVS919P001 통합**: 기존 timescale/LPCM 수정은 보존했다. 1/600초 절대 PTS 반올림만으로 누적 수초 지연을 설명할 수 없으므로 근본 원인 확정 표현을 철회한다. 콘텐츠 비교로 효과를 구분한 뒤 유지 여부를 판정한다.

### `HLP917S003` — 도움말 12프레임 실제 UI 애니메이션 (재생 엔진 완료 / 캡처 미생산)

- **구현 완료(`5e7b66572` + `6fd1fc6f8` + `2af61f24c`)**: `HelpRecordedEditorPlaybackPolicy`를
  슬라이드 제네릭·프레임 수 무관으로 재작성(`bundleURL`/`availableFrameCount`/`frame(at:frameCount:)`/
  `clampedFrame(_:frameCount:)`/`matches`). `HelpRecordedEditorReplayView`의 위치 dot·드래그·슬라이더·
  Home/End·틱 루프·`seek`을 프레임 수 인식형으로 교체(하드코딩 119/120 제거).
  `HelpTopicDetailView` 재생 게이트를 `Self.helpRecordedEditorDirectory(...)`로 범용화.
- **남은 구현(소스)** — 실제 12프레임 캡처 자산 생산. `[S1]` 캡처 파이프라인
  `HelpScreenshotCaptureUITests.swift:writeStagedOutputs`(190~220행)가 단일 `<imageName>.png`만 내므로
  출력을 다음 계약으로 바꿔야 한다:
  `HelpNatureBlue[KO].bundle/Slides/<slideID>/frame-000.jpg … frame-011.jpg`(12장, 12fps, `frame-%03d.jpg`).
  `<slideID>` ↔ step id 매핑은 `HelpScreenshotScenarioRegistry.tutorialScenarios`(28단계)를 따른다.
  - 실측(2026-09-19 재확인): `HelpNatureBlue.bundle` / `HelpNatureBlueKO.bundle` 루트에
    `frame-000…119.jpg` **240장(번들당 120장, 터치위젯 레거시)**뿐,
    `Slides/<slideID>/` 디렉터리 **0개**. `bundleURL`은 `slideID == "help-touch-widget-slide-1"`만
    루트를 반환 → 실제 재생되는 실UI 클립은 1건뿐, 나머지는 드로잉 폴백. **요구사항 미충족.**
  - white-mode/비-blue 팔레트는 `bundleURL`이 `nil` 반환(캡처 없음) → 만들 필요 없음.
- **남은 구현(테스트)** — `HelpScreenViewTests` 신규 2건 실패. 진단은 `handoff.md` MGR-025:
  `:38`은 기대치 오류(제품 정상), `HelpContent.swift:192`는 제품 결함(비한국어가 영어 번들로 접힘).
- 실기기·언어·테마 일치 검증은 `test.md`.

### `HLP908G003` — 도움말: 영어·한국어 외 언어, blue/non-white 외 테마, 동작별 실제 UI 기록

- 남은 구현:
  1. 일반 화면 이동 외 **동작별 실제 UI 기록**(문자 분할 커서·버튼 전후 포함) — HLP916T001의
     14개 immediate 시나리오는 캡처했지만, `19-trackpad-gestures` 등 PARTIAL 시나리오와
     14개 후속 단계의 실제 동작 기록은 아직 남아 있다.
  2. **영어·한국어 외 언어 및 blue/non-white 외 테마 기록.**
  3. **앱 내 원형 터치 표시**(구 `HLP908F004` 잔여): 실제 UI 화면 위에 원으로 터치 동작을 표시하는
     오버레이가 **앱에 없다**(`Taption/UI/Release/Components/Help/*`에 circle/ellipse 렌더링 없음.
     HTML 프리뷰에만 존재). 실제 UI 사진 사용 자체는 구현되어 있다.
- **도움말 번역 카탈로그 현황(2026-09-19 재실측)** — 파이프라인은 9개 언어를 지원하나 카피가 없다:

  | 파일 | eng | kor | jpn/spa/fra/deu/por/hin/zho |
  |---|---|---|---|
  | `Language/screens/help.json` | 417/417 | **413/417** | 16/417 |
  | `Language/screens/help_tutorial.json` | 201/201 | **0/201** | 0/201 |

  → 튜토리얼 한국어 201건 + 나머지 7개 언어는 **작성·검수 필요**(`$taption-localize-ui`).
  AGENTS.md: 유료 한국어 공개 릴리스는 런타임 번역이 아닌 **작성·검수된 한국어 카피**를 요구한다.
  - 동작 참고: `N/A`는 그대로 출고되지 않는다. 앱이 즉시 영어로 폴백하고 **온디바이스 Apple
    Translation** 결과를 카탈로그 서명으로 캐시한다(`ios/Scripts/build_localization.py` 문서).
    즉 **기능 결함은 아니지만**, 위 AGENTS.md 정책상 한국어 출시에는 작성 카피가 필요하다.
  - 저작 원본은 `Language/screens/*.json`(루트). `ios/Taption/Resources/LanguageCatalog.json`은
    `build_localization.py write` 산출물이므로 직접 편집하지 마. 편집 후
    `verify_language_policy_parity.py`(2026-09-19 기준 PASS)를 다시 돌려라.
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
- 두 항목 모두 **실제 완료 범위는 차기 세션 실측 필요** — 아직 검증하지 못했다.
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
- **현재 문서 기준(2026-09-19):** 튜토리얼 미디어(`HelpTutorialClips.bundle`,
  `Assets.xcassets/HelpTutorial*`)는 **대표님 요청으로 삭제된 상태**다(커밋 `02e48c3aa`,
  이로써 크래시 A도 소멸). 남은 도움말 리소스는 `HelpNatureBlue.bundle` /
  `HelpNatureBlueKO.bundle`뿐이며 루트 `frame-000…119.jpg` 240장만 있고 `Slides/`는 없다.

### 완료 게이트

집중 테스트·직렬 빌드 후 새 버전 iPad 검증. 실제 프로젝트 보존, Undo/저장/재열기와 단어/프레임 보존 확인.
작업별 240개 이상 입력에서 전체 표시 반영 최대 4.167ms/초과 0 목표; 화면 표시/디코더/정상 및 발열은 별도 판정.
**구현만 완료된 항목은 여기서 삭제하고 미확인 실기기 게이트는 `test.md`로 옮긴다.**

---

## 4. 처리 이력 — 이번 정리에서 삭제·이동한 항목과 근거

대표님 지시(2026-09-17 21:5x)로 미완료 큐를 실측 대조해 정리했다. 근거는 전부 리포지토리 실측이다.

| 항목 | 판정 | 근거 |
|---|---|---|
| `HLP916T001` 구현 파트 | **완료 처리 → 캡처 승격 잔여 유지** | 캡처 파이프라인 수정이 `9351e846d`·`49f8a4270`에 반영되었고, 14개 immediate 단계의 PNG/MP4 생성은 `ios/Reports/HelpTutorial/`에서 확인된다. 앱 리소스 승격은 아직 하지 않았으므로 해당 잔여만 유지 |
| `HLP917S003` 검증 블로커 | **해소** | "`HelpScreenView.swift` 빌드 브레이크로 컴파일 검증 보류" → `6fd1fc6f8` + `2af61f24c`로 해소. `full-r2`가 **제외 설정 없이** 컴파일 오류 0건 |
| `HLP917S003` MGR 락 대기 | **해소** | `EXCLUDED_SOURCE_FILE_NAMES`에서 `HelpScreenViewTests.swift` 제거 완료(현재 정상 컴파일) |
| 이어가기 프로토콜(구 §1) | **삭제** | `.agents/skills/taption-resume-work/`가 동일 절차를 소유. 중복 기재 제거 |
| 구 §4 처리 이력 | **대체** | 이전 정리 이력은 Git에 있음(`git log -- temp.md`). 이번 정리 기록으로 교체 |
| 낡은 기준값 블록 | **삭제** | "HEAD `3f1891a7c`" 등 과거 기준선은 현재 사실이 아님. 기준값은 항상 명령으로 다시 읽는다 |
| `[S4]` 무음 삭제 폴백 테스트 | **완료** | `9a07705cf`. `ContentViewModelTests.deleteSilenceSegmentResolvesByFrameIntervalWhenTheRowIdentityChanged` 추가. 음성 대조군(폴백 무력화)에서 **예측한 3개 단정만** 실패하고 나머지 628개는 통과 → 테스트에 이빨이 있고 기존 12건은 폴백을 못 덮는다는 것이 동시에 증명됨 |

### 2026-09-19 정리 (대표님 지시: 개발문서 업데이트 + 완료 항목 제거)

| 항목 | 판정 | 근거 |
|---|---|---|
| `HLP916T001`(에셋 승격 잔여) | **삭제 — 승격 대상 소멸** | 승격 목적지였던 `ios/Taption/Resources/HelpTutorialClips.bundle`과 `Assets.xcassets/HelpTutorial*`가 **모두 없음**. 대표님 요청으로 튜토리얼 미디어를 삭제했기 때문(커밋 `02e48c3aa`, 동시에 크래시 A도 소멸). `ios/Reports/HelpTutorial/staging/`의 PNG 14개·MP4 14개는 생성 증거로만 남는다 |
| §1 후속 프롬프트 2번(HLP916T001 승격) | **삭제** | 위와 동일. 승격 지시가 더 이상 유효하지 않아 후속 채팅 프롬프트를 3개 → 2개로 축소 |
| `HLP917S003` 실측 문구 | **갱신** | 2026-09-19 재실측: 번들 2개 루트에 `frame-000…119.jpg` **240장**, `Slides/` 0개(요구사항 미충족 유지) |
| `HLP908G003` 번역 표 | **갱신** | 2026-09-19 재실측: `help.json` 417건 중 kor 413(종전 표기 340/336은 낡은 수치), `help_tutorial.json` 201건 중 kor 0 |
| §3 현재 문서 기준 | **갱신** | 튜토리얼 미디어 삭제 상태 반영 |

#### 2026-09-19 완료 처리된 구현 (이 큐에 없던 항목 — 증거만 남긴다)

| 항목 | 커밋 | 증거 |
|---|---|---|
| 크래시 B — 프로젝트 열 때 앱 종료(SIGSEGV, 116~127프레임 스택 소진) | `26dc2bb1b` | `GlobalKeyboardShortcutView.swift`에 `override var next: UIResponder? { window ?? super.next }`. 시뮬 342/18 통과, 기기 3회 재실행 생존, 신규 `.ips` 0건. 리포트 `ios/Reports/CrashB-2026-09-19-project-open.md` |
| iCloud 로그 내보내기 실패 시 로컬 공유 시트 폴백 | `37d2b30d4` | `TaptionDiagnosticsLogDeliveryError` 신설 + `diagnosticsLogPackageShareItem` 배선(공유 시트 인프라는 기존에 있었으나 미사용). `ContentViewModelTests` 629 통과. 리포트 `ios/Reports/Crash-2026-09-19-export-and-icloud.md` |

둘 다 `main`에 푸시 완료(`859d9a817..37d2b30d4`, upstream 0/0).

### 정리 원칙

- 구현이 완료된 항목은 Git 커밋과 회귀 테스트 결과로만 완료 처리한다.
- 실기기·실제 미디어·TestFlight 증거가 필요한 항목은 이 파일에서 삭제하고 `test.md`로 옮긴다.
- 삭제 사유는 위 표에 남겨 대표님이 이의를 제기할 수 있게 한다.
- `.workbuddy-ai/`는 프로젝트 작업 메타데이터이므로 삭제하지 않는다.
