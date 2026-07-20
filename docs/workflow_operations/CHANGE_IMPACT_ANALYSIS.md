# Taption Change Impact Analysis

이 문서는 Taption의 기능 추가, 버그 수정, 리팩터링, 성능 최적화, UI 변경
전에 영향 범위와 회귀 위험을 확인하고, 구현 후 실제 영향과 검증 결과를
같은 기준으로 보고하기 위한 상세 규칙이다.

루트 `AGENTS.md`의 짧은 의무 규칙이 먼저이며, 이 문서는 실제 owner와
점검 항목을 제공한다. 현재 코드와 충돌하면 코드를 확인한 뒤
`CODEMAP.md`와 이 문서를 함께 고친다.

## 1. 적용 범위와 조사 반경

다음 변경에는 영향도 분석을 적용한다.

- Swift, Objective-C, C/C++ 제품 코드
- Xcode target, package, entitlement, build setting
- 프로젝트 저장 형식, 설정 key, autosave, backup
- 재생, 자막 타이밍, waveform, NLE timeline, export
- 키보드, focus, gesture, 화면 배치와 사용자 흐름
- codec route, background work, resource policy
- 동작에 영향을 주는 script와 release automation

문서 전용 변경도 `LOW`로 분류하지만, 관련 코드 전체 조사나 build를
요구하지 않는다.

프로젝트 전체 구조 조사는 이 문서와 `CODEMAP.md`를 만들거나 owner 책임이
바뀔 때 수행한다. 일반 작업은 다음 순서로 좁게 조사한다.

1. 사용자 용어를 `docs/project_reference/term_mapping.md`에서 확인한다.
2. `docs/project_reference/CODEMAP.md`에서 가장 가까운 owner를 찾는다.
3. `rg`로 관련 심볼의 정의와 참조를 찾는다.
4. 호출자·피호출자, 공유 상태, callback·notification·binding을 추적한다.
5. 직접 연결된 테스트, mock, fixture, device proof만 확인한다.
6. owner가 없거나 실행 경로가 여러 subsystem으로 갈라질 때만 범위를 넓힌다.

파일명이나 타입명만 보고 영향 범위를 결정하지 않는다.

## 2. 현재 Taption 구조

### App entry and root state

- `ios/Taption/TaptionApp.swift`
- `ios/Taption/ContentView.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UI/Release/ContentViewModel+*.swift`

`ContentViewModel`의 published state와 기능별 extension이 앱의 주요 상태 및
command seam이다. 변경 시 같은 state를 읽는 Pad, Phone, editor, playback,
automation 경로를 함께 확인한다.

### Media open, waveform and project load

- `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
- `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
- `ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift`
- `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`

media identity, source FPS, waveform/VAD cache, project shell, runtime attach가
연결된다. project load 성능 변경은 첫 화면 표시와 첫 편집 반응을 별도
측정한다.

### Playback and frame timing

- `ios/Taption/UX/Release/VideoPlaybackUXController.swift`
- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift`
- `ios/Taption/UI/Release/ContentViewModel+PlaybackSubtitleSync.swift`
- `ios/Taption/UX/Release/FrameClockSync.swift`
- `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
- `ios/Taption/Core/Release/Media/VideoPresentationState.swift`

seek, play/pause, loop, source FPS, frame quantization, active subtitle lookup,
playhead selection을 확인한다. `23.976/24/25/29.97/30/50/59.94/60fps` 변경은
1-frame 경계와 waveform duration/frame projection을 포함한다.

### Timeline render and interaction

- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/NLEClipStripView.swift`
- `ios/Taption/UI/Release/TimelinePanelInteractionSupport.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager*.swift`
- `ios/Taption/UX/Release/SubtitleBoundaryDragging.swift`
- `ios/Taption/UI/Release/ContentViewModelTimelineCacheSplice.swift`

render window, zoom LOD, drag preview, release-time commit, selection, snap,
cache invalidation, edge auto-scroll을 구분한다. drag tick마다 전체 document,
undo, autosave 또는 full timeline cache를 갱신하지 않는 현재 계약을
보존한다.

### Text editing and keyboard

- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
- `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`
- `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
- `ios/Taption/UX/Release/EditorInputScenePolicy.swift`
- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`

software/hardware keyboard, persistent editing, transient playback input,
explicit hide, responder transfer, zoom and popup lifecycle을 분리한다. keyboard
height나 focus state만으로 실제 입력 가능 상태를 단정하지 않는다.

### Subtitle document and commands

- `ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleMerge.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift`
- `ios/Taption/UI/Release/ContentViewModel+Autosave.swift`

split, merge, text edit, silence conversion, undo/redo, selection, autosave,
published presentation과 timeline cache를 함께 확인한다.

### Project persistence and settings

- `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
- `ios/Taption/Core/Common/Project/TaptionFCPXMLProjectWriter.swift`
- `ios/Taption/UI/Release/ContentViewModel+FCPXMLSave.swift`
- `ios/Taption/UI/Release/ContentViewModel+RecentProjectOpen.swift`
- `ios/Taption/UI/Release/ContentViewModel+Settings.swift`

현재 native project는 lightweight folder이며 FCPXML, latest SRT, one backup
SRT, metadata, project settings, waveform/VAD/analysis assets를 관리한다.
source media는 외부 경로를 참조한다. 저장 변경은 explicit Save와 autosave,
rename/duplicate/delete, manifest hash, rollback, 이전 값이 없는 기본 설정을
각각 확인한다.

### Player and burned-subtitle export parity

- `ios/Taption/Core/Export/SubtitleVideoExportRenderer.swift`
- `ios/Taption/UX/Release/SubtitleOverlayPresentationMetrics.swift`
- `ios/Taption/UI/Release/RasterizedVideoSubtitleOverlayView.swift`
- `ios/Taption/UI/Release/ContentViewModel+Export.swift`
- `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`

player와 export가 같은 text, font, scale, safe area, width, orientation,
resolution mapping을 사용하는지 확인한다. subtitle change time은 source FPS
기준의 정확한 frame boundary를 유지해야 한다.

### Codec and device policy

- `ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift`
- `ios/Taption/Core/Release/Media/WebMHEVCTranscodingService.swift`
- `ios/Taption/Core/Codecs/`
- `ios/Taption/Core/Utilities/DeviceResourceManager.swift`
- `docs/project_reference/COMPATIBLE_DEVICES.md`

codec 항목은 해당 route를 실제로 수정할 때만 적용한다. current iPad/iPhone
지원 범위, hardware capability, fallback, thermal, memory pressure와
availability를 확인한다. macOS Intel, 범용 폴더 변환, Taption Encoder의
codec matrix는 이 앱의 기본 점검 항목이 아니다.

### Test and proof surfaces

- `ios/TaptionTests/`: unit, policy, source-inspection and integration tests
- `ios/TaptionUITests/`: simulator/device UI automation
- `ios/Taption/test/`: Debug/Beta in-app device validation
- `ios/Reports/`: logs, xcresult, snapshots, archives and device evidence

unit test, generic build, simulator, connected device, runtime behavior,
archive/export, TestFlight upload/processing은 서로 대체할 수 없다.

## 3. 변경 목적 정의

구현 전에 다음을 명확히 한다.

- 해결하려는 문제
- 사용자에게 나타나는 변화
- 변경이 필요한 이유와 근거
- 완료 조건
- 변경하지 않을 영역
- 예상되는 회귀 위험

요구가 불명확하면 현재 코드와 active 문서를 확인한 뒤 가장 보수적인
해석을 사용한다. 서로 다른 결과를 만드는 선택지가 있으면 구현 전에
대표님과 정렬한다.

## 4. 직접 영향 조사

수정 예정 심볼마다 다음을 확인한다.

- 정의 위치와 모든 참조
- 직접 호출자와 피호출자
- 같은 state/document/cache를 읽고 쓰는 다른 surface
- protocol, delegate, notification, callback, binding
- task 생성, cancellation, actor/main-thread 경계
- persistence key, file URL, manifest와 rollback
- 관련 unit/UI/device test, mock과 fixture

전체 파일을 반복해서 읽지 않는다. 첫 owner 조사에서 필요한 범위를
확정하고, hard failure나 누락된 owner가 있을 때만 추가 조사한다.

## 5. 영역별 점검표

### UI, state and keyboard

- 메인 스레드에 파일 I/O, parsing, layout 전체 재계산이 추가되는가
- 한 state 변경이 root view나 전체 timeline을 불필요하게 갱신하는가
- state의 단일 owner와 published boundary가 유지되는가
- popup, zoom, app background, cancel, re-entry에서 상태가 복구되는가
- task, observer, display link, responder가 중복되거나 누수되는가
- software keyboard explicit hide와 hardware keyboard route가 보존되는가

### Playback, timing and waveform

- play, pause, stop, seek, loop와 active subtitle selection에 영향이 있는가
- source FPS와 normalized frame boundary가 유지되는가
- audio/video/subtitle timebase가 섞이지 않는가
- partial waveform, completed waveform, cache hit/miss가 같은 frame projection을 쓰는가
- 손상·누락 media와 cancelled load가 이전 project state를 남기지 않는가

### Timeline and performance

- drag/scroll/display-link tick에 O(document) 작업이 추가되는가
- preview state와 release-time document commit이 분리되는가
- cache key, invalidation trigger, memory upper bound가 명확한가
- 동일 parsing, projection, layout 또는 lookup이 반복되는가
- task fan-out, seek fan-out, whole-surface publish가 증가하는가
- 30-minute/1,000-subtitle와 low/high zoom 경로에 영향이 있는가

### Project files and settings

- source media를 project folder로 실수로 복사하지 않는가
- latest SRT와 explicit-save backup SRT 의미가 유지되는가
- autosave가 backup을 새로 만들지 않는가
- rename/duplicate/delete 실패 시 원본과 destination이 복구되는가
- manifest path/hash/size와 project settings schema가 일치하는가
- 이전 프로젝트 설정이 다음 project나 standalone FCPXML로 누수되지 않는가
- 설정 key/type 변경에 migration 또는 안전한 default가 있는가

### Export and output integrity

- player와 burned subtitle의 style, size, position, width가 일치하는가
- orientation, preferred transform, resolution, aspect fit이 유지되는가
- subtitle 전환이 정확한 frame에서 발생하는가
- progress, cancel, failure, temporary file cleanup이 유지되는가
- output collision과 overwrite 정책이 명확한가

### Codec, background and device

- 이 항목은 실제 codec/background/device route 변경에만 적용한다.
- hardware route와 supported fallback이 유지되는가
- iPad/iPhone, OS availability, memory/thermal budget 차이가 있는가
- Home/lock, cancellation, continued processing과 result durability가 유지되는가
- public-release 지원 기기 범위를 떨어뜨리지 않는가

## 6. 위험도 등급

### LOW

- 문서, 사용자 문구, 독립 상수
- 공개 interface, persistence, state/data flow 변화 없음
- 한 owner 안의 명백하고 국소적인 변경

검증은 diff/whitespace 또는 가장 작은 source test로 충분할 수 있다.

### MEDIUM

- 기존 state나 사용자 흐름 변경
- 여러 파일 또는 owner seam 수정
- file handling, settings, focused cache 또는 UI lifecycle 변경
- 일부 회귀 테스트가 필요한 변경

구현 전에 실제 실행 경로와 focused validation을 명시한다.

### HIGH

- project persistence/schema/backup/rollback
- frame/timestamp/quantization/playback synchronization
- burned subtitle output geometry/orientation
- keyboard responder와 persistent editing state machine
- concurrency, cancellation, background processing
- codec route, public interface, shared root state
- 데이터 손실, 출력 손상, crash, large-project 성능 저하 가능성

동작과 구조 변경을 가능한 한 분리하고, focused proof에서 시작해 인접
경로와 필요한 device proof로 확장한다.

## 7. 구현 전 보고

```text
[변경 영향도 분석]

- 작업 목적:
- 위험도: LOW / MEDIUM / HIGH
- 직접 수정 예정 파일:
- 간접 영향 모듈:
- 영향받는 실행 경로:
- 호환성 위험:
- 성능 위험:
- 데이터 또는 파일 손상 위험:
- 검증 계획:
- 변경하지 않을 영역:
```

LOW는 짧게 작성할 수 있다. MEDIUM/HIGH는 실제 파일과 함수·state seam을
포함한다.

## 8. 구현 원칙

- 요청 범위를 벗어난 UI, 기능, refactor를 섞지 않는다.
- 최소 동작 변경과 기존 public interface 유지를 우선한다.
- fallback은 현재 지원 계약과 증거 없이 제거하지 않는다.
- 새 abstraction은 실제 중복 또는 owner 책임 분리가 있을 때만 추가한다.
- 성능 개선은 측정 가능한 before/after 또는 최소한 hot-path count를 남긴다.
- 데이터 무결성·사용자 결과 오류를 catch 후 조용히 숨기지 않는다.
- best-effort 진단·rollback cleanup은 실패가 본 결과를 손상하지 않을 때만 허용한다.
- 기존 logging taxonomy를 사용하고 hot path에 무제한 로그를 넣지 않는다.
- unrelated dirty change를 되돌리거나 함께 고치지 않는다.

## 9. 위험도별 검증

기본 순서는 `git diff --check → smallest proving test → adjacent seam →
필요한 build/device proof`다.

| 위험도 | 기본 검증 |
| --- | --- |
| Docs-only LOW | changed-doc diff review, `git diff --check` |
| Code LOW | smallest unit/source test; compile only when needed |
| MEDIUM | focused tests for owner and direct seam; Swift compile/generic build when behavior can affect target wiring |
| HIGH | focused tests, adjacent regression path, generic build; actual hardware/UX requirement에 맞는 simulator 또는 connected-device proof |
| Release | version check, required tests, generic Release build, archive/export/upload state를 각각 기록 |

full simulator UI나 전체 기능 검증은 대표님이 요청했거나 release gate에
명시된 경우에만 실행한다. connected device가 필요한 keyboard, touch,
performance, orientation behavior는 simulator나 build만으로 PASS 처리하지
않는다.

## 10. 구현 후 보고

```text
[변경 결과]

- 실제 수정 파일:
- 핵심 변경 내용:
- 확인된 간접 영향:
- 실행한 빌드 또는 테스트:
- 검증 결과:
- 성능 영향:
- 남아 있는 위험:
- 수동 확인이 필요한 항목:
```

실행하지 못한 검증, 없는 fixture, 미연결 device, 아직 processing 중인
TestFlight 상태를 정확히 적는다.

## 11. 문서 동기화

다음 변경은 관련 active 문서를 함께 갱신한다.

- owner 또는 architecture 책임
- project format, settings schema, backup/rollback
- supported media/codec/device
- export option, subtitle timing 또는 geometry
- build, validation, release workflow
- fallback, cancellation 또는 background policy

owner가 바뀌면 `CODEMAP.md`, 검증 반경이 바뀌면 `VALIDATION.md`, 작업
운영 규칙이 바뀌면 루트 `AGENTS.md`와 이 문서를 갱신한다.

## 12. 프로젝트 내부 우선순위

Codex runtime의 system/developer instruction이 항상 우선한다. 그 아래
프로젝트 작업 판단은 다음 순서를 따른다.

1. 대표님의 현재 직접 요청
2. 프로젝트 루트 `AGENTS.md`
3. 더 가까운 하위 `AGENTS.md`
4. active architecture, workflow and validation documents
5. 현재 코드에서 확인되는 동작
6. archived documents

현재 코드와 문서가 다르면 코드를 증거로 확인한 후 active 문서를 고친다.
