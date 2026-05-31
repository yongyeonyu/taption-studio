# CODEMAP.md

짧게 파일 owner를 찾기 위한 문서다. 새 채팅 부트스트랩은 `AGENTS.md`가 맡고, 이 문서는 구현 직전 빠르게 파일을 집을 때만 쓴다.

## Entry Points
- `iPadSubtitleEditor/iPadSubtitleEditorApp.swift`
- `iPadSubtitleEditor/ContentView.swift`
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`

## Current Hot Surfaces

### Touch Widget / Timeline
- `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift`
  - touch-widget drag lifecycle, completion settle, playhead finalize
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - one-finger / pinch intent split, dead zone, sensitivity
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
  - drag 종료 시 마지막 frame 유지 정책
- `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift`
  - edge follow, natural center return, viewport focusing
- `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift`
  - waveform / ruler / viewport scrub gesture mapping
- `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`
  - waveform, ruler, subtitle segment track, playhead visuals, popup hooks

### Subtitle Segment / Split / Boundary
- `iPadSubtitleEditor/UX/Editor/SubtitleBoundaryDragging.swift`
- `iPadSubtitleEditor/UX/Editor/SubtitleBoundarySnapping.swift`
- `iPadSubtitleEditor/UI/Editor/SubtitleTextSliceControlView.swift`
- `iPadSubtitleEditor/UI/Editor/TouchWidgetPopupViews.swift`
- `iPadSubtitleEditor/UI/Editor/TimelineSubtitleSegmentVisuals.swift`

### Undo / Redo Focus
- `iPadSubtitleEditor/UX/Editor/SubtitleEditHistoryFocusResolver.swift`
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`

### Import / Open File
- `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift`
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- search symbols:
  - `handleImportedFiles`
  - `handleImportResult`

### Voice Input
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- `iPadSubtitleEditor/Core/Speech/VoiceSegmentSpeechInput.swift`
- `iPadSubtitleEditor/Core/Speech/VoiceInputLiveVADCapture.swift`
- `iPadSubtitleEditor/Core/Speech/AppleSpeechAutoCaptionPlan.swift`

## Tests By Topic

### Touch Widget / Timeline
- `iPadSubtitleEditorTests/UX/TimelineTrackpadGesturePolicyTests.swift`
- `iPadSubtitleEditorTests/UX/TimelineTrackpadCompletionPolicyTests.swift`
- `iPadSubtitleEditorTests/UX/TimelineViewportStateTests.swift`
- `iPadSubtitleEditorTests/UX/SubtitleTimelineNavigationFocusTests.swift`

### Import
- `iPadSubtitleEditorTests/Core/PairedFileResolverTests.swift`
- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`

### Split / Boundary / Snapping
- `iPadSubtitleEditorTests/UX/SubtitleTimelineRowsTests.swift`

### Undo / Redo Focus
- `iPadSubtitleEditorTests/UX/SubtitleEditHistoryFocusResolverTests.swift`
- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`

### UI Smoke
- `iPadSubtitleEditorUITests/iPadSubtitleEditorUITests.swift`

## Reference Commands
```bash
rg "handleImportedFiles|handleImportResult|scrub|playhead|retry|undo|redo" iPadSubtitleEditor
```

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
```

## Maintenance Rule
- owner가 바뀌거나, 새 hot surface가 생기거나, 새 채팅에서 먼저 열어야 할 파일이 달라지면 바로 갱신한다.
