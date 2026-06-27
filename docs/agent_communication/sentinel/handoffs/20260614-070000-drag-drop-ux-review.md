# Handoff Report — Subtitle Segment Move Drag-and-Drop UX Review

## 1. Observation
A static code review was conducted to address the UX issues in the subtitle segment moving (drag-and-drop) mechanism. The scope includes:
1. **Snapping behavior**: Disabling magnet snapping globally when `enableMagnetSnapping` is off, and disabling silence gap snapping entirely during segment moves.
2. **Immediate neighbor updates**: Enabling real-time updates of adjacent/neighboring segments in the model and viewports during dragging, instead of delaying the reorder update until drag release.
3. **Viewport tracking**: Ensuring that out-of-viewport drags scroll and focus the viewport strictly on the dragged box's range, rather than scrolling to show the entire union range of all shifted segments.

## 2. Logic Chain
- **Magnet Snapping & Gaps**:
  - Unconditional suppression of gap snapping during segment movement resolves the silence gap snap issue. In `resolvedFrameMove` inside `SubtitleBoundaryAdjustment+Paired.swift`, `suppressGapCandidateSnap` can be hardcoded to `true` (or filter out `"gap"` candidates always).
  - Passing `enableMagnetSnapping: false` from the gesture manager when entering moving state disables playhead snapping.
- **Neighbor Updates**:
  - Currently, single-segment moves in `SubtitleFrameTrackGestureManager` only calculate preview frames locally and do not dispatch real-time model changes until `finishSegmentMove`.
  - Adding `onUpdateSubtitleSegmentMove: (UUID, Int) -> Void` to `SubtitleFrameTrackGestureCallbacks` and routing it back to `ContentViewModel` will allow real-time layout updates for neighbors.
- **Viewport Tracking**:
  - The viewport auto-revealing range calculation in `revealMovingSegment` gathers the bounding box of the moving segment plus all adjusted segments.
  - By passing only the moving segment's `requestedStartFrame` and its duration directly into `revealMovingSegment`, viewport tracking will lock strictly onto the dragged segment.

## 3. Caveats
- Touch translation offset calculations must be relative to global screen coordinates (or converted correctly) to avoid coordinate jump feedback loops during automatic viewport scrolling.
- Clamping is required to avoid auto-scrolling past the end of the timeline limits.

## 4. Conclusion
Minimal patch points:
1. **Silence Snap Suppress**: In `Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift` at `resolvedFrameMove`, set `let suppressGapCandidateSnap = true`.
2. **Real-time Neighbor Updates**: Define `onUpdateSubtitleSegmentMove` callback in `SubtitleFrameTrackGestureManager` and dispatch it inside `updateSegmentMove`.
3. **Targeted Viewport Focus**: In `Taption/UI/Release/SubtitleFrameTrackView.swift`, pass only the dragged segment's frame range to `revealMovingSegment`.

## 5. Verification Method
- Build check:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Run unit tests:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
  ```
