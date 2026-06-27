# Handoff Report — Subtitle Move Drag Scaling Workflow Reduction

## 1. Observation
- The user wishes to drastically simplify the subtitle segment move workflow on the timeline track:
  - Keep ONLY the arrow handle long-press gesture path ("화살표 꾹 눌러 노란 상태").
  - Deactivate all other move entry methods (direct body drag and body long-press).
  - Deactivate live neighbor shifting/reordering previews during the dragging session.
  - Make the yellow preview insertion box follow the snapped vertical red dashed snap target line directly.
- Standard segment move gestures currently reside in:
  - `SegmentTimelineBlockView+Gestures.swift` (`segmentBodyGesture`, `segmentLongPressMergeGesture`).
  - `SubtitleFrameTrackView.swift` (determines gesture configurations and triggers).
  - `SubtitleFrameTrackGestureManager+Drag.swift` (updates coordinates and previews during arrow dragging).

## 2. Logic Chain
1. **Entry Path Deactivation (Locking)**:
   - Force `allowsBodyDrag = false` and `allowsLongPressMove = false` in `SubtitleFrameTrackView.swift`.
   - This cleanly disables direct body dragging (`segmentBodyGesture`) and long-press merge/move on the segment body (`segmentLongPressMergeGesture`).
2. **Exclusively Retain Arrow Handle Long-Press Path**:
   - Arrow handle dragging/long-press behavior is implemented in `SubtitleBoundaryArrowHandleView` (`TimelineDiamondHandleView.swift`) and routes to `.singleEdgeMove`. This is preserved as the only entry method.
3. **Anchor Yellow Box to Red Dashed snap line**:
   - During `.singleEdgeMove`, neighbor segments do not slide around because `boundaryDragPreviewFrameRanges` is not scheduled on screen.
   - However, the yellow insertion box (`segmentMoveInsertionCursorRange`) jumps/flickers because it relies on the reorder packing preview calculations (`previewFrameRanges[segmentID]`).
   - To make it follow the red dashed line (snapped target frame `previewTargetFrame` / `adjustedTargetFrame`) directly:
     - Anchor the box start/end frame directly to `previewTargetFrame` based on the dragged edge:
       - For `edge == .start`: `startFrame = previewTargetFrame`, `endFrame = previewTargetFrame + duration`.
       - For `edge == .end`: `startFrame = previewTargetFrame - duration`, `endFrame = previewTargetFrame`.
     - This stabilizes the yellow box's movement and anchors it to the red dashed guidelines.

## 3. Caveats
- Since this is a support-review-only task, no changes have been applied to the codebase.
- Physical reordering and timeline segment list updates will still correctly execute when the user releases the drag gesture (handled by `callbacks?.onFinishSubtitleBoundaryDrag`).

## 4. Conclusion
- Paths to lock/deactivate have been clearly mapped out.
- Safe preview box calculations have been formulated to snap aligned with the red snapped guidelines.
- Ready for Dex review.

**DEX_REVIEW_READY**

## 5. Verification Method
- Execute tests:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
  ```
