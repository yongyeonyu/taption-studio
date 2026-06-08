# Project Plan: Taption iOS Timeline view refactoring

## Architecture
- Refactor timeline components in `ios/Taption/UI/Release/` to use structured contexts:
  - `TimelinePresentationContext` (for read-only states and variables)
  - `TimelineInteractionCallbacks` (for event closures)
- Targets:
  - `SubtitleSegmentsPanelView` in `VideoTimelinePanels.swift`
  - `SubtitleFrameTrackView` in `SubtitleFrameTrackView.swift` and `SubtitleFrameTrackView+Layout.swift`
  - Initialized in `EditorCanvasView+Widgets.swift`

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|------|-------|-------------|--------|
| 1 | Exploration & Baseline | Explore codebase, identify parameters, run baseline build & test | None | DONE |
| 2 | Create Context Structs | Create `TimelineContexts.swift` with grouped properties and closures | M1 | IN_PROGRESS (Conv: e0f2554e-e3ac-42fe-9853-0e671f4eee4d) |
| 3 | Refactor VideoTimelinePanels | Modify `SubtitleSegmentsPanelView` to accept context & callbacks | M2 | IN_PROGRESS (Conv: e0f2554e-e3ac-42fe-9853-0e671f4eee4d) |
| 4 | Refactor SubtitleFrameTrackView | Modify `SubtitleFrameTrackView` and layout extension | M3 | IN_PROGRESS (Conv: e0f2554e-e3ac-42fe-9853-0e671f4eee4d) |
| 5 | Update Widgets & Verify Build | Construct and pass contexts in `EditorCanvasView+Widgets.swift` and compile | M4 | IN_PROGRESS (Conv: e0f2554e-e3ac-42fe-9853-0e671f4eee4d) |
| 6 | Testing & Verification | Run unit tests and perform functional checks | M5 | PLANNED |

## Interface Contracts
### `TimelinePresentationContext`
- View-level variables and states:
  - `subtitles: [SubtitleSegment]` or similar
  - `videoState`
  - `activeSubtitleID`
  - `speechRanges`
  - and others identified during exploration.

### `TimelineInteractionCallbacks`
- Closure event handlers:
  - `onTouchSelectSubtitleSegment`
  - `onSelectSubtitleSegment`
  - and others identified during exploration.
