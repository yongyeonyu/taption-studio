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

## 1. 미완료 구현 큐

### `IOS927A001` — iOS 27 대응

- **요청**: 현재 Taption Studio 후보를 iOS 27/Xcode 27에서 빌드·실행·배포 가능하게 유지한다.
- **원인 분석**: Xcode 27은 일부 SPM Swift 6 매니페스트와 컴파일러 기능 조합에서 `Lifetimes`, bare-slash regex, plugin sandbox 플래그가 빠지면 의존성 컴파일이 실패할 수 있다.
- **해결방안**: 패키지 소스나 `Package.resolved`를 편집하지 않고 저장소의 Xcode 27 호환 빌드·archive 스크립트를 사용해 Debug, 집중 테스트, Release archive를 검증한다.

### `REV927A002` — 다방면 코드 리뷰·수정

- **요청**: 현재 dirty 후보의 오디오 필터, VAD, 재생, 저장, 동시성, 메모리, 성능, 테스트 경계를 리뷰하고 확인된 결함을 최소 수정한다.
- **원인 분석**: 장시간 오디오 처리와 지연 실행 상태, 기존 프로젝트 호환, 스크럽 hot path가 여러 owner를 가로질러 회귀 가능성이 있다.
- **해결방안**: 변경 diff와 가까운 owner를 기준으로 정적 리뷰·집중 테스트·실기기 수치를 대조하고 재현·근거가 있는 결함만 수정한다.

### `DOC927A003` — 개발 문서 갱신·완료 목록 삭제

- **요청**: 현재 구현·검증·배포 사실에 맞춰 개발 문서를 갱신하고 완료된 큐 항목을 삭제한다.
- **원인 분석**: `temp.md`, `test.md`, release note와 Xcode 27 절차에 완료·미완료 상태가 혼재할 수 있다.
- **해결방안**: live Git/build/device/TestFlight 증거로 각 항목을 재분류하고 완료 항목만 `temp.md`에서 제거하며 열린 물리 게이트는 유지한다.

### `CLN927A004` — 불필요 파일 정리

- **요청**: 소스·사용자 데이터·릴리스/검증 증거를 보존하면서 불필요한 재생성 파일을 최대한 정리한다.
- **원인 분석**: Xcode 27 Debug/UI/성능 검증의 DerivedData와 staging 중간물이 저장공간을 점유한다.
- **해결방안**: active owner와 크기를 재확인한 뒤 현재 작업의 재생성 가능한 intermediates·staging만 삭제하고 전후 여유 공간을 기록한다.

### `GIT927A005` — main 정리·커밋·푸시

- **요청**: 검증된 배치만 명시적으로 stage해 `main`에 커밋하고 upstream으로 push한 뒤 clean 상태를 확인한다.
- **원인 분석**: 현재 `main`은 upstream과 동일한 HEAD 위에 후보 변경이 dirty 상태로 남아 있다.
- **해결방안**: 변경 경로·문서·테스트를 최종 대조하고 모든 요청 경로를 명시적으로 stage한 단일 배치 커밋을 push한다.

### `TFL927A006` — TestFlight 빌드 배포

- **요청**: 검증된 Release 후보를 archive/export/upload하고 처리 완료 후 `Internal` 그룹과 테스터 화면 노출까지 readback한다.
- **원인 분석**: archive, upload 수락, processing, Internal 그룹 연결, 테스터 노출은 각각 별도 상태다.
- **해결방안**: 저장소 release 스크립트와 빌드 락을 사용하고 App Store Connect API·브라우저에서 각 단계를 분리해 확인한다.

### `PAD927A007` — iPad TestFlight 다운로드·실행

- **요청**: Internal 배포된 새 빌드를 iPad에 다운로드하고 버전·출처·실행을 확인한다.
- **원인 분석**: 개발자 직접 설치는 TestFlight 클라이언트 설치 증거가 아니며 동일 bundle id 교체 시 로컬 앱 데이터 경계가 있다.
- **해결방안**: TestFlight 클라이언트에서 대상 빌드를 설치하고 기기 readback·실행을 별도 증거로 남긴다. 데이터 삭제가 필요한 앱 제거 단계는 수행하지 않는다.

### `VAD922U240` — 음성 필터 실행 시점·WebRTC APM 설정 단일화

- **요청**: `음성 필터 적용`은 실행 버튼이 아니라 적용 의도만 저장하고, 실제 필터 처리는 `VAD 시작` 또는 `모두 시작`을 누를 때 진행한다. VAD 상단의 중복 `노이즈 감소 (WebRTC APM)` 메뉴는 삭제하고 하단 WebRTC APM의 노이즈 감소 레벨 하나로 통합한다.
- **원인**: 상단 VAD Bool과 하단 오디오 파이프라인 WebRTC 단계가 별도로 저장·실행돼 같은 APM의 상태가 두 갈래였고, 적용 토글이 `prepareAudioEnhancementForVAD`를 직접 호출해 즉시 렌더를 시작했다.
- **해결방안**: 적용 의도와 실제 파생 오디오 활성 상태를 분리한다. 하단 WebRTC 노이즈 감소를 `0=끔`, `1~10=켜짐`으로 만들고 이 값만 VAD 전처리와 필터 파이프라인의 공통 소유자로 사용한다. 기존 프로젝트의 상단 Bool은 호환 디코딩용으로만 보존한다.
- **현재 상태**: 구현·집중 시뮬레이터 60/60·후보 239 빌드/설치는 완료했다. 실기기 UI selector는 XCTest automation mode 활성화 타임아웃으로 테스트 코드에 진입하지 못했다.
- **완료 기준**: 적용 토글만 눌렀을 때 처리가 시작되지 않고, VAD 시작·모두 시작에서만 필터가 실행된다. 상단 중복 행이 없어지고 하단 값 0/양수에 따라 WebRTC 단계와 VAD 전처리가 함께 꺼짐/켜짐을 실기기에서 확인한다.

### `VAD922P240` — iPad 음성 필터 수정 검증·240 Hz 예산 점검

- **요청**: Device Hub에 연결된 iPad에서 현재 음성 필터 수정본을 설치·실행해 실제 Photos 프로젝트의 완료·재적용·재열기·재생 연속성을 확인하고, 편집 입력의 240 Hz 동기 작업 예산(`4.167 ms`) 초과 경로를 실측한다.
- **원인 가설**: 음성 필터의 이전 종료는 장시간 파생 오디오 저장 중 메모리 누적이 원인이었고, 240 Hz 초과는 입력 콜백 안의 전체 문서 재계산·정렬·발행 또는 표시 tick의 중복 작업에서 발생할 수 있다. 두 표면은 동일 원인으로 간주하지 않고 각각 측정한다.
- **해결방안**: 현재 dirty source를 정확히 기록한 Debug 후보를 Xcode 27 호환 스크립트로 빌드·설치하고, 대표 미디어로 필터 런타임과 편집 성능 runner를 실행한다. 예산 초과가 재현되면 측정된 owner 경로만 최소 수정하고 같은 selector·기기에서 전후 결과를 비교한다.
- **현재 상태**: 후보 239 설치·readback과 성능 재측정은 완료했다. D3 스케일별 동기 입력 p95 초과는 `2/44 → 0/44`, H1/H2 p95는 `1.39 ms`다. 120 Hz 표시 세대와 실제 Photos 음성 필터 UI 확인은 OPEN이다.
- **완료 기준**: 설치 identity, 필터 완료/재적용/재열기/재생 관찰, 240 Hz p50·p95·max·횟수·stall·thermal 증거, 수정 시 집중 테스트와 동일 기기 재측정을 각각 남긴다.

### `VAD921D001` · `VAD921C001` — 실제 크래시 프로젝트의 실기기 최종 확인

- **남은 실행**: iPad 연결 복구 후 소스 동결·새 후보 버전 → 설치 → 실제 1,250.315733초 Photos 프로젝트에서 필터 On→완료→Off/재적용·재열기와 재생 연속성, peak footprint를 확인한다. OS 종료 보고서가 없어 237의 Jetsam은 아직 가설이다.
- **검증 경계**: 시뮬레이터 합성 영상 결과를 대표님 실제 프로젝트의 크래시 해결 증거로 대체하지 않는다. 완료한 구현·시뮬레이터 검사 소유자는 `ios/Reports/VAD921D001/simulator-validation/report.md`다.
- **범위 유지**: main의 기존 변경을 보존한다. 별도 요청 없이 임시 브랜치·커밋·푸시·배포를 하지 않는다.

### `TFL921A001` — TestFlight 236 iPad 설치 출처 확인

- **완료**: clean `main` 커밋 `5d4fbbd2d`를 푸시하고 `00.02.32 (236)`을 archive/export/upload했다. Delivery `ea71511b-0b4c-4267-a657-42ccac2fd2b2`는 `VALID`/`INTERNAL_ONLY`이며, API와 App Store Connect 브라우저 모두 `Internal` 그룹의 최상단 빌드를 `00.02.32 (236)` / `테스트 중`으로 표시한다.
- **남은 원인**: App Store Connect 테스터 행은 마지막 TestFlight 설치를 `00.02.30 (233)`으로 표시하고, iPad에는 현재 개발자 서명의 236이 설치돼 있다. 동일 bundle id 앱을 제거하면 로컬 프로젝트 데이터가 삭제될 수 있어 TestFlight 출처 설치로 교체하지 않았다.
- **남은 해결방안**: 앱 데이터 보존 경로를 먼저 확보하거나 데이터 삭제를 명시 승인한 뒤 iPad TestFlight에서 236을 설치하고, 테스터 행과 기기 설치 출처를 다시 읽는다.
- **증거**: `ios/Reports/ALL921A001/testflight-236-readback.md`, `asc-build-236.json`, `asc-internal-builds.json`, `asc-internal-group-testers.json`.

### `BGR920A001` — 자막 번인 백그라운드 렌더링·중단 복구 (구현 완료, 검증 미완료)

- **후보 236 확인**: iPad 집중 회귀 31/31 통과, MOV 연속 3회 재실행도 3/3 통과해 이전 fixture `AVFoundationErrorDomain -11819` 간헐 오류는 현재 후보에서 재현되지 않았다.
- **남은 검증**: WebM/AV1 첫 `[0,300)` 렌더의 0 진척 정지를 재현·분류한다. 제품 서명으로 iPad/iPhone 백그라운드 GPU·잠금·사용자 일시정지·시스템 만료·강제종료/재실행·미지원 GPU와 다중 창 프로젝트 잠금을 확인한다. 재개된 MP4/MOV/WebM, 폰트·아바타 스타일, Photos 저장·중복 방지·재생도 확인한다.
- **상태 근거**: 후보 236 결과는 `ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`, `ios/Reports/ALL921A001-mov-reliability-236-ipad.xcresult`에 있고, 기존 상세 결과는 `test.md`와 `ios/Reports/REL920D001/`, `ios/Reports/BGR920A001/`에 있다. 제품 provisioning의 Background GPU entitlement 미포함은 열린 제약이며 임시 XCTest entitlement로는 닫히지 않는다.

### `AVS920D001` — 자막 번인 A/V 콘텐츠 싱크 규명·개선 (검증 미완료)

- **남은 검증**: 44.1kHz 입력에서 보고된 video Reader 타임아웃이 후보 233 이후에도 재현되는지 분류한다. 실제 `[42107,43237)` 삭제 프로젝트를 새 후보로 전체 출력하고 시작·702.485초 연결부·종료 직전의 음성 파형과 영상 내용을 Photos, Files, QuickTime 및 가능한 독립 재생기에서 대조한다. 저장된 자막 스타일도 iPad 미리보기 기준 폭과 시각 비교한다.
- **현재 해석**: 콘텐츠 분석은 near-unit spectral 처리에서 약 978ppm 누적 음성 지연을 재현했고 varispeed 경로에서는 기존 XCTest 오차 기준 안으로 줄었다. 디코더 내부 원인은 확정되지 않았으며 PTS·duration 일치만으로 콘텐츠 싱크 완료를 판정하지 않는다.
- **상태 근거**: 후보 236 AVS selector 5/5 통과는 `ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`에 있고, 이전 44.1kHz timeout은 `test.md` 및 `ios/Reports/AVS920D001/`, `ios/Reports/REL920D001/`에 있다.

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

## 2. 변경 허용 소유자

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
