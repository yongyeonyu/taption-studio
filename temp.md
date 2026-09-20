# temp.md — 미완료 구현 큐

`temp.md`에는 승인된 미완료 구현과 다음 검증 단계만 간단히 유지합니다. 상세 측정·기기·TestFlight 증거는 `test.md`와 `ios/Reports/`가 소유합니다. 통과한 검증을 미완료로 되풀이하지 않습니다.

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

먼저 `.agents/skills/taption-resume-work/`를 읽고 `temp.md`, `test.md`, `handoff.md`, 활성
릴리스 노트와 `ios/Reports/`의 최신 증거로 상태를 복구해. 우선순위는 다음과 같아:

1) `TFL920A001`: 후보 233은 App Store Connect에서 `VALID`/`INTERNAL_ONLY`이고 Internal 그룹에
   배정됐지만, iPad의 동일 빌드 앱은 `builtByDeveloper=true`, `containerAccessible=true`다.
   TestFlight 화면의 `열기`만으로 설치 출처를 PASS 처리하지 마. App Store Connect 테스터 행은
   여전히 221이다. 로컬 프로젝트 데이터 손실 가능성이 있으므로 앱 제거 전 대표님 확인을 받고,
   데이터 보존 가능한 TestFlight 설치 경로를 확정해.
2) `BGR920A001`: `test.md`의 후보 233 MOV fixture 간헐 `-11819`, WebM/AV1 정지,
   제품 서명 백그라운드 GPU·잠금·강제종료/재실행·프로젝트 잠금, Photos 결과·스타일을 검증해.
3) `AVS920D001`: 44.1kHz Reader 정지를 분류하고 실제 iPad 프로젝트의 Photos/다른 재생기
   출력에서 시작·삭제 경계·종료 직전의 음성·영상 콘텐츠 싱크를 대조해.
4) 결과를 정확한 후보 SHA·기기·빌드와 묶어 `test.md`와 `ios/Reports/`에 기록해. 미실행·실패는
   PASS로 바꾸지 말고, Xcode 작업은 `ios/Scripts/build_lock.sh`로 직렬화해.
```

---

## 2. 미완료 구현 큐

### `PLY921A001` — 자동 자막 실행 중 재생 완전 보장 (Fix 2, 구현 완료·빌드 검증 차단)

- **원인(확정)**: 재생 컨트롤은 실행 중 비활성화되지 않는다(`BackgroundAnalysisInteractionGate`는 `.playback` 건너뜀 `AdaptiveResourceGovernor.swift:172`, play 버튼은 `isVideoLoaded`만 게이트). 진짜 원인은 **컷 분석 단계의 clip split 커밋이 재생 중 AVPlayer를 재생성**하는 것. `completeProgressiveClipAnalysisEditBatch`(reason `clip_analysis_batch_completed`) → `finalizeNLEClipSplitMedia` → 멀티클립/트림 등 실제 프로젝트는 `scheduleNLEMultisourcePlayerRebuild`로 player 재할당+seek → 새 플레이어 일시정지 시작 → 재생 끊김.
- **구현 완료(Fix 2, main 미커밋)**: `finalizeNLEClipSplitMedia`에서 reason==clip_analysis_batch_completed + `isPlaying||playbackController.isPlaying`이면 media rebuild와 interim seek를 **지연**(`pendingCutAnalysisPlayerRebuild` 저장), 타임라인/undo/persistence는 그대로 커밋. flush 지점: `setPlaybackActive(false)`(재생 정지 시), 결합 실행 정상 종료·중단 시(`flushPendingCutAnalysisPlayerRebuild`). flush 시 재생 중이면 `startsPlaybackWhenReady:true`로 재생 이어감. 변경 파일: `ContentViewModel.swift`(pending 상태), `ContentViewModel+NLEClipSplitMedia.swift`(지연+flush), `ContentViewModel+Playback.swift`(pause flush), `ContentViewModel+AutoCaptionMenuRun.swift`(run 종료·중단 flush). 다른 split 호출자·UI/UX 불변.
- **차단·남은 검증**: 빌드는 `AEN921B001`과 동일한 swift-collections SPM 블로커로 막힘. 빌드 통과 후: (a) 집중 테스트 신규 — 재생 중 컷 분석 배치 split 커밋 후 `isPlaying` 유지, pause/run 종료 시 지연 rebuild 적용 확인(`ContentViewModelTests`에 신규 케이스), (b) iPad에서 재생 중 자동자막 결합 실행 전 단계 재생 유지 실측. `ios/Reports/PLY921A001`에 기록.
- **변경 허용**: 위 4개 파일 + 신규 집중 테스트 + `ios/Reports/PLY921A001`.

### `AEN921B001` — 오디오 필터 3건 실기기 빌드·검증 게이트 (구현 완료, 검증 차단)

- **구현 완료(main, 미커밋)**: A001 원본/필터 세그먼트 제거 + A002 "음성 필터 적용" On/Off(=`selection=.enhanced` 명시 노출, 원본 파일 불변) + A003 Clear Voice 엔진 1–10 clamp 확대·스펙트럴 게이팅 도입. 변경 파일: `AudioEnhancementView.swift`, `WaveformVADRunPopupView.swift`, `EditorCanvasView.swift`, `EditorCanvasView+Popups.swift`, `ContentView.swift`, `ContentViewModel+AudioEnhancement.swift`, `AudioEnhancementEngine.swift`, 신규 `TaptionClearVoiceSpectralGate.swift`, 테스트 2건(`AudioEnhancementFeatureCoordinatorTests`, `AutoCaptionMergedMenuTests`), `Language/screens/video_analysis.json`(+생성 catalog/strings). 격리 `swiftc -typecheck`로 신규 코드 자체 에러 0 확인(남은 미해결 심볼은 전부 외부 모듈 경계 = WebRTC C브리지 등 미포함 모듈).
  - A002 저장 명명 규칙(실측·불변): `<project>.assets/AudioEnhancement/<sourceDigest>/{manifest.json, derivative.g<세대>.m4a(ALAC)}`. `selection=.enhanced`가 STT·번인 익스포트 양쪽에 파생본 공급, 원본 canonical 미디어는 미변형 → 원본/필터음 공존.
  - A003: legacy `(0...3)` 3곳→`(1...10)`, 크래시 유발 배열 fallback `[...][level]`을 연속식으로 교체, WebRTC APM enum(0–3)은 유지하고 1–10을 native 모드 매핑 + `wetMix=level/10` 블렌드로 표현. 스펙트럴 게이트=Hann STFT(hop=sr/100, COLA overlap-add), 서브밴드 최소추종 노이즈플로어 + soft gate(게인 하한 -12dB), 300–3400Hz 음성대역 강조 ≤+3dB, 시간 스무딩. `engine.version` v1→`v2-spectral`로 캐시 무효화.
- **차단(빌드 블로커)**: `/tmp/sg-dd` DerivedData의 SPM 의존성 `apple/swift-collections`(`InternalCollectionsUtilities/LifetimeOverride.swift`·`Span+Extras.swift`)가 Xcode 27 Swift6 툴체인과 비호환 — `@_lifetime`/`~Escapable`가 실험적 기능 미활성으로 컴파일 실패. 이 타깃이 앱 타깃보다 먼저 빌드돼 전체 빌드가 여기서 멈춘다. **변경 파일 15개 중 swift-collections를 건드린 것 없음**(pre-existing 툴체인/의존성 문제, `-Xfrontend -disable-sandbox` 무관).
- **남은 해결방안**: (1) `/tmp/sg-dd` 대신 정상 DerivedData(`ios/build/DerivedData`) 경로로 빌드 검토, 또는 (2) `Package.resolved`의 swift-collections를 Xcode 27 호환 태그로 pin/재해결. 툴체인/의존성 소유 영역이라 대표님 확인 후 진행. 빌드 통과 후 iPhone 14 Pro/iPad에서 (a) 세그먼트 제거, (b) 필터 On→STT·번인 익스포트 둘 다 필터음/원본 SHA 불변, (c) Off→원본 복원, (d) Clear Voice 인식률·청취 전후 비교를 `ios/Reports/AEN921*`에 기록.
- **변경 허용**: 위 나열 파일 + `ios/Reports/AEN921*`; SPM 해결은 `Package.resolved`/DerivedData 경로(승인 필요).

### `TFL920A001` — TestFlight 233 Internal 전달·iPad 설치 출처 확인

- **원인**: 후보 233은 `VALID`/`INTERNAL_ONLY`로 업로드되고 Internal 그룹에 연결됐지만, iPad에 같은 번호의 개발자 설치가 있어 TestFlight 앱의 `열기`와 기기 설치 출처가 서로 다른 증거를 보인다. App Store Connect 테스터 행도 221로 남아 있다.
- **완료**: main 문서 정리 커밋 `4ec8b93dc` 푸시, 00.02.30 (233) archive/export/upload, Internal 그룹 연결 및 API/UI readback. 아카이브와 IPA·해시, 기기 화면은 `ios/Reports/REL920D001/`에 기록한다.
- **남은 해결방안**: 기기 데이터 보존이 확인된 경로로 TestFlight 설치를 완료하고, 기기 앱의 설치 출처와 App Store Connect 테스터 행에서 233을 다시 읽는다. 앱 제거는 로컬 프로젝트 데이터를 잃을 수 있으므로 대표님 승인 전에 수행하지 않는다. 새 빌드 번호도 현재 승인 없이 올리지 않는다.
- **변경 허용**: `temp.md`, `test.md`, `handoff.md`, 활성 `docs/release_notes/RELEASE_v*.md`, 후보 버전이 필요할 때 `ios/Taption/Core/Common/AppVersion.swift`, `ios/taption.xcodeproj/project.pbxproj`, `ios/TaptionTests/TaptionTests.swift`; 검증 증거 `ios/Reports/REL920D001/` 및 `ios/Reports/BGR920A001/`. 저장소/기능 소유 계약 변경은 실제 불일치가 발견된 경우에만 해당 문서 소유자와 함께 갱신한다.

### `BGR920A001` — 자막 번인 백그라운드 렌더링·중단 복구 (구현 완료, 검증 미완료)

- **남은 검증**: 후보 233의 MOV fixture 생성 `AVFoundationErrorDomain -11819` 간헐 실패를 같은 후보에서 분류한다(단독 재실행 1/1 통과는 전체 실패를 닫지 않음). WebM/AV1 첫 `[0,300)` 렌더의 0 진척 정지를 재현·분류한다. 제품 서명으로 iPad/iPhone 백그라운드 GPU·잠금·사용자 일시정지·시스템 만료·강제종료/재실행·미지원 GPU와 다중 창 프로젝트 잠금을 확인한다. 재개된 MP4/MOV/WebM, 폰트·아바타 스타일, Photos 저장·중복 방지·재생도 확인한다.
- **상태 근거**: 상세 결과와 정확한 xcresult/log 경로는 `test.md`와 `ios/Reports/REL920D001/`, `ios/Reports/BGR920A001/`에 있다. 제품 provisioning의 Background GPU entitlement 미포함은 열린 제약이며 임시 XCTest entitlement로는 닫히지 않는다.

### `AVS920D001` — 자막 번인 A/V 콘텐츠 싱크 규명·개선 (검증 미완료)

- **남은 검증**: 44.1kHz 입력에서 보고된 video Reader 타임아웃이 후보 233 이후에도 재현되는지 분류한다. 실제 `[42107,43237)` 삭제 프로젝트를 새 후보로 전체 출력하고 시작·702.485초 연결부·종료 직전의 음성 파형과 영상 내용을 Photos, Files, QuickTime 및 가능한 독립 재생기에서 대조한다. 저장된 자막 스타일도 iPad 미리보기 기준 폭과 시각 비교한다.
- **현재 해석**: 콘텐츠 분석은 near-unit spectral 처리에서 약 978ppm 누적 음성 지연을 재현했고 varispeed 경로에서는 기존 XCTest 오차 기준 안으로 줄었다. 디코더 내부 원인은 확정되지 않았으며 PTS·duration 일치만으로 콘텐츠 싱크 완료를 판정하지 않는다.
- **상태 근거**: 최신 후보 233 AVS selector 5/5 통과와 이전 44.1kHz timeout은 `test.md` 및 `ios/Reports/AVS920D001/`, `ios/Reports/REL920D001/`에 있다.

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
