# Handoff Report — Sentinel (Taption Hotfixes Analysis)

## 1. Observation
We have completed a comprehensive static codebase analysis and review of the 5 hotfix items:
1. **Silence-Including Overwrite Error Subtitle**: Overwriting/merging/deleting subtitles when silence (gap) segments are involved fails with errors.
2. **Segment Edit Keyboard Lift**: The software keyboard obscures the text field in the `.subtitleEditor` panel during editing.
3. **Subtitle-Editor Floating Up/Down Ending Edit Mode**: Under what conditions floating buttons (`<<`/`>>`) or playhead moves terminate editing mode.
4. **AV1 Playback vs Export Parity**: Playing AV1 video assets directly for preview while maintaining HEVC/H.265 requirements on export.
5. **Arrow Long-Press Move Original-Length Preview**: Displaying the segment's original length bounds visually during moves.

## 2. Logic Chain
- **Silence Overwrite**:
  - The functions `deleteCoveredSubtitleSegment(_:)` (lines 175-181) and `deleteSubtitleMergeProposal(_:)` (line 230) in `ContentViewModel+SubtitleMerge.swift` contain guards requiring at least one non-gap segment in the deleted/covered collection (`!$0.isGap` filters).
  - Similarly, `orderedRealSubtitleSegments(withIDs:)` in `ContentViewModel+Import.swift` filters out gaps, reducing the selected segment count to under 2 for gap-only operations.
  - Snapping checks in `isBoundaryAttached(...)` in `SubtitleBoundaryAdjustment+Common.swift` explicitly reject gap boundaries.
- **Keyboard Lift**:
  - `ignoresKeyboard` is toggled to true during text focus (`KeyboardNavigationOverlayPolicy.swift`). This disables native safe area keyboard avoidance for the entire canvas.
  - Manual bottom padding is applied via `subtitleSegmentsKeyboardLiftInset` in `EditorCanvasView+Widgets.swift` to the `.timeline` layout wrapper, but the `.subtitleEditor` (editor panel) layout wrapper has no padding adjustments, leaving it obscured.
- **Floating Focus & Dismissal**:
  - Floating buttons shift focus using focus transition routines in `EditorCanvasView+Keyboard.swift` (`moveToPreviousSegment()`/`moveToNextSegment()`).
  - Keyboard dismissal during these rapid focus transfers is prevented by `isKeyboardRetentionActive` and a hidden `KeyboardRetentionUITextField` in `EditorTextInputNavigationController.swift`.
  - Touches on the playhead and timeline do not dismiss editing because `shouldConsumeTouchForEditingDismiss` in `TimelineTrackpadGesturePolicy.swift` is set to `false`.
- **AV1 Playback/Export**:
  - AV1 files are intercepted in `VideoCompatibilityPlaybackPipeline.swift` and transcoded to HEVC compatibility proxies because `requiresCompatibilityProxy` returns `true` for AV1 in `BurnedSubtitleVideoEncodingPolicy.swift`.
  - Setting `requiresCompatibilityProxy` to `false` for AV1 bypasses proxy transcoding and uses the original AV1 asset directly. Keep `prefersHEVCPipeline` set to `true` to guarantee HEVC output for burning subtitles and exporting.
- **Arrow Move Preview**:
  - Move-mode original length is maintained in `updateSegmentMove(...)` in `SubtitleFrameTrackGestureManager+Move.swift` by copying the segment's original boundary range back into `previewFrameRanges`.
  - The actual move animation is rendered via translation offset (`bodyMoveVisualOffsetX` in `SegmentTimelineBlockView.swift`), leaving the layout width untouched.

## 3. Caveats
- Bypassing gap filters in the merge/delete pipeline requires verification that renumbering and gap-merging do not introduce timeline overlaps.
- AV1 playback capability depends on target iOS hardware decoding support; older chips will fall back to black preview, which is expected native behavior.

## 4. Conclusion
The codebase possesses the infrastructure to support all requested hotfix behaviors. Implementing them requires minor adjustments to segment filtering rules, adding keyboard lift insets to the editor panel wrapper, and decoupling proxy playback requirements from the export pipeline.

## 5. Verification Method
- Static codebase review of the resolved files: `ContentViewModel+SubtitleMerge.swift`, `EditorCanvasView+Widgets.swift`, `BurnedSubtitleVideoEncodingPolicy.swift`, etc.
- Run focused Xcode Unit Test suites:
  - `SubtitleTimelineRowsTests`
  - `ContentViewModelTests`
  - `TimelineTrackpadGesturePolicyTests`
  - `BurnedSubtitleVideoEncodingPolicyTests`
