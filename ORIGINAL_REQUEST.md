# Original User Request

## Initial Request — 2026-06-08T06:52:29Z

Refactor the Taption iOS timeline view components to resolve SwiftUI prop drilling and organize the layout and interaction logic cleanly into shared contexts.

Working directory: /Users/u_mo_c/Documents/taption/ios
Integrity mode: development

## Requirements

### R1. Context Packaging Structs
Create `TimelineContexts.swift` containing:
- `TimelinePresentationContext`: Groups all view variables and states (e.g. subtitles, videoState, activeSubtitleID, speechRanges).
- `TimelineInteractionCallbacks`: Groups all event handler closures (e.g. onTouchSelectSubtitleSegment, onSelectSubtitleSegment).

### R2. Refactor VideoTimelinePanels.swift
Refactor `SubtitleSegmentsPanelView` to accept `context` and `callbacks` instead of individual 67 parameters. Update body elements and helper methods to reference the grouped context properties.

### R3. Refactor SubtitleFrameTrackView.swift
Refactor `SubtitleFrameTrackView` and its layout extension in `SubtitleFrameTrackView+Layout.swift` to use `context` and `callbacks`. Clean up parameter lists and initializer dependencies.

### R4. Update Widgets Initialization and Verify Build
Update `EditorCanvasView+Widgets.swift` to construct and pass `TimelinePresentationContext` and `TimelineInteractionCallbacks` instances. Verify that the app compiles and all unit tests pass.

## Acceptance Criteria

### Compilation Integrity
- [ ] Code builds successfully with zero compiler errors.
- [ ] Compilation warnings are kept minimal, introducing no new unused variables or regressions.

### Functional Verification
- [ ] `DeviceResourceManagerTests` passes successfully.
- [ ] No functional regression is observed on the editor timeline panels (zoom, scroll, panning, dragging segment boundaries, editing text).
