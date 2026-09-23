# temp.md — 미완료 구현 큐

`temp.md`에는 승인된 미완료 구현과 다음 검증 단계만 간단히 유지합니다. 상세 측정·기기·TestFlight 증거는 `test.md`와 `ios/Reports/`가 소유합니다. 통과한 검증을 미완료로 되풀이하지 않습니다.

이어가기 절차(상태 복구 → 증거 확인 → 다음 미검증 지점)는 **`.agents/skills/taption-resume-work/`** 가 소유합니다. 이 파일에 프로토콜을 중복 기재하지 않습니다.

---

## 1. 미완료 구현 큐

### `ALL922P002` — 승인된 전체 실행·Clear Voice 검증·배포

- **승인**: temp.md의 잔여 구현 및 시뮬레이터/Device Hub 자동 검증, Clear Voice 최소 개선, 한·영 현재 blue 테마 도움말, main 커밋·푸시·TestFlight Internal 배포와 설치 확인.
- **현재 상태**: 필터 단계·품질, 결합 406출력, Photos 42출력, 원본 오디오 export, 한·영 blue 도움말 28/28은 완료했다. 후보 `00.02.37 (241)`의 배포·설치와 아래 물리·청취 게이트는 별도 진행한다.
- **실행 순서**: 필터 정합성·실제 처리 → 내보내기·타임라인/복구 → 도움말 → 집중 회귀·후보 고정·기기 자동 검증 → 푸시·Internal readback.
- **허용 경로**: 각 기존 요청의 CODEMAP 소유자와 집중 테스트; Clear Voice의 TaptionClearVoiceSpectralGate·AudioEnhancementEngine·MediaEvidenceTests·분석 스크립트, 원본 오디오 계약의 ContentViewModel+ExportThirdParty·NLECompositionRebuild 및 관련 export 테스트. 문서/버전/현지화는 해당 변경에 한정한다. 다른 언어·테마, 직접 청취·수동 관찰은 미완료로 남긴다.
- **배포 기준**: 대표님은 2026-09-22에 품질 미달을 허용한 즉시 배포 대신 추가 비교 실험·개선 후 배포를 선택했다. 확인된 배포 차단 결함 해결 후 진행한다. 기준 미달을 임의 통과시키거나 보호 규칙을 우회하지 않는다.

### `NSF922V001` — 음성 필터 메뉴·효과 비교 검증

- **요청·승인**: 한국어/영어 20초 × 팬/저주파/키보드 × SNR +10/0dB 영상과 깨끗한 대조군을 만들고 시뮬레이터→iPad Photos/Files 경로에서 검증·문제 수정한다.
- **원인 분석**: 이전 PCM 일치 증거는 음질 향상을 입증하지 않는다. 기준 음성과 독립 비교하고 실제 메뉴 실행과 출력 provenance를 연결해야 한다.
- **남은 실행**: 406출력·Photos 42출력 수치와 시뮬레이터 Photos/Files 12/12 메뉴 실행, 원본 export 경로는 완료했다. iPad 실제 화면의 취소·재열기·재생 및 동등 음량 청취를 별도 검증한다.
- **허용 소유자**: `ios/Scripts/{build,analyze}_noise_speech_validation.py`, AudioEnhancementMediaEvidenceTests·PlaybackRouteTests·StreamingTests·EngineTests, ProjectOpenVideoLoadUITests·TaptionUITests의 필터 메뉴 테스트, ContentViewModel의 burnedSubtitleVideoExportSource, AudioEnhancementEngine·AudioEnhancementPCMFile의 WebRTC 처리, 실기기 후보 버전 4개 소유자, 이 큐와 test.md. 산출물은 `ios/Reports/NSF922V001/`와 `ios/Reports/ALL922P002/`. 배포 승인은 상위 `ALL922P002` 범위를 따른다.
- **완료 기준**: 기본 강도 5 지속 잡음 ≥3dB 감쇠·SI-SDR 악화 ≤1dB 잠정 기준. 청취와 실기기/장시간 크래시는 별도 판정.

### `PAD927A007` — iPad TestFlight 다운로드·실행

- **요청**: Internal 배포된 새 빌드를 iPad에 다운로드하고 버전·출처·실행을 확인한다.
- **원인 분석**: 개발자 직접 설치는 TestFlight 클라이언트 설치 증거가 아니며 동일 bundle id 교체 시 로컬 앱 데이터 경계가 있다.
- **해결방안**: TestFlight 클라이언트에서 대상 빌드를 설치하고 기기 readback·실행을 별도 증거로 남긴다. 데이터 삭제가 필요한 앱 제거 단계는 수행하지 않는다.
- **현재 상태**: `00.02.37 (241)`은 App Store Connect `VALID`/`INTERNAL_ONLY`, `Internal` 그룹 65개 빌드 중 노출·테스터 1명이다. iPad TestFlight 실제 화면에 241의 `설치` 버튼이 표시된다. 현재 연결 도구에는 실기기 터치 입력이 없어 대표님께 설치 버튼 탭을 요청했다. 설치 후 TestFlight 출처 readback·실행 확인이 남았다.

### `VAD922U240` — 음성 필터 실행 시점·WebRTC APM 설정 단일화

- **요청**: `음성 필터 적용`은 실행 버튼이 아니라 적용 의도만 저장하고, 실제 필터 처리는 `VAD 시작` 또는 `모두 시작`을 누를 때 진행한다. VAD 상단의 중복 `노이즈 감소 (WebRTC APM)` 메뉴는 삭제하고 하단 WebRTC APM의 노이즈 감소 레벨 하나로 통합한다.
- **원인**: 상단 VAD Bool과 하단 오디오 파이프라인 WebRTC 단계가 별도로 저장·실행돼 같은 APM의 상태가 두 갈래였고, 적용 토글이 `prepareAudioEnhancementForVAD`를 직접 호출해 즉시 렌더를 시작했다.
- **해결방안**: 적용 의도와 실제 파생 오디오 활성 상태를 분리한다. 하단 WebRTC 노이즈 감소를 `0=끔`, `1~10=켜짐`으로 만들고 이 값만 VAD 전처리와 필터 파이프라인의 공통 소유자로 사용한다. 기존 프로젝트의 상단 Bool은 호환 디코딩용으로만 보존한다.
- **현재 상태**: 구현·최종 집중 시뮬레이터 88 pass/0 fail/4 fixture skip·후보 239 빌드/개발 설치는 완료했다. 실기기 UI selector는 iPadOS의 XCTest 암호 승인 창에서 automation mode 활성화가 두 번 타임아웃되어 테스트 코드에 진입하지 못했다.
- **완료 기준**: 적용 토글만 눌렀을 때 처리가 시작되지 않고, VAD 시작·모두 시작에서만 필터가 실행된다. 상단 중복 행이 없어지고 하단 값 0/양수에 따라 WebRTC 단계와 VAD 전처리가 함께 꺼짐/켜짐을 실기기에서 확인한다.

### `VAD922P240` — iPad 음성 필터 수정 검증·240 Hz 예산 점검

- **요청**: Device Hub에 연결된 iPad에서 현재 음성 필터 수정본을 설치·실행해 실제 Photos 프로젝트의 완료·재적용·재열기·재생 연속성을 확인하고, 편집 입력의 240 Hz 동기 작업 예산(`4.167 ms`) 초과 경로를 실측한다.
- **원인 가설**: 음성 필터의 이전 종료는 장시간 파생 오디오 저장 중 메모리 누적이 원인이었고, 240 Hz 초과는 입력 콜백 안의 전체 문서 재계산·정렬·발행 또는 표시 tick의 중복 작업에서 발생할 수 있다. 두 표면은 동일 원인으로 간주하지 않고 각각 측정한다.
- **해결방안**: 현재 dirty source를 정확히 기록한 Debug 후보를 Xcode 27 호환 스크립트로 빌드·설치하고, 대표 미디어로 필터 런타임과 편집 성능 runner를 실행한다. 예산 초과가 재현되면 측정된 owner 경로만 최소 수정하고 같은 selector·기기에서 전후 결과를 비교한다.
- **현재 상태**: 후보 240의 iPad는 120 Hz 표시·30 fps 재생 관찰·드롭 0건이다. 일반 재생 현재 세션 CPU p95는 `64.2%`이며 편집 선택 유지 측정의 `129.2%`와 구분한다. D3 동기 입력 p95 초과는 `2/44 → 0/44`, H1/H2 p95는 `1.39 ms`다. 실제 Photos 필터 UI와 240 Hz 표시 실기기 게이트는 OPEN이다.
- **완료 기준**: 설치 identity, 필터 완료/재적용/재열기/재생 관찰, 240 Hz p50·p95·max·횟수·stall·thermal 증거, 수정 시 집중 테스트와 동일 기기 재측정을 각각 남긴다.

### `VAD921D001` · `VAD921C001` — 실제 크래시 프로젝트의 실기기 최종 확인

- **남은 실행**: 합성 1,250초 Photos 입력의 필터 완료와 메모리 측정은 통과했다. 대표님 원본 Photos 프로젝트는 기기에 없어 동일 입력의 On→완료→Off/재적용·재열기·재생 연속성을 아직 확인할 수 없다. OS 종료 보고서가 없어 237의 Jetsam은 여전히 가설이다.
- **검증 경계**: 시뮬레이터 합성 영상 결과를 대표님 실제 프로젝트의 크래시 해결 증거로 대체하지 않는다. 완료한 구현·시뮬레이터 검사 소유자는 `ios/Reports/VAD921D001/simulator-validation/report.md`다.
- **범위 유지**: main의 기존 변경을 보존한다. 별도 요청 없이 임시 브랜치·커밋·푸시·배포를 하지 않는다.

### `BGR920A001` — 자막 번인 백그라운드 렌더링·중단 복구 (구현 완료, 검증 미완료)

- **후보 236 확인**: iPad 집중 회귀 31/31 통과, MOV 연속 3회 재실행도 3/3 통과해 이전 fixture `AVFoundationErrorDomain -11819` 간헐 오류는 현재 후보에서 재현되지 않았다.
- **남은 검증**: WebM/Opus 0 진척 원인을 timecode scale로 좁혀 수정했고 iPad checkpoint·resume·assembly 2/2가 통과했다. 제품 서명으로 iPad/iPhone 백그라운드 GPU·잠금·시스템 만료·강제종료/재실행·미지원 GPU와 다중 창 프로젝트 잠금을 확인한다. 폰트·아바타 스타일, Photos 저장·중복 방지·재생도 확인한다.
- **상태 근거**: 후보 236 결과는 `ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`, `ios/Reports/ALL921A001-mov-reliability-236-ipad.xcresult`에 있고, 기존 상세 결과는 `test.md`와 `ios/Reports/REL920D001/`, `ios/Reports/BGR920A001/`에 있다. 제품 provisioning의 Background GPU entitlement 미포함은 열린 제약이며 임시 XCTest entitlement로는 닫히지 않는다.

### `AVS920D001` — 자막 번인 A/V 콘텐츠 싱크 규명·개선 (검증 미완료)

- **남은 검증**: 44.1kHz 입력에서 보고된 video Reader 타임아웃이 후보 233 이후에도 재현되는지 분류한다. 실제 `[42107,43237)` 삭제 프로젝트를 새 후보로 전체 출력하고 시작·702.485초 연결부·종료 직전의 음성 파형과 영상 내용을 Photos, Files, QuickTime 및 가능한 독립 재생기에서 대조한다. 저장된 자막 스타일도 iPad 미리보기 기준 폭과 시각 비교한다.
- **현재 해석**: 콘텐츠 분석은 near-unit spectral 처리에서 약 978ppm 누적 음성 지연을 재현했고 varispeed 경로에서는 기존 XCTest 오차 기준 안으로 줄었다. 디코더 내부 원인은 확정되지 않았으며 PTS·duration 일치만으로 콘텐츠 싱크 완료를 판정하지 않는다.
- **상태 근거**: 후보 236 AVS selector 5/5 통과는 `ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`에 있고, 이전 44.1kHz timeout은 `test.md` 및 `ios/Reports/AVS920D001/`, `ios/Reports/REL920D001/`에 있다.

### `HLP908G003` — 도움말: 영어·한국어 외 언어, blue/non-white 외 테마, 동작별 실제 UI 기록

- 남은 구현:
  1. 일반 화면 이동 외 **동작별 실제 UI 기록**(문자 분할 커서·버튼 전후 포함) — HLP916T001의
     14개 immediate 시나리오는 캡처했지만, `19-trackpad-gestures` 등 PARTIAL 시나리오와
     14개 후속 단계의 실제 동작 기록은 아직 남아 있다.
  2. **영어·한국어 외 언어 및 blue/non-white 외 테마 기록.**
  3. 실UI 재생의 공통 원형 터치 표시는 존재한다. 남은 것은 동작별 터치 경로·버튼 전후 상태를
     캡처 자체에 정확히 반영하는 시나리오별 검수다.
- **도움말 번역 카탈로그 현황(2026-09-22)** — 한국어 튜토리얼 201건은 작성·생성 리소스
  동기화를 완료했다. 나머지 7개 언어는 승인된 영어/온디바이스 번역 폴백을 유지한다.

  | 파일 | eng | kor | jpn/spa/fra/deu/por/hin/zho |
  |---|---|---|---|
  | `Language/screens/help.json` | 417/417 | **413/417** | 16/417 |
  | `Language/screens/help_tutorial.json` | 201/201 | **201/201** | 0/201 |

  → 한국어 공개 카피 게이트는 충족했다. 나머지 7개 언어의 authored copy 확대는 현재 승인 범위가 아니다.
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

- retained waveform/audio producer 잔여 — display-tick 예약 및 lift-only canonical 재구성 제거,
  행 탭·선택·플레이어 탐색의 동일 session topology와 확인 handoff를 실제 화면에서 확인한다.
  진입 cache/revision/source ID 고정·취소 복원·독립 오디오 permutation 집중 테스트는 r4에서 통과했다.
- **Mac 별도 복구본**: 복제 assets를 포함한 writer round-trip/복원 테스트는 integration-r2에서 통과했다.
  실제 Mac 앱에서 복구본을 여는 검증은 남아 있다. 소유자 `ios/TaptionTests/Core/Project/TaptionFCPXMLProjectWriterTests.swift`.
- 도움말 변형, kernel 양보·thermal, 실기기 검증.
- 미확인 항목은 완료로 처리하지 않는다.

2026-09-22에 Clip Edit frame map의 실제 waveform source ID/revision 전달과 세션 시작 시 timeline
revision 원자적 고정을 완료했다. 이 두 항목은 769개 집중군 통과로 닫았으며 위 producer 잔여 범위는 유지한다.

### `THM907K004` — 분석 커널의 편집·재생 중 양보

- 발열 상태 편집/재생 우선, 분석/프리워밍/캐시 중복 억제, 분석 감속/대기 후 점진 재개.
  OS thermal 제한을 우회하지 않는다.
- **완료(2026-09-17, `33d392452` + 머지 `8f299b7e9`)**: 봉인된 컷 분석 runtime의
  편집·발열 양보 체크포인트(`ContentViewModel+ManualMediaAnalysis.swift` + 경계 테스트).
- **2026-09-22 완료**: passive prewarm은 편집/interaction/serious thermal 동안 진입하지 않고,
  모델 준비 직전 신호를 재확인한다. Whisper 소형 모델 준비 호출 전후에 취소·양보 checkpoint를 추가했다.
- **잔여**: 제3자 `prepareModel` 내부에서 이미 실행 중인 단일 커널은 호출 중간 preemption을 제공하지 않는다.
  정상/발열 상태의 물리 측정과 실제 편집·재생 중 관찰은 `test.md`에 유지한다.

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

### 완료 게이트

집중 테스트·직렬 빌드 후 새 버전 iPad 검증. 실제 프로젝트 보존, Undo/저장/재열기와 단어/프레임 보존 확인.
작업별 240개 이상 입력에서 전체 표시 반영 최대 4.167ms/초과 0 목표; 화면 표시/디코더/정상 및 발열은 별도 판정.
**구현만 완료된 항목은 여기서 삭제하고 미확인 실기기 게이트는 `test.md`로 옮긴다.**

---
