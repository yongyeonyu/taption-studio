# FILE_STRUCTURE.md

## 목표 구조
```text
iPadSubtitleEditor/
  AGENTS.md
  ACTION_ITEMS.md
  FILE_STRUCTURE.md
  개발계획.md
  iPadSubtitleEditor/
    App/
      iPadSubtitleEditorApp.swift
      AppBootstrap.swift
    UI/
      Screens/
        Home/
        Editor/
      Components/
        Timeline/
        SubtitleList/
        Player/
        Help/
        Monetization/
        Common/
      Theme/
    UX/
      Editor/
        VideoPlaybackUXController.swift
        Selection/
        SplitMerge/
        PlaybackSync/
      Gestures/
      ViewModels/
    Core/
      Models/
      Diagnostics/
      SRT/
      Speech/
      Project/
      Media/
      Export/
      Timeline/
      Help/
      Monetization/
      Utilities/
    Resources/
      Assets.xcassets
  iPadSubtitleEditorTests/
    Core/
    UX/
  iPadSubtitleEditorUITests/
    Screens/
    Editor/
```

## 계층 설명
- `App/`: 앱 진입점, 전역 초기화, 부트스트랩
- `UI/`: SwiftUI 화면, 패널, 공통 컴포넌트, 테마
- `UX/`: 편집 흐름과 상호작용 규칙, 선택/분할/병합/동기화
- `UX/Editor/SplitMerge/`: 세그먼트 슬라이스, 텍스트 슬라이스, 병합/덮어쓰기 제안처럼 UI와 분리 가능한 편집 규칙
- `UX/Editor/SubtitleSegmentDragPreviewPolicy.swift`: 자막 본문 이동 중 전체 타임라인 콘텐츠 좌표 기준으로 목표 프레임을 계산하고, 드래그 대상은 native transform preview로 움직이며, 주변 세그먼트 frame-range만 별도 갱신하는 정책
- `UX/Editor/EditorMultiFingerUndoRedoGesturePolicy.swift`, `EditorMultiFingerUndoRedoGestureSuppression.swift`: 두 손가락 Undo, 세 손가락 Redo 탭 매핑과, touch-widget pinch zoom intent가 확정된 직후 accidental two-finger Undo를 잠깐 막는 suppression window를 관리한다.
- `UX/Editor/SubtitleTimelineNavigationFocus.swift`, `TimelineScrubSeekCoalescer.swift`, `TimelineTrackpadGesturePolicy.swift`, `TimelineTrackpadEditTarget.swift`, `TimelineTrackpadDotPattern.swift`, `TimelineTrackpadSurfaceLayout.swift`, `TimelineRulerTickPolicy.swift`, `TouchWidgetPopupRouting.swift`, `SubtitleBoundaryHandleVisualPolicy.swift`, `SubtitleSegmentLongPressMergeGesturePolicy.swift`, `SubtitleSegmentSelectionActionState.swift`, `SilencePlayheadAddDraftState.swift`, `VoiceInputBoundaryDraftState.swift`, `VoiceInputMenuState.swift`, `PlayheadVisualState.swift`, `SubtitleUnsavedChangeState.swift`, `SubtitleEditorRowColorPolicy.swift`, `VideoSourceStatusDisplayPolicy.swift`, `SubtitleEditorTapGesturePolicy.swift`, `SubtitleEditorPanelLayoutMetrics.swift`, `EditorWidgetLayout.swift`, `EditorInterfaceSettings.swift`, `KeyboardNavigationOverlayPolicy.swift`, `EditorTextInputNavigationController.swift`, `WaveformVisibleRegionLayout.swift`: 글로벌 캔버스/터치 위젯 navigation에서 자막 에디터 포커스를 정하고, trackpad double tap이 어떤 editable subtitle을 열어야 하는지 결정하며, touch-widget main surface의 dimmed dot texture와 zoom-tool exclusion band geometry, right-side special touch area width/divider contract를 계산하고, 확대된 긴 영상 scrub preview seek cadence를 조절하며, ruler upper second marks / lower frame ticks / adaptive second-label density를 같은 frame-to-screen seam 위에서 계산하고, global canvas subtitle lane의 culprit-only overlap 형광 빨강 ownership까지 같은 순수 state seam에서 계산하며, timeline이 video보다 길어졌을 때는 real media 범위까지만 waveform을 그리고 subtitle-only tail은 빈 상태로 남기는 visible-region geometry를 계산하며, 한 손가락 `press-to-arm` playhead move와 two-finger pinch zoom 의도를 분리하고 pinch-confirmed session에서는 accidental undo를 잠깐 suppress하며, 터치 위젯 edit popup 동안 trackpad gesture를 멈추고, Voice 임시 경계의 minimum span/current-start-duration 표시와 `Voice Input` / `Voice Segment` / `Live VAD` route guidance 상태를 계산하며, detached arrow gap-closing에서는 current subtitle만 움직이고 attached 상태나 실제 overwrite crossing에서는 이웃 경계를 다시 건드리도록 포함한 arrow merge-preview와 attached-diamond joint-move feedback, attached/unattached diamond visibility ownership, 현재 subtitle-arrow의 narrower/taller/body-emphasis 비율, selected segment long-press range-selection state와 그 다음 single/multi clip-move action state, silence-gap inline arrow presentation, green/purple playhead 시각 상태, 저장 전 text/timing 변경 baseline, selected subtitle editor row의 readable white text/time-tag policy와 selection chrome ownership, narrow video-player 상태에서 metadata line을 먼저 접고 compact/truncated filename을 유지하는 width-aware status 규칙, 자막 에디터 single/double tap 의도, 자막 에디터 scrollbar/row inset metrics, editor/player/ruler split horizontal/vertical handle geometry, keyboard 바깥 floating cross-navigation overlay의 clamp/adjacent-row traversal/active text-view registration, 그리고 persisted Settings의 trackpad direction / White Mode / shared text-scale 규칙을 정하는 순수 UX 규칙
- `Core/Models/SubtitleStyleSettings.swift`와 `UI/Editor/SubtitleStylePanelView.swift`: Style 메뉴의 owner 기본값, font catalog, text-width Auto/manual background width, live rounded background preview를 관리한다.
- `UX/Editor/BottomMenuPresentation.swift`: 하단 메뉴 선택/눌림 색상과 텍스트 baseline 위치처럼 UI와 분리 가능한 표시 규칙
- `UX/Editor/VideoPlaybackUXController.swift`: AVPlayer 생성, observer, play/pause/seek, 저사양용 buffering 정책
- `UX/Editor/VideoPreviewPerformancePolicy.swift`: 프록시 파일 없이 표시 전용 720p AVPlayer preview hint와 비교 플래그를 관리하는 성능 정책
- `UX/Editor/PlaybackSync/`: 현재 프레임 기준 활성 자막, 선택 override, 플레이어 overlay 텍스트, 자막 리스트 자동 하이라이트, 플레이어 시간과 타임라인 playhead 동기화
- `Core/`: 순수 로직, 파서, 모델, 파일 처리, 미디어/타임라인 계산, 자동화 로그
- `Core/Speech/`: Apple Speech backend 선택, on-device/server fallback gate, selected placeholder의 live voice-input speech session state, `VoiceInputWebRTCVAD.swift` / `VoiceInputWebRTCVADBridge.c` / vendored `ThirdParty/libfvad/` 기반 live microphone detector, `VoiceInputLiveVADCapture.swift`의 mic-recording and file-transcription handoff, speech-result to `SubtitleSegment` mapping, 그리고 VAD segment + finalized STT chunk를 subtitle row로 바꾸는 conversion seam. `VoiceInputEnergyVADGate.swift`는 earlier prototype helper로 남아 있지만 현재 live capture owner는 아니다.
- `Core/Media/`: 비디오 표시 상태, Video Info metadata row 모델, 오디오 waveform 추출, 저해상도 waveform cache처럼 UI 렌더 전에 재사용하는 미디어 계산 모델
- `Core/Export/`: SRT 이후 영상 출력 후보 검증, AVFoundation export 경계, subtitle overlay composition 실험
- `UI/Components/Help/`: 사용자 도움말 화면과 기능 설명 표시
- `UI/Components/Monetization/`: 광고 자리표시자, 유료 전환 안내, 구매 UI
- `Core/Help/`: Help 콘텐츠 모델, 기능별 도움말 원천, Help 갱신 테스트 대상
- `Core/Monetization/`: 무료/유료 권한, 광고 제거 상태, StoreKit/AdMob 어댑터 경계
- `Core/Files/CompanionFolderAccessStore.swift`: iPad 실기기에서 same-folder subtitle/video pairing이 relaunch 뒤에도 유지되도록 폴더 접근 bookmark를 저장하고 다시 연다.
- `UI/Editor/EditorWidgetLayoutHandleView.swift`: subtitle editor와 video player 사이의 vertical split handle, video player 하단 중앙의 horizontal split handle을 렌더링한다.
- `UI/Editor/FloatingKeyboardNavigationOverlayView.swift`: keyboard-visible text edit 동안 keyboard 바깥에 white floating cross-navigation overlay를 렌더링하고, center circle drag와 gray-disabled timeline-mode vertical arrows를 표현한다.
- `UI/Editor/EditorSettingsPopupView.swift`, `Core/Utilities/EditorInterfaceSettingsStore.swift`: footer `Settings` popup과 persisted settings load/save owner를 담당한다.
- `Docs/Branding/`: Taption icon candidate SVG set과 branding comparison artifact를 둔다.
- `Tests/`: Core 단위 테스트와 UX 테스트
- `UITests/`: 실제 화면 동작과 기본 사용자 흐름 검증

## 분리 기준
- 화면을 렌더링하는 코드면 `UI`
- 사용자의 편집 규칙이나 흐름을 제어하면 `UX`
- 데이터 처리나 파일/시간 계산이면 `Core`

## 파일 크기 규칙
- 한 파일은 1500줄 이하 유지
- View 파일은 가능하면 상위 화면과 하위 세부 컴포넌트를 분리
- Core 파일은 기능별로 쪼개고, 파서/포맷터/변환기를 한 파일에 몰아넣지 않기

## 초기 분리 우선순위
- `ContentView.swift`는 추후 `UI/Screens/Home/HomeScreen.swift`와 `UI/Screens/Editor/EditorScreen.swift`로 축소 이전
- 자동화 로그는 `Core/Diagnostics/` 아래로 이동
- SRT 로딩/파싱은 `Core/SRT/` 아래로 이동
- 파일 선택/동시 로드 판단은 `UX/ViewModels/` 또는 `Core/Media/`로 이동
- 플레이어 정보 표시, Video Info 상세창, 최소 검증 메뉴는 `UI/Components/Player/`로 이동
- 타임라인 표시는 `UI/Components/Timeline/`으로 이동
- 세그먼트 리스트 행/블록 렌더링은 `UI/Components/SubtitleList/`로 이동
- Help 화면과 Help 콘텐츠는 `UI/Components/Help/` 및 `Core/Help/`로 분리
- 광고/유료 권한 상태는 `UI/Components/Monetization/` 및 `Core/Monetization/`로 분리
- UI 테스트 식별자 목록은 `Docs/AUTOMATION_LOGGING.md`와 동기화한다.
