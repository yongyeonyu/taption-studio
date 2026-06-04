# CODEMAP.md

짧게 파일 owner를 찾기 위한 문서다. 새 채팅 부트스트랩은 `AGENTS.md`가 맡고, 이 문서는 구현 직전 빠르게 파일을 집을 때만 쓴다.

## Entry Points
- `Taption/TaptionApp.swift`
- `Taption/ContentView.swift`
- `Taption/UI/Editor/ContentViewModel.swift`

## Current Hot Surfaces

### Touch Widget / Timeline
- `Taption/UI/Editor/TimelineTrackpadView.swift`
  - touch-widget drag lifecycle, completion settle, playhead finalize
- `Taption/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - one-finger / pinch intent split, dead zone, sensitivity
- `Taption/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
  - drag 종료 시 마지막 frame 유지 정책
- `Taption/UX/Editor/TimelineViewportState.swift`
  - edge follow, natural center return, viewport focusing
- `Taption/UI/Editor/TimelineViewportCanvas.swift`
  - waveform / ruler / viewport scrub gesture mapping
- `Taption/UI/Editor/VideoTimelinePanels.swift`
  - waveform, ruler, subtitle segment track, playhead visuals, popup hooks

### Subtitle Segment / Split / Boundary
- `Taption/UX/Editor/SubtitleBoundaryDragging.swift`
- `Taption/UX/Editor/SubtitleBoundarySnapping.swift`
- `Taption/UI/Editor/SubtitleTextSliceControlView.swift`
- `Taption/UI/Editor/TouchWidgetPopupViews.swift`
- `Taption/UI/Editor/TimelineSubtitleSegmentVisuals.swift`

### Undo / Redo Focus
- `Taption/UX/Editor/SubtitleEditHistoryFocusResolver.swift`
- `Taption/UI/Editor/ContentViewModel.swift`
- `Taption/UI/Editor/EditorCanvasView.swift`

### Import / Open File
- `Taption/Core/Files/PairedFileResolver.swift`
- `Taption/UI/Editor/ContentViewModel.swift`
- search symbols:
  - `handleImportedFiles`
  - `handleImportResult`

### Voice Input
- `Taption/UI/Editor/ContentViewModel.swift`
- `Taption/Core/Speech/VoiceSegmentSpeechInput.swift`
- `Taption/Core/Speech/VoiceInputLiveVADCapture.swift`
- `Taption/Core/Speech/AppleSpeechAutoCaptionPlan.swift`

## Tests By Topic

### Touch Widget / Timeline
- `TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift`
- `TaptionTests/UX/TimelineTrackpadCompletionPolicyTests.swift`
- `TaptionTests/UX/TimelineViewportStateTests.swift`
- `TaptionTests/UX/SubtitleTimelineNavigationFocusTests.swift`

### Import
- `TaptionTests/Core/PairedFileResolverTests.swift`
- `TaptionTests/UI/ContentViewModelTests.swift`

### Split / Boundary / Snapping
- `TaptionTests/UX/SubtitleTimelineRowsTests.swift`

### Undo / Redo Focus
- `TaptionTests/UX/SubtitleEditHistoryFocusResolverTests.swift`
- `TaptionTests/UI/ContentViewModelTests.swift`

### UI Smoke
- `TaptionUITests/TaptionUITests.swift`

## Reference Commands
```bash
rg "handleImportedFiles|handleImportResult|scrub|playhead|retry|undo|redo" Taption
```

```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
```

## Maintenance Rule
- owner가 바뀌거나, 새 hot surface가 생기거나, 새 채팅에서 먼저 열어야 할 파일이 달라지면 바로 갱신한다.
