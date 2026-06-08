# Analysis: Refactoring Timeline View Components to Resolve Prop Drilling

## Summary
The timeline components `SubtitleSegmentsPanelView` and `SubtitleFrameTrackView` are experiencing severe prop drilling, passing nearly 100 properties (including state variables, bindings, and closures) down the view hierarchy. This report identifies all parameters that should be consolidated, proposes structural definitions for `TimelinePresentationContext` and `TimelineInteractionCallbacks`, and provides details on component initialization and layout.

---

## 1. Parameters of `SubtitleSegmentsPanelView`
Located in: `ios/Taption/UI/Release/VideoTimelinePanels.swift` (lines 10 to 105)

### Read-Only States / Configs
- `subtitles: [SubtitleSegment]`
- `videoState: VideoPresentationState`
- `timelineTotalFrames: Int`
- `isVideoLoaded: Bool`
- `isPremiumActive: Bool`
- `isBetaMode: Bool`
- `activeSubtitleID: UUID?`
- `selectedSubtitleID: UUID?`
- `overlappingSubtitleIDs: Set<UUID>`
- `unsavedSubtitleChanges: SubtitleUnsavedChangeSet`
- `selectionFocusToken: String?`
- `navigationFocusFrame: Int?`
- `isPlaying: Bool`
- `isSelectedSubtitleLoopPlaybackActive: Bool`
- `editingSubtitleID: UUID?`
- `splitPreview: SubtitleSegmentSplitPreview?`
- `subtitleSplitDraft: SubtitleSplitDraftState?`
- `silencePlayheadAddDraft: SilencePlayheadAddDraftState?`
- `subtitleMergeProposal: SubtitleSegmentMergeProposal?`
- `subtitleSelectionActionState: SubtitleSegmentSelectionActionState?`
- `subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?`
- `playheadVisualState: PlayheadVisualState`
- `showsPlayheadLine: Bool`
- `trackpadSliceVisualOffsetY: CGFloat`
- `voiceScriptState: VoiceScriptAuthoringState`
- `speechRanges: [WaveformSpeechRange]`
- `forceTrackpadPlayheadMovementMode: Bool`
- `isVoiceInputPanelVisible: Bool`
- `isVoiceInputBoundaryPanelVisible: Bool`
- `voiceInputBoundaryDraft: VoiceInputBoundaryDraftState`
- `voiceInputMenuState: VoiceInputMenuState`
- `voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?`
- `voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?`
- `keyboardNavigationController: EditorTextInputNavigationController`

### Bindings (to be stored as `Binding<T>`)
- `zoomState: TimelineZoomState` (Binding)
- `viewportState: TimelineViewportState` (Binding)

### Callbacks / Event Handlers
- `onTouchSelectSubtitleSegment: (UUID) -> Void`
- `onSelectSubtitleSegment: (UUID, Int?) -> Void`
- `onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void`
- `onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void`
- `onBeginSubtitleTextEditing: (UUID) -> Void`
- `onEditSubtitleText: (UUID, String) -> Void`
- `onTimelineTextFocusChanged: (UUID, Bool) -> Void`
- `onRequestSubtitleSplit: (UUID, Int) -> Void`
- `onCancelSubtitleSplit: () -> Void`
- `onSubtitleSplitCursorChanged: (Int) -> Void`
- `onConfirmSubtitleSplit: (String, String) -> Void`
- `onCancelSilencePlayheadAdd: () -> Void`
- `onConfirmSilencePlayheadAdd: (SilencePlayheadAddDirection) -> Void`
- `onCancelSubtitleMergeProposal: () -> Void`
- `onConfirmSubtitleMerge: () -> Void`
- `onConfirmSubtitleOverwrite: () -> Void`
- `onConfirmDeleteSubtitleMergeProposal: () -> Void`
- `onCancelSubtitleSelectionAction: () -> Void`
- `onConfirmSubtitleSelectionMerge: () -> Void`
- `onConfirmSubtitleSelectionOverwrite: () -> Void`
- `onConfirmDeleteSubtitleSelection: () -> Void`
- `onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void`
- `onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void`
- `onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void`
- `onCancelSubtitleBoundaryDrag: () -> Void`
- `onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void`
- `onCancelSubtitleSelectionMove: () -> Void`
- `onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void`
- `onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void`
- `onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void`
- `onBeginSubtitleSegmentMove: (UUID) -> Void`
- `onFinishSubtitleSegmentMove: (UUID, Int) -> Void`
- `onAssignNextSpeaker: (UUID) -> Void`
- `onScrubToFrame: (Int, Bool) -> Void`
- `onTogglePlayback: () -> Void`
- `onToggleSelectedSubtitleLoopPlayback: () -> Void`
- `onSelectPreviousVoiceScriptSegment: () -> Void`
- `onSelectNextVoiceScriptSegment: () -> Void`
- `onRestartVoiceScriptRecording: () -> Void`
- `onToggleVoiceScriptRecording: () -> Void`
- `onFocusViewportCenterFrame: (Int, Bool) -> Void`
- `onTrackpadTouchShouldDismissEditing: () -> Bool`
- `onTrackpadDoubleTap: () -> Void`
- `onTrackpadTwoFingerSliceTriggered: () -> Void`
- `onTrackpadTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void`
- `onTrackpadPlayheadScrubToFrame: (Int, Bool) -> Void`
- `onTrackpadPlayheadMovementModeChanged: (Bool) -> Void`
- `onUserNavigationStarted: () -> Void`
- `onOpenVideoFromVoicePanel: () -> Void`
- `onMarkVoiceInputBoundaryStart: () -> Void`
- `onStartVoiceInputLiveVADPanel: () -> Void`
- `onStartVoiceInputLiveVADCapture: () -> Void`
- `onStopVoiceInputLiveVADCapture: () -> Void`
- `onStartVoiceScriptAuthoringFromPanel: () -> Void`
- `onCreateTemporaryVoiceInputSegment: () -> Void`
- `onStartVoiceInputSpeechSession: () -> Void`
- `onStopVoiceInputSpeechSession: () -> Void`
- `onConfirmVoiceInputSpeechSession: () -> Void`
- `onCancelVoiceInputPanels: () -> Void`

---

## 2. Parameters of `SubtitleFrameTrackView`
Located in: `ios/Taption/UI/Release/SubtitleFrameTrackView.swift` (lines 5 to 54)

All parameters of `SubtitleFrameTrackView` are direct subsets of the props passed to `SubtitleSegmentsPanelView`. By using the context objects `TimelinePresentationContext` and `TimelineInteractionCallbacks`, we will be able to replace the entire 50+ list of parameters on this sub-view with just two parameters (or environment objects, though passing structs is more explicit and safer).

### Layout Methods
The layout extension is located in: `ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift`
It contains methods like:
- `inferredTotalFrames(for:fps:)`
- `focusedCenterFrame(in:totalFrames:)`
- `overlappingIDsForBlocks(_:fps:constrainedTo:)`
- `changedSegmentIDs(sourceFrameRanges:previewFrameRanges:)`
- `resolveTrackSegmentSelectionState(anchorSegmentID:targetFrame:resolutionContext:)`
- `segmentIDForLocation(_:in:layout:totalFrames:segmentCenterY:segmentBlockHeight:)`
- `segmentForLocation(_:in:layout:totalFrames:segmentCenterY:segmentBlockHeight:)`
- `segmentIDForFrame(_:in:totalFrames:segmentCenterY:segmentBlockHeight:locationY:)`
- `pinnedSegmentIDs()`
- `timelineBlocks(for:totalFrames:fps:frameRanges:)`
- `revealMovingSegment(targetStartFrame:durationFrames:totalFrames:layout:)`

Many of these layout methods read fields like `selectionFocusToken`, `navigationFocusFrame`, `selectedSubtitleID`, `activeSubtitleID`, `editingSubtitleID`, `subtitles`, and `videoState`. By passing the `TimelinePresentationContext` to layout methods or having the view access them via the context struct, we can simplify their signatures significantly.

---

## 3. Initialization in `EditorCanvasView+Widgets.swift`
Located in: `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift` (lines 289 to 400)

Under `widgetView(for kind: EditorWidgetKind, ...)` case `.subtitleSegments:`, the `SubtitleSegmentsPanelView` is instantiated and matches all properties of the state variables present in `EditorCanvasView` or `ContentViewModel`.
When refactoring, this initialization will become:
```swift
let context = TimelinePresentationContext(
    subtitles: timelineSubtitles,
    videoState: videoState,
    timelineTotalFrames: timelineTotalFrames,
    isVideoLoaded: isVideoLoaded,
    isPremiumActive: isPremiumActive,
    isBetaMode: surfaceMode == .beta,
    activeSubtitleID: activeSubtitleID,
    selectedSubtitleID: selectedSubtitleID,
    overlappingSubtitleIDs: overlappingSubtitleIDs,
    unsavedSubtitleChanges: unsavedSubtitleChanges,
    selectionFocusToken: timelineSelectionFocusToken,
    navigationFocusFrame: timelineNavigationFocusFrame,
    isPlaying: isPlaying,
    isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
    editingSubtitleID: editingTimelineSubtitleID,
    splitPreview: pendingSubtitleSplitDraft?.preview,
    subtitleSplitDraft: pendingSubtitleSplitDraft,
    silencePlayheadAddDraft: pendingSilencePlayheadAddDraft,
    subtitleMergeProposal: pendingSubtitleMergeProposal,
    subtitleSelectionActionState: pendingSubtitleSelectionAction,
    subtitleSelectionMoveState: activeSubtitleSelectionMove,
    playheadVisualState: currentPlayheadVisualState,
    showsPlayheadLine: !isPlayheadSliceDragActive,
    trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
    voiceScriptState: voiceScriptState,
    speechRanges: waveformSpeechRanges,
    forceTrackpadPlayheadMovementMode: KeyboardConfig.shared.forcePlayheadMovementLock,
    isVoiceInputPanelVisible: isVoiceInputPanelVisible,
    isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
    voiceInputBoundaryDraft: voiceInputBoundaryDraft,
    voiceInputMenuState: voiceInputMenuState,
    voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
    voiceInputSpeechSessionState: voiceInputSpeechSessionState,
    keyboardNavigationController: textInputNavigationController,
    zoomState: $timelineZoomState,
    viewportState: $timelineViewportState
)

let callbacks = TimelineInteractionCallbacks(
    onTouchSelectSubtitleSegment: touchSelectTimelineSubtitleSegment,
    onSelectSubtitleSegment: selectTimelineSubtitleSegment,
    onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
    onRequestSilencePlayheadAdd: requestSilencePlayheadAdd,
    onBeginSubtitleTextEditing: beginTimelineSubtitleTextEditing,
    onEditSubtitleText: onEditSubtitleText,
    onTimelineTextFocusChanged: handleTimelineTextFocusChanged,
    onRequestSubtitleSplit: requestSubtitleSplit,
    onCancelSubtitleSplit: cancelSubtitleSplitPopup,
    onSubtitleSplitCursorChanged: updateSubtitleSplitCursor,
    onConfirmSubtitleSplit: confirmSubtitleSplit,
    onCancelSilencePlayheadAdd: cancelSilencePlayheadAddPopup,
    onConfirmSilencePlayheadAdd: confirmSilencePlayheadAdd,
    onCancelSubtitleMergeProposal: cancelSubtitleMergeProposalPopup,
    onConfirmSubtitleMerge: confirmSubtitleMergeProposal,
    onConfirmSubtitleOverwrite: confirmSubtitleOverwriteProposal,
    onConfirmDeleteSubtitleMergeProposal: confirmDeleteSubtitleMergeProposal,
    onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
    onConfirmSubtitleSelectionMerge: confirmSubtitleSelectionMerge,
    onConfirmSubtitleSelectionOverwrite: confirmSubtitleSelectionOverwrite,
    onConfirmDeleteSubtitleSelection: confirmDeleteSubtitleSelection,
    onRequestSubtitleSelectionActionFromDrag: requestSubtitleSelectionAction,
    onBeginSubtitleBoundaryDrag: onBeginSubtitleBoundaryDrag,
    onFinishSubtitleBoundaryDrag: onFinishSubtitleBoundaryDrag,
    onCancelSubtitleBoundaryDrag: onCancelSubtitleBoundaryDrag,
    onRequestSubtitleMergeProposal: requestSubtitleMergeProposal,
    onCancelSubtitleSelectionMove: cancelSubtitleSelectionMove,
    onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
    onUpdateSubtitleSelectionMove: onUpdateSubtitleSelectionMove,
    onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
    onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
    onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
    onAssignNextSpeaker: { segmentID in
        onAssignNextSpeaker(segmentID, nil, nil)
    },
    onScrubToFrame: scrubGlobalCanvasTimelineNavigation,
    onTogglePlayback: onTogglePlayback,
    onToggleSelectedSubtitleLoopPlayback: onToggleSelectedSubtitleLoopPlayback,
    onSelectPreviousVoiceScriptSegment: onSelectPreviousVoiceScriptSegment,
    onSelectNextVoiceScriptSegment: onSelectNextVoiceScriptSegment,
    onRestartVoiceScriptRecording: {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        onRestartVoiceScriptRecording()
    },
    onToggleVoiceScriptRecording: {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        onToggleVoiceScriptRecording()
    },
    onFocusViewportCenterFrame: scrubGlobalCanvasTimelineNavigation,
    onTrackpadTouchShouldDismissEditing: endInlineTextEditingForTouchWidgetTouch,
    onTrackpadDoubleTap: beginTrackpadSubtitleTextEditing,
    onTrackpadTwoFingerSliceTriggered: requestTrackpadTwoFingerSlice,
    onTrackpadTwoFingerSliceVisualOffsetChanged: updateTrackpadSliceVisualOffset,
    onTrackpadPlayheadScrubToFrame: scrubTrackpadPlayheadTimelineNavigation,
    onTrackpadPlayheadMovementModeChanged: { isPlayheadMovementVisualActive = $0 },
    onUserNavigationStarted: handleTimelineUserNavigationStarted,
    onOpenVideoFromVoicePanel: openVideoFromVoicePanel,
    onMarkVoiceInputBoundaryStart: markVoiceInputBoundaryStart,
    onStartVoiceInputLiveVADPanel: presentVoiceInputLiveVADPanel,
    onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADSession,
    onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADSession,
    onStartVoiceScriptAuthoringFromPanel: startVoiceScriptAuthoringFromVoicePanel,
    onCreateTemporaryVoiceInputSegment: createTemporaryVoiceInputSegment,
    onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
    onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
    onConfirmVoiceInputSpeechSession: onConfirmVoiceInputSpeechSession,
    onCancelVoiceInputPanels: cancelVoiceInputPanels
)

SubtitleSegmentsPanelView(context: context, callbacks: callbacks)
```

---

## 4. Best Location for `TimelineContexts.swift`
The best location is **`ios/Taption/UI/Release/TimelineContexts.swift`**.
- It is located in the same directory as the target views (`VideoTimelinePanels.swift`, `SubtitleFrameTrackView.swift`).
- Putting it there ensures all release UI files can access it without module boundary problems, and keeps timeline-related domain objects grouped together.

---

## 5. Verification Commands and Results
- **Command used to build & test baseline:**
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/DeviceResourceManagerTests
  ```
- **Results:**
  - Build Succeeded
  - Executed 3 tests, with 0 failures:
    - `allCurrentFeatureFlagsStaySupportedOnCurrentDeploymentTarget()`: **Passed**
    - `lowTierProfilePrefersSmallerPreviewAndWaveformSettings()`: **Passed**
    - `highTierPadProfilePrefersLargerPreviewAndHighWaveformSettings()`: **Passed**
