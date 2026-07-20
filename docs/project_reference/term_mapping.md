# Taption 용어 매핑 사전 (Term Mapping Reference)

사용자가 자주 언급하는 UI/기능적 한국어 용어와 실제 코드상의 파일명, 클래스명, 상태 정의 간의 대응 관계를 정의합니다. 새 채팅이나 작업 분석 시 에이전트는 항상 이 사전을 기준으로 매핑을 확인합니다.

---

## 1. 에디터 및 텍스트 편집 모드

| 한국어 용어 | 실제 코드 / 파일 매핑 | 설명 |
| :--- | :--- | :--- |
| **자막 에디터 행 / 텍스트 행** | [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift) | 좌측(또는 리스트 영역)에 나열된 자막 텍스트 행 및 입력창 |
| **자막 에디터 / 자막 에디터 패널** | [SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift) | 에디터 화면 좌측에 배치된 자막 리스트 패널. 스크롤, 자동 스크롤(Auto Scroll), 개별 자막 행들의 목록을 렌더링하고 상태를 관리하는 컨트롤러 뷰. |
| **자막 스타일 미리보기 / 텍스트 높이** | `SubtitleStylePopupView.preview` / `SubtitleStyleVerticalPositionControlPolicy` / `SubtitleOverlayPresentationMetrics` | 자막 스타일 팝업의 체크무늬 미리보기와 세로 위치 조절값. 양수(`+`)는 영상 위쪽, 음수(`-`)는 아래쪽으로 이동하며, 플레이어와 출력에서도 영상 경계 밖까지 같은 좌표 의미를 유지합니다. |
| **아이폰 자막 에디터 3줄** | `EditorWidgetLayoutBuilder.phoneVisibleSubtitleRowCount` / `EditorWidgetLayout+PadPortrait.swift` | iPhone 자막 에디터 viewport 높이를 표준 자막 행 3개 높이로 제한한다는 뜻. 전체 자막 목록과 원문 데이터는 유지되며 스크롤로 나머지 행을 편집한다. |
| **아이폰 상단 삼선 메뉴 / Canvas 왼쪽 메뉴** | `PhoneVideoOverlayMainMenuButton` / `VideoPlayerPanelView.phoneTopMenuOverlay` | iPhone 영상 위젯의 Canvas 왼쪽에 놓이는 공용 프로젝트·편집 메뉴. Exit를 포함하며 중앙 재생·Canvas 제스처보다 높은 overlay touch 우선순위를 가진다. |
| **AI Subtitle Studio LoRA/Deep 자막 기준** | `WhisperSubtitlePackagingProfile.koreanInitial` / `WhisperSubtitlePackagingPolicy` | 자동 자막 인식 결과에만 적용하는 clean-room 후처리 정책. 현재 기준은 16자 목표, 20자 LoRA floor, 24자 hard max, 5.5초, 10 CPS, 0.65초 발화 경계이며 짧은 인접 행 합침, 자연 문장부호 경계 우선 분리, 인식 결과의 ASCII 마침표 제거를 포함한다. 실제 데스크탑 사용자 코퍼스나 비어 있는 어댑터 출력 폴더는 앱에 반입하지 않는다. |
| **타임태그 / 시간 태그 / 타임스탬프** | `subtitleTimeTagButton` / `SubtitleEditorRowComponents.swift` | 자막 행 좌측에 표시되는 자막의 시작/종료 시각 단추 (예: `01:23.45`). 클릭하여 해당 행의 자막 시간대를 수동으로 편집 가능. |
| **자막 세그먼트 / 타임라인 블록** | [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift) | 우측 타임라인 영역 위에 표시되는 자막 블록(막대기) |
| **자막 에디터 편집 모드** | `EditorMode.editingSubtitleEditor` | 자막 텍스트 행을 더블 클릭하여 자막의 텍스트 포커스를 획득한 입력 모드 |
| **자막 세그먼트 편집 모드** | `EditorMode.editingTimeline` | 타임라인 상의 자막 블록을 더블 클릭하여 타임라인 상에서 텍스트 입력을 수행하는 모드 |
| **플로팅 키보드 / 플로팅 키보드 네비게이션** | [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift) | 과거 플로팅 오버레이 명칭. 현재 release UI에서는 별도 floating window를 쓰지 않고, 특수 버튼 위젯의 커서 이동 버튼과 text input navigation controller가 편집 중 커서/row 이동 retention을 소유한다. |
| **일반 모드 / 선택 모드** | `EditorMode.normal` | 편집을 멈추고 자막을 단순히 선택만 한 비편집 상태 |

---

## 2. 타임라인 및 재생 제어

| 한국어 용어 | 실제 코드 / 파일 매핑 | 설명 |
| :--- | :--- | :--- |
| **터치패드 / 타임라인 트랙패드 / 터치 위젯** | [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift) | 자막 타임라인 트랙패드 스크롤 및 제스처 감지 영역 |
| **플레이헤드** | [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift) | 현재 재생 시점을 나타내는 세로 기준 지시선. |
| **타임위젯 / 프레임/시간 팝업 / 플레이헤드 시간 위젯** | `PlayheadTimeFrameWidget` / `PlayheadUnifiedOverlayPlacementPolicy` / [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift) | 플레이헤드 왼쪽에 붙는 시간/프레임 표시 팝업. 줌, viewport 폭, 측정 width가 흔들려도 `PlayheadUnifiedOverlayPlacementPolicy`가 뷰포트 내부로 clamp해야 하며, 오른쪽으로 날아가는 UI 깨짐은 이 owner부터 확인합니다. |
| **룰러 / 타임라인 룰러 / 시간 자** | [TimelineRulerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRulerView.swift) | 타임라인 및 웨이브폼 최상단에 눈금과 시/분/초 단위를 시각화하여 현재 시간대를 한눈에 파악하게 돕는 눈금자 컴포넌트. |
| **플레이핸들 / 플레이헤드 핸들 / 마커** | `showsMarker` / `RoundedRectangle` | 플레이헤드를 드래그하여 이동할 수 있게 해 주는 타원/둥근 직사각형 핸들. 웨이브폼 룰러 바로 아래에 배치됩니다. |
| **플레이헤드 꼬리 / 세로선** | `showsLine` / `resolvedLineHeight` | 플레이헤드를 나타내는 세로 실선 전체 범위 (위에서 아래까지 관통하는 붉은색/녹색 지시선 자체를 의미함). |
| **글로벌 캔버스 / 글로벌 캔버스 박스 / 타임라인 미니맵** | [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift) 및 내부 `drawViewport` / `viewportRect` | 전체 자막의 분포와 뷰포트 상태를 미니맵 형태로 보여주는 요약 막대 캔버스. 이 중 **글로벌 캔버스 박스**는 현재 화면에 표시되고 있는 뷰포트 영역(보이는 범위)을 나타내는 테두리 사각형 상자입니다. |
| **글로벌 빨간선 / 글로벌 플레이헤드 선** | `drawPlayheadIndicator` / `SubtitleGlobalCanvasView.swift` | 글로벌 캔버스 박스(뷰포트 상자) 안에 세로로 그려지는 빨간색 실선. 현재 재생 프레임 위치를 글로벌 캔버스 상에서 직관적으로 표시해 줍니다. |
| **다이아몬드 / 다이아몬드 핸들** | `showsStartDiamond` / `showsEndDiamond` / `SubtitleBoundaryAdjustment.isAttachedBoundary` | 인접 자막이 서로 연결된 경계에 표시되는 다이아몬드 핸들. 드래그하여 경계를 동시에 이동시킴. |
| **빨콩 / 빨간색 핸들 / 슬라이스 핸들 (자르기 / 슬라이스)** | `redKnobCenterY` / `TimelinePlayheadView.swift` 내부 빨간색 원 | 플레이헤드에 붙어 있는 빨간색 미세 조정 원. 위로 쓸어올리면 삭제, 아래로 쓸어내리면 자막 자르기(슬라이스/분할)를 수행합니다. |
| **보라콩 / 보라색 플레이헤드 마커** | `PlayheadVisualState.moving` 상태의 플레이헤드 핸들/마커 | 터치패드(터치 위젯)를 길게 눌러 프레임 미세 조정 스크러빙 모드에 진입하거나 슬라이스 드래그가 활성화되어 플레이헤드가 보라색으로 변한 상태. |
| **메인플레이백 위젯 / 메인 플레이백 위젯 위치** | `PlaybackWidgetPosition` / `EditorInterfaceSettings.swift` / `TimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight` | 터치패드 제어 스트립(또는 하단 영역)에 있는 재생 및 루프 제어 영역. 설정에서 위치를 위(Top) 또는 아래(Bottom)로 변경 가능. iPhone Top 배치는 64pt 전용 레인을 사용해 글로벌 캔버스·줌 툴바·터치패드와 겹치지 않는다. |
| **줌 위젯 / 줌 툴바** | `segmentToolButtons(viewportWidth:)` / `VideoTimelinePanels.swift` | 플러스(+), 마이너스(-), 8초 구간 돋보기(세모 = 8초 줌), 전체 시간 크기 맞춤(네모 = 화면 맞춤 줌 및 % 수치 표시) 버튼으로 타임라인 줌 배율을 제어하는 위젯. |
| **스페셜 버튼 / 스페셜 터치 영역 / 사이드 버튼 위젯** | [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift) | 터치패드 바로 옆에 배치되어 이전/다음 자막 이동, 재생/일시정지, 구간 반복 제어 등을 신속하게 제어할 수 있는 보조 제어판 영역. (베타 모드 활성화 시 녹음 및 재시작 버튼 추가) |
| **무음 세그먼트 / 무음 구간 / Gap** | `isGap == true` 인 `SubtitleTimelineRow` | 자막이 지정되지 않은 음성 비활성 구간(빈 공간) |
| **받아쓰기 / 음성인식 (사용자 목소리 인식)** | `cancelVoiceInputPanels()` / `VoiceSegmentSpeechInput` | 사용자가 마이크를 통해 직접 말한 목소리를 인식하여 자막으로 받아쓰는 기능 및 팝업 UI 패널 |
| **자동인식 / 자동음성인식 (비디오 자동 음성 인식)** | `autocaption` / `SpeechRecognizer` | 비디오 파일의 오디오 전체를 자동으로 분석하여 초기 자막 세그먼트들을 자동 생성하는 기능 |
| **자동 자막 / Auto Caption** | 하단 `Auto Caption` 메뉴 / `menu.stt` / `STTRecognitionMenuButton` | 한국어 UI 표기는 `자동 자막`으로 띄어 쓴다. |
| **영상 분석 / Video Analysis** | 하단 `Video Analysis` 메뉴 / `videoAnalysisMenuTitle` / `clipAnalysisProgress` | 한국어 UI 표기는 `영상 분석`으로 띄어 쓴다. |
| **VAD 노이즈 감소 / WebRTC APM** | `WaveformVADRunPopupView` / `WebRTCAPMNoiseSuppressor` / `waveformVADNoiseSuppressionEnabled` | VAD 분석 입력의 지속적인 배경 노이즈를 줄이는 기본 OFF 옵션. 원본 영상 오디오는 변경하지 않으며 AEC/AGC는 사용하지 않는다. |
| **외부 키보드 일반 모드** | `GCKeyboard` / `.taptionHardwareKeyboardActivity` / `EditorKeyboardLayoutPolicy` / `EditorUIMode` | 외부 키보드는 편집·단축키 입력만 제공하며 일반 모드 레이아웃·패널 배치를 바꾸지 않는다. `GCKeyboard` 연결 이벤트가 누락돼도 실제 `UIPress`를 연결 증거로 승격해 software-keyboard 높이를 0으로 처리한다. ESC는 retention이 아니라 편집 취소로 라우팅해 선택은 유지하고 일반 모드로 복귀한다. |
| **Whisper / WhisperKit / 로컬 STT 모델** | `on-device Whisper / WhisperKit auto-caption roadmap` / `ios/Taption/Core/Release/Speech/*` / `DeviceResourceManager` | post-release 자동 자막 후보. 외부 서버 전송 없이 iPad/iPhone에서 로컬 Whisper 계열 모델로 비디오 오디오를 자막화하는 경로이며, 모델 다운로드는 실행 코드가 아닌 고정 ML resource로 취급해야 합니다. |
| **STT2 Turbo / 선택 구간 STT2 / Use STT2** | `WhisperRecognitionSelectiveSTT2Planner` / `WhisperRecognitionSTT2ExecutionPolicy` / `large_v3_turbo_stt2` | 내부/TestFlight Auto Caption 메뉴에서 관리자 모드 없이 별도 Turbo 632MB 모델을 내려받아 STT1 누락·긴 공백·낮은 신뢰도 구간만 재인식하는 선택 경로. iPhone은 선택 구간만 허용하고, 고성능 iPad의 `Full STT2 Comparison`은 충전·온도·메모리 조건을 통과한 명시적 고품질 비교 모드다. 모바일 UI에는 STT1/STT2 트랙을 따로 표시하지 않고 한 번 조립된 최종 자막만 표시한다. 공개 App Store 빌드는 현재 fail-closed다. |
| **LoRA Policy library / LoRA 버전 / 공용 언어 자막 정책** | `Packages/TaptionSubtitlePolicy` / `LanguageSubtitlePolicyLibrary` / `kor_lora+kor_dl` / `generic_policy` / `symbol_policy` | AI Subtitle Studio의 언어 registry와 LoRA + Deep 자막 길이·줄바꿈·분할·합치기·타이밍 학습값을 versioned Swift Package로 받은 배포 snapshot. 한국어 alias만 `kor_lora+kor_dl`을 사용하고 미지원 언어는 Korean lexicon 없이 `generic_policy`로 fail closed한다. Taption 빌드는 데스크탑 절대경로에 의존하지 않으며 bundle/profile/version/SHA-256과 Python/Swift parity를 검증한다. Help에는 `LoRA Policy v01.02.00`이 표시되고 `cut_exact`는 immutable 최우선이다. |
| **덮치기 / 덮치기 동작 / 오버라이트 조절** | `resolvedSingleEdgeOverwriteAdjustment` / [SubtitleBoundaryAdjustment+SingleEdge.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+SingleEdge.swift) | 자막 세그먼트의 좌우 화살표 핸들을 드래그하여 인접 자막/무음 세그먼트(Gap)를 침범해 늘리는 동작. 앞(Start/좌측)으로 덮치거나 뒤(End/우측)로 덮치는 방향 모두 지원하며, 침범된 여러 개의 세그먼트가 잘리거나(Trim) 완전히 삭제(Delete)됩니다. |
| **덮치기 팝업 / 자막 병합 및 덮치기 팝업** | `SubtitleMergeProposalPopupView` / `SubtitleSelectionActionPopupView` / `EditorCanvasView.requestSubtitleMergeProposal` / [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift) | 자막 경계 핸들 드래그가 인접 자막을 덮으면 자동 적용하지 않고 병합·덮어쓰기·삭제 확인 팝업을 표시한다. 실제 손가락 경계 교차 시각 증거는 `01.02.14 (246)`에서 아직 OPEN이다. |
| **백그라운드 분석 / 계속 분석** | `ContinuedAnalysisTaskCoordinator` / `BGContinuedProcessingTaskRequest` | 작업을 `VAD`, `Clip Analysis`, `Auto Caption` 세 component로 구분하고, 활성 조합을 `VAD + Clip Analysis + Auto Caption`처럼 ` + `로 표시한다. iPadOS 26 CPU request 등록은 확인됐고 Auto Caption은 GPU 없는 compute 정책을 사용한다. AVFoundation/Core ML 결합 분석의 Home/lock 완료 실기기 proof는 열려 있다. iPadOS 18~25는 유한 background task이며 앱 전환기 강제 종료 뒤 실행은 보장하지 않는다. |
| **백그라운드 자동 자막 compute 정책** | `WhisperKitRecognitionComputeMode.continuedAnalysisSafe` / `whisper_compute_uses_gpu=false` | Auto Caption은 모델을 로드할 때부터 mel·audio encoder·text decoder를 CPU + Neural Engine으로 고정한다. 백그라운드 진입 후 정책을 바꾸면 이미 실행 중인 Core ML window의 GPU 제출을 막지 못하므로, 현재 배포 정책은 Background GPU Access capability에 의존하지 않는다. |
| **FCPXML 프로젝트 / assets 폴더** | `TaptionFCPXMLProjectWriter` / `TaptionFCPXMLProjectAssetsReader` | 유일한 프로젝트 형식. `<영상이름>.fcpxml`이 clip/cut/title canonical이고 `<영상이름>.assets/` 안에 동일 이름 SRT, hash manifest, versioned `taption-project.json`을 저장한다. `.aissproj` 하위 호환은 제공하지 않는다. |
| **영상만 저장 / 빈 자막 프로젝트** | `projectSubtitlesForFCPXMLSave` / `saveProjectAsFCPXML` | 영상만 불러오고 자막이 없는 상태에서 Save하면 `0초 → 영상 전체 길이`의 빈 자막 1개를 생성한다. FCPXML title과 assets SRT/project JSON에 저장하고 현재 편집기에서도 해당 빈 자막을 선택 상태로 반영한다. |
| **빈 자막 상태 키보드 숨기기** | `shouldDismissEmptyTimelineEditingOnKeyboardHide` / `dismissEmptyTimelineEditingOnKeyboardHideIfNeeded` | 실제 자막과 무음 세그먼트가 없는 영상 편집 상태에서 software keyboard 숨기기를 누르는 경우다. 화면 계산용 전체 길이 synthetic gap은 document-backed 자막으로 보지 않으며, focus retention보다 숨김 의도를 우선해 키보드와 편집 포커스를 닫는다. |
| **컷 분석 즉시 분리 / 완료된 클립·정렬 자막 바로 표시** | `detectPreciseClipCuts(onResolvedBoundary:)` / `applyProgressiveClipAnalysisBoundary` / `clip_analysis_subtitle_alignment_published_progressively` | 각 정밀 후보 창이 확정되는 즉시 exact 컷 후보를 병합하고 해당 프레임만 NLE 클립에 분리 적용한다. 같은 callback에서 자막 시작·끝을 컷에 맞춰 화면 snapshot까지 publish한다. 컷이 먼저 존재하고 자막이 나중에 생긴 순서도 duplicate split으로 끝내지 않고 재정렬하며, 전체 분석 완료 시점에는 누락/중복만 정합화한다. |
| **자막 경계 / 세그먼트 경계** | `SubtitleBoundaryEdge` (`.start` / `.end`) / `SubtitleBoundaryFrameRange` | 타임라인 상에서 자막 세그먼트(블록)의 시작 시점과 종료 시점을 나타내는 경계선. 이전/이후 자막과 붙어있는지에 따라 다이아몬드 핸들 또는 화살표 핸들이 표시되어 경계 조절이 가능합니다. |
| **밀기 / 밀기 동작 (밀려나는 동작)** | - (기획/설계 개념) | 자막의 경계를 조절할 때, 인접한 자막들이 지워지거나 덮어쓰이지 않고 시간축 상에서 뒤로 밀려나는 동작 (Ripple Edit 형태) |
| **무음 포함 index / 이동 모드 index** | `SubtitleSegmentIndexing.displayIndexByID` / `gapInclusiveMoveInsertionIndex` | 자막 전체 이동 모드에서 빨간 점선 insertion cursor와 reorder commit이 사용하는 index. 무음 세그먼트(Gap)를 일반 row처럼 포함하여 계산합니다. |
| **무음 제외 index / SRT index / export cue index** | `SubtitleSegmentIndexing.exportCueIndexByID` / `SRTFormatter.format` | SRT 저장/내보내기에서 사용하는 cue 번호. 무음 세그먼트(Gap)는 건너뛰고 실제 export 가능한 자막만 1부터 다시 번호를 매깁니다. |
| **NLE / 전문 영상 편집기식 구조 / 프로 편집기 구조** | `PlaybackClockOwner` / `TimelineRenderSurfaceOwner` / `TimelineInteractionOwner` / `TimelineDocumentOwner` / `TextFocusOwner` 설계 방향 | Non-Linear Editor 방식의 내부 구조 전환을 뜻합니다. Taption에서는 UI 모양을 바꾸는 말이 아니라, 재생 clock, 타임라인 렌더링, 드래그 preview, 문서 commit, 텍스트 포커스/키보드 owner를 분리해 120Hz 재생 중 SwiftUI 전체 재생성, 세그먼트 흔들림, 플레이헤드 꼬리 blur, 키보드 churn을 막는 설계 원칙입니다. |
| **완전한 NLE 전환 목표 / Complete NLE Transition** | [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md) / `NLE_CHECKPOINT` / `GOAL_PACKET` | Taption의 active architecture goal입니다. 앱 전체 내부 구조를 NLE owner 구조로 전환하고, Jammini 및 Codex subagents를 병렬로 쓰되 physical handoff, focused test, 실기기 로그/스크린샷 등 evidence gate가 있어야 완료로 인정합니다. |
| **NLE 실행 프로토콜 / 체크포인트 실행 / 한방 전환 실행** | [NLE_EXECUTION_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_EXECUTION_PROTOCOL.md) / `NLE_EXECUTION_CHECKPOINT` / `caffeinate` | 완전 NLE 전환을 장시간 연속 실행할 때 쓰는 운영 규칙입니다. 화면꺼짐/슬립 방지, clean worktree checkpoint commit/push, simulator/device validation gate, Jammini/Codex subagent lane, AV1 codec route owner까지 포함합니다. |
| **파이널컷프로 / 루마퓨전 / 캡컷 / VLLO식 구조** | `MediaSessionOwner` / `PlaybackClockOwner` / `TimelineRenderSurfaceOwner` / `TimelineInteractionOwner` / `EditorCommandOwner` / `ExportRenderOwner` / `DiagnosticsOwner` 설계 방향 | Taption을 NLE-class 동영상 편집 앱의 내부 구조로 전환한다는 뜻입니다. UI를 따라 하거나 visible workflow를 바꾸는 의미가 아니며, owner가 요청한 UI/UX 변경과 내부 owner 전환을 분리해서 검증합니다. |
| **메모리에 다 올린다 / 프레임-좌표 사전 맵** | `FrameToXCoordinateCache` / `TimelineViewportState` / `PlaybackClockOwner` 설계 방향 | 자막/파형 데이터를 RAM에 올린다는 뜻이 아니라, 줌/뷰포트/스케일 변경 시 frame-to-X 좌표를 미리 계산해 재생 중 `currentFrame`으로 O(1) 조회하고, SwiftUI state publish 없이 playhead layer/surface transform에 직접 주입하는 최적화 방향입니다. |
| **현재 화면만 업데이트 / 가시 구간 로컬 프리뷰 / 드래그 종료 시 전체 반영** | `SubtitleFrameTrackGestureManager` preview state / `SubtitleBoundaryDragSession` / `SubtitleSegmentRenderWindow` / `ContentViewModel.registerSubtitleEdit` | 드래그 중에는 viewport와 직접 충돌하는 앞뒤 row만 임시 overlay로 갱신하고 전체 `subtitles`, undo, autosave, global cache는 변경하지 않는 2단계 편집 구조. release에서 전체 문서 정합성을 한 번 계산해 한 번 commit하고 cancel은 preview만 폐기한다. `01.02.14 (246)` 이후 다음 구현 항목이며 아직 코드 완료가 아니다. |
| **행렬·벡터·어레이 최대 활용 / 데이터 지향 최적화** | ordered frame-range arrays / `SubtitleIndexByIDCache` / snap-candidate cache / Accelerate·SIMD numeric kernels | 자막/gesture 경로는 contiguous array, 이진 검색, ID dictionary와 retained cache를 우선한다. 행렬·SIMD는 픽셀·오디오 특징량처럼 측정상 이득이 있는 수치 kernel에만 쓰며 SwiftUI/document mutation을 일괄 vectorize한다는 의미가 아니다. |
| **AVPlayer는 동영상 프레임만큼만 재생** | `PlaybackRefreshClock.observerInterval(forSourceFPS:)` / `LightweightVideoPlayerView` / `PlaybackClockOwner` 설계 방향 | AVPlayer/decoder/periodic observer는 소스 영상 FPS까지만 책임진다는 뜻입니다. 29.97/30fps 영상은 30Hz 근처, 59.94/60fps 영상은 60Hz 근처가 기준이며, iPad Pro 120Hz 부드러움은 AVPlayer observer가 아니라 timeline visual clock과 dynamic overlay transform이 담당합니다. |
| **AV1 / HW 코덱 없음 / SW 디코딩 / H.265 출력** | `MediaCodecRouteOwner` / `CodecRoutePlanner` / `AV1Dav1dVideoOnlyHEVCTranscoder` | hardware AV1 decode가 가능하면 Apple 경로를 우선하고, 불가능하면 pinned dav1d가 압축 AV1만 디코딩한다. 컨테이너 입력과 HEVC 출력은 AVFoundation/Core Media/VideoToolbox가 담당하며 VLC/FFmpeg와 소프트웨어 HEVC encoder를 포함하지 않는다. |
| **VP8/VP9 호환 변환 / WebM 코덱 검사** | `MediaCompatibilityInspector` / `MediaCodecRoutePlanner` / `WebMHEVCTranscodingService` | pinned libwebm이 WebM을 demux하고 decoder-only libvpx가 VP8/VP9, Opus가 오디오를 디코딩한다. Apple framework가 HEVC/AAC `_enc`를 만들며 실제 VP8/VP9 fixture로 검사와 변환을 검증한다. |
| **AV1 `_enc` 재사용 / 변환 캐시** | `AV1EncodedMediaCache` / `ContentViewModel+MediaOpen` / `ContentViewModel+AV1Transcoding` | 파일 AV1을 HEVC로 한 번 변환한 뒤 bounded `Library/Caches/TaptionEncodedMedia`에 `<name>_enc`로 보관한다. 다음 열기에는 원본 크기·수정 시각·재생 길이가 모두 같을 때만 재사용하고, 불일치·빈 출력은 폐기한다. Clear Cache 용량/삭제에 포함한다. |
| **저해상도 preview proxy / 원본 export 유지** | `VideoPreviewProxyPolicy` / `VideoPreviewProxyCache` / `VideoPreviewProxyService` / `ContentViewModel+PreviewProxy` | 중간 tier는 720p, 저사양 tier는 540p proxy를 첫 열기 후 utility background에서 생성한다. 다음 열기부터 editor playback asset만 proxy로 교체하고, 선택 원본·metadata·waveform·NLE source·project/export는 원본을 유지한다. |
| **기기별 편집 품질 / adaptive presentation quality** | `AdaptiveResourceGovernor.editorPresentationQuality` / `AdaptiveEditorPresentationQuality` | 하드웨어 tier와 thermal, Low Power Mode, memory pressure에 따라 편집 화면의 render-window 여유, timeline LOD, 장식 효과·그림자, waveform detail과 preview proxy 해상도를 줄이는 정책. 자막 문서·원본 미디어·프로젝트·export 품질과 기기 최대 refresh rate는 변경하지 않는다. |
| **빈 텍스트 패스 / empty text-layout fast path** | `SubtitleFrameTrackEmptyTextPassWiring` / `SubtitleFrameTrackTextLayoutEligibility` / `SubtitleFrameTrackTextLayoutPassCache.resolveEmpty` | 저배율에서 표시 가능한 자막 텍스트가 0개일 때 상세 text-layout signature와 배열 생성을 생략하는 내부 성능 실험. 현재 iPad A/B에서 cache miss는 줄었지만 CPU p95 개선이 없어 기본 OFF이며, 최저 지원 iPad에서만 다시 승격 판단한다. |


---

## 3. 메인 메뉴 및 기타 UI

| 한국어 용어 | 실제 코드 / 파일 매핑 | 설명 |
| :--- | :--- | :--- |
| **메인 메뉴 / 하단 메뉴 바** | [BottomMenuBarView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift) | 에디터 화면 가장 하단에 배치된 메뉴 막대. 파일/비디오 열기, 음성인식, 재생 제어, 스타일 편집, 자막 저장 및 내보내기 버튼 제공. |
| **ㄴ 핸들 / 레이아웃 조절 핸들 / 코너 핸들** | `LShapeHandle` / [EditorWidgetLayoutHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift) | 비디오 플레이어 좌측 하단 모서리에 배치되는 `ㄴ` 자 모양의 핸들. 드래그하여 자막 패널 너비와 비디오 영역의 높이를 동시에 유연하게 조절함. |
| **자막 슬라이드 모드 / 자막 이동 모드 / 자막세그먼트 전체 이동** | `isMovingMode` / `singleEdgeMove` / `SubtitleSegmentLongPressMergeGesturePolicy` / [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift) | 텍스트 자막세그먼트의 body 또는 화살표를 길게 눌러 진입하는 fixed-duration whole-segment 이동 UX. Gap row 자체는 이동 진입 대상에서 제외하지만, 빨간 점선 insertion cursor와 reorder index 계산에서는 Gap row를 일반 row처럼 포함합니다. |
| **자석 기능 / 스냅 (플레이헤드 자석 vs 경계 자석)** | `magnetSnapping` / [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift) | 1) 플레이헤드 스크러빙 시 VAD 음성 경계에 붙는 동작과, 2) 자막 경계 드래그 시 플레이헤드/타 자막 경계/VAD 경계에 찰칵 붙는 기능 전체를 뜻함. |
| **글로벌 캔버스 보라색 영역 vs 파란색 영역** | `silenceBgColor` / [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift) | 최상단 글로벌 미니맵에서 보라색은 무음 구간(Gap)을, 파란색은 자막이 존재하는 구간을 시각적으로 나타냅니다. |
| **세모 / 네모 (줌 Preset 버튼)** | `segmentToolButtons` / `TimelineZoomState.allowsTimelineEditing` / [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift) | 타임라인 줌 위젯의 특수 프리셋 버튼. **세모**는 '8초 구간 줌Preset'이자 타임라인 편집 가능 최소 배율이며, 세모 배율부터 최대 확대까지만 편집할 수 있습니다. 세모보다 축소된 구간과 **네모** 전체 화면 맞춤은 보기 전용입니다. |

---

## 4. 작업 규칙

- 에디터 편집 모드 전환이나 상태 버그 등을 분석할 때, 항상 위 표에 매핑된 클래스와 상태(`EditorMode`)를 우선적으로 확인하십시오.
- 추가로 발견되거나 사용자가 새롭게 정의하는 용어가 있을 경우, 이 사전에 지속적으로 업데이트하여 기록을 보존하십시오.
