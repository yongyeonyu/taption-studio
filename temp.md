# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

## 승인된 통합 구현

- `RFR908A001` — 전체 실행: 현재 편집 변경의 리팩토링·라이브러리/팩토리 적합성 검토, 다방면 리뷰 및 수정, main 통합 커밋·push, TestFlight Internal 배포와 iPad 클라이언트 다운로드, 다음 작업 프롬프트 작성. 원인: 탐색·스크롤 계산과 UI 연결이 혼재하고 미봉인 컷 후보가 앱 수정과 함께 존재한다. 해결: 기존 정책 소유자로 계산을 모으고 리뷰·집중 테스트를 먼저 통과시킨다. 별도 패키지/팩토리는 실제 재사용·생성 분기가 있을 때만 도입한다. 허용 경로는 현재 dirty 경로, 기존 ClipReorder 소유자/집중 테스트, 개발 문서 및 새 후보 버전 네 소유자이다. 미완료 컷 후보는 앱 봉인 런타임과 구분하며 전체 동기화·컷 수정 완료로 표시하지 않는다. Git과 업로드는 이번 요청으로 승인되었다.

- `INT908A001` — 남은 전체 동기화·컷 수정·실기기 검증 계속 진행 승인. 우선순위: (1) 선택/탐색의 중복 seek와 세션 표시 연결 (2) 실제 영상 컷 오검출 및 보수적 자막 복구 (3) 집중 테스트 후 새 후보 실기기 검증. 원인: 208은 부분 구현 checkpoint이며 display-tick/lift-only 경로와 컷 runtime이 남아 있음. 해결: 기존 허용 소유자 안에서 입력 프레임/세션 revision을 단일화하고 원본을 보존해 검증. 타임라인 변경은 주 담당 한 명, 컷 근거/검증 검토는 읽기 전용 Luna 병렬 작업.
  - 추가 범위 승인 완료: `UI/Release/EditorCanvasView.swift`, `EditorCanvasView+Actions.swift`, `EditorCanvasView+TimelineContextFactory.swift`, `EditorCanvasView+TimelinePanelWidgets.swift`, `Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`, `SubtitleEditorPanelView.swift` 및 해당 집중 테스트. 바깥 화면의 선택 콜백이 클립 시작 seek를 실행한 뒤 scrub target seek를 다시 실행하며, 새 retained 자막 행의 실제 터치/접근성은 기존 SwiftUI 행에 남는다. 기존 일반·가로 화면 콜백과 행 소유자를 함께 연결한다.
  - 추가 연결부 승인 대기: `UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift`의 `SubtitleEditorPanelView` 생성부가 실제 자막 행을 전달한다. 준비된 세션 행과 원본 ID/시점 매핑을 이 경로로 전달해야 표시·터치·접근성 대상을 일치시킬 수 있다. 기존 승인 목록에는 없는 파일이므로 아직 수정하지 않았다. 세션 중 편집 기능을 임의로 끄는 우회는 적용하지 않는다.

- `SYN907K001` — 첫 무음 I는 끝을 현재 프레임으로 맞추고 뒤 자막을 ripple 이동. 일반 무음 축소는 남은 구간에 새 무음을 만들고 뒤 시각 유지. 자막 캔버스 화면 이동을 클립 캔버스로 옮기고 경계/길게 누르기는 유지. 클립 내부 자막 목록은 하단 스크롤바까지 확장하고 세로 스크롤은 탐색만 수행. 모든 선택 표면은 동일 프로젝트 프레임과 클립 중앙 선택을 공유. 기존 스페셜 버튼의 간격/반지름 적용. 원인 후보: 무음 경계 고정 정책, 별도 선택 상태, 기본/수동 스크롤 경쟁. 해결: 명시적 입력 의미와 단일 탐색/스크롤 소유자, 동기적 표시 발행.
- `CLP907K005` — 좌우 기본 탐색, 왼쪽 Move 토글을 켠 경우만 순서 변경; 진입마다 꺼짐, 길게 눌러 정렬 유지. stable ID/세션 revision/프로젝트 프레임으로 전체 표시를 연결하고 변경 구간만 갱신. 원인: display-tick 클립 반영과 lift-only 자막 재구성의 서로 다른 시점. 해결: 입력 내 동일 revision 표시, confirm 한 번 문서/Undo/저장, cancel 원복, 오래된 seek 차단.
- `DUP907K002` — 기기 현재 576/백업 451개의 연속 동일 문장 분할 정황. 컷 과검출과 전체 문장 복제는 별도로 진단. 실제 영상 경계 전후 프레임과 실행된 분석 경로 확인 후 조정. 단어 시간+VAD로 단어를 단일 조각에 배정; 부족한 시간은 발화 범위 내 원문 재정렬, 불확실 시 원문 보존/검토. VAD만으로 영상 컷 확정 금지. 기존 프로젝트 보존, 확실한 분할 중복만 별도 복구본에 반영. ETA는 STT와 선택된 컷의 병렬 잔여시간을 반영하고 미상은 계산 중, 모두 완료 시만 00:00.
  - 컷 후보 허용 소유자: `ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit/GradualTransitionDetector.swift`와 `Tests/TaptionCutAnalysisKitTests/GradualTransitionDetectorTests.swift`. 실제 6개 오검출 사례와 기존 moving-dissolve 양성/63 경계 ladder를 비교한다. 현재 1.3.3 태그·봉인 바이너리는 그대로 두며, 수정 소스는 미봉인 후보이다. 재봉인 및 앱 연결 전 별도 후보 버전/태그와 정확도·7회 timing·API/ABI·3 slice 검증이 필요하다.
- `PLY907K003` — 1,312회 프레임 이동과 재생 후 잔류 반복 입력. 최초 장치는 미확정. 화면/키보드 누름 세션을 검사하고 손 뗌·취소·포커스/모드/화면 변경·재생/정지에서 반복 종료. 늦은 long-press 콜백은 종료된 누름을 재개하지 않음.
- `THM907K004` — 발열 상태 편집/재생 우선. 분석/프리워밍/캐시 중복을 억제하고 분석 감속/대기 후 점진 재개. OS thermal 제한을 우회하지 않음.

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
파형은 기존 GPU/Canvas를 각각 재구현하지 않고, 편집 동안 동일한 retained 파형
표시가 둘을 덮는 경로로 통합합니다. producer 활성화 전 다음을 완료해야 합니다.
- 세션 진입 시 canonical 파형 revision·FPS·peak grid·VAD를 고정하고 경로 준비를
  끝냅니다. 이후 이동 입력은 경로를 만들지 않고 위치만 바꿉니다. 현재 source ID와
  전체 프레임 검증만 있으므로 같은 ID의 다른 cache revision도 구분해야 합니다.
- 기존 coordinator에서 세션 ID/단어별 topology/클립 프레임 매핑을 함께 발행합니다.
  display-tick 예약과 lift-only canonical 재구성을 제거하는 일은 아직 남았습니다.
- 새 자막 ID의 표시뿐 아니라 실제 행 탭/선택/플레이어 탐색도 같은 세션에 연결합니다.
  retained 자막 표시와 아래 canonical hit target의 행 개수가 다르면 안 됩니다.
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
- THM: `AdaptiveResourceGovernor.swift`, 기존 분석/프리워밍 리소스 호출부와 집중 테스트. 신규 패키지/외부 서비스 없음.
- UI 문자열: 해당 `Language/screens/*.json`과 로컬라이제이션 생성 결과. 소스 동결 후 새 기기 후보 버전의 네 소유자와 활성 릴리스 노트.

### 완료 게이트

집중 테스트·직렬 빌드 후 새 버전 iPad 검증. 실제 프로젝트 보존, Undo/저장/재열기와 단어/프레임 보존 확인. 작업별 240개 이상 입력에서 전체 표시 반영 최대 4.167ms/초과 0 목표; 화면 표시/디코더/정상 및 발열은 별도 판정. 구현만 완료된 항목은 여기서 삭제하고 미확인 실기기 게이트는 `test.md` 유지.
