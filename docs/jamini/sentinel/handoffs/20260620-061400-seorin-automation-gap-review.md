DEX_REVIEW_READY

역할: 서린 (QA Specialist)
범위: normal/edit x landscape/portrait UX automation gap review
읽은 파일:
- ios/TaptionUITests/TaptionUITests.swift

결론: Adopt.
A comprehensive coverage review was performed on all 62 UI test cases in `TaptionUITests.swift`. The current suite is heavily biased toward Landscape Keyboard retention/retrieval scenarios. We have identified 5 high-risk UI test candidates that are currently missing.

findings (High-Risk UI Test Candidates):
1. **Normal Portrait Mode Playback Auto-Scroll Test**:
   - *Scenario*: During playback in Normal Portrait mode, selection must follow the playhead, and the subtitle panel must automatically scroll to center the active card.
   - *Risk*: Current tests only cover landscape scrollbar drag or general layout existence. Auto-scroll centering in Portrait mode is completely unchecked.
2. **Edit Portrait Mode Keyboard Dismissal on Playback Start**:
   - *Scenario*: While editing a segment in Edit Portrait mode, starting playback (via tapping the video player or play button) must immediately dismiss the keyboard and transition focus state to normal.
   - *Risk*: A race condition in portrait orientation could cause the keyboard to remain stuck on screen while the video plays, which is a major UX blocker for smaller screens.
3. **Trackpad Pinch-to-Zoom Gesture Test (Landscape/Portrait)**:
   - *Scenario*: Simulating a two-finger pinch zoom on the trackpad view in Edit mode and asserting that the timeline viewport scales correctly without dismissing the active keyboard or creating drag/zoom layout overlap.
   - *Risk*: No UI tests cover the pinch-to-zoom scaling constraints under active text editing.
4. **Outside Tap Dismissal of Text Editing (Portrait Canvas)**:
   - *Scenario*: In Portrait Edit mode, tapping the empty video player canvas or neutral grey area should resign the keyboard and return the app to normal mode.
   - *Risk*: Tap-dismiss coordinates differ significantly in Portrait compared to Landscape; this is a prime candidate for layout-driven taps failing to dismiss text focus.
5. **Playhead Handle Swipe-Up (Silence Segment Deletion) Gesture Test**:
   - *Scenario*: Dragging the playhead over a silence segment (gap), then swiping the diamond handle upward to trigger gap deletion, and asserting that the segment is removed.
   - *Risk*: Playhead gestures are only documented in help content but lack automated UI test coverage to prevent axis collision regressions with trackpad gestures.

defer: None.
덱스 확인 포인트:
- Verify that these 5 candidates can be sequentially added to `TaptionUITests.swift` in the next QA pass.
