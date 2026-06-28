# Handoff Report — Playback Active Subtitle Transition & Scroll Publish Cost Review

- **Date**: 2026-06-23
- **Author**: Antigravity (Jammini bounded support delegate)
- **Roles Involved**: 한결 (Architecture & Logic), 서린 (QA & False-Confidence Guard), 유진 (Interaction Clarity)
- **Status**: DONE (Review-only analysis packet, no code modifications applied)

---

## 1. Executive Summary
During 11-inch/13-inch iPad Simulator 60-second playback performance profiling, a periodic frame-drop spike (outlier) was observed coinciding with the transition of the `activeSubtitleID`. This report diagnoses the root cause of these frame drops within the SwiftUI layout invalidation pipeline, identifies critical code targets, and outlines 3 safe patch candidates along with potential False-Confidence risks.

---

## 2. Root Cause Analysis
The bottleneck resides at the intersection of video playback frame publishing and the automatic list scroll response inside `SubtitleEditorPanelView.swift`.

1. **Hardcoded Animation (`animated: true`)**:
   - Inside `SubtitleEditorPanelView.swift` (lines 161–181 & 182–202), when the active playhead advances past a subtitle boundary, `activeSubtitleID` changes, triggering:
     ```swift
     .onChange(of: activeSubtitleID) { previousValue, newValue in
         ...
         scrollTo(id: newValue, animated: true, source: scrollFollowSource, proxy: proxy)
     }
     ```
   - Smooth scroll animation (`animated: true`) inside a SwiftUI `ScrollView` forces the SwiftUI layout engine to perform frame-by-frame offset interpolation, triggering heavy layout re-evaluations and redrawing calculations at 60Hz/120Hz.

2. **Main Thread Lock / Render Contention**:
   - Because video frames are actively updating the playhead position and other time widget elements simultaneously, this SwiftUI-based animation competes directly with the Metal rendering pipeline (`TimelineMetalSurfaceView`) on the Main Thread.
   - This concurrent workload exceeds the 8.33ms budget (for 120fps) or 16.67ms budget (for 60fps), manifesting as a sharp frame-drop outlier (20ms+ spike).

---

## 3. Key Targets & Code Seams

- **Primary Target 1**: `SubtitleEditorPanelView.swift` (Lines 161–202)
  - Manages `.onChange(of: activeSubtitleID)` and `.onChange(of: allowsActiveAutoScroll)`. Both invoke `scrollTo(..., animated: true)`.
- **Primary Target 2**: `SubtitleEditorScrollFollowPolicy.swift`
  - Defines `shouldAnimateSelectionFollow(source:)` which currently maps selection sources static/dynamically but does not dynamically factor in active video playback status.
- **Primary Target 3**: `ContentViewModel+Playback.swift`
  - Publishes `activeSubtitleID` changes via `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`.

---

## 4. Proposed Patch Candidates

### Candidate A: Playback-aware Animation Clamping (Recommended)
- **Implementation**: Introduce an `isPlaying: Bool` binding or property to `SubtitleEditorPanelView` (or query it from `ContentViewModel`). Override the animation parameter inside `.onChange(of: activeSubtitleID)` and auto-scroll triggers:
  ```swift
  let shouldAnimate = !isPlaying && SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(source: scrollFollowSource)
  scrollTo(id: newValue, animated: shouldAnimate, ...)
  ```
- **Rationale**: When the player is active (`isPlaying == true`), it performs instantaneous jumps (`animated: false`) which cost near-zero animation layout overhead. When the player is paused, selecting or navigating subtitles preserves the smooth transition (`animated: true`) to retain the premium feel.

### Candidate B: Viewport Proximity & Pixel Offset Threshold Guard
- **Implementation**: Calculate the target offset of the new subtitle row. If the row is already fully visible within the current viewport bounds, skip the scroll command entirely. If it is only partially obscured by a few pixels, perform a non-animated instant snap.
- **Rationale**: Completely bypasses the SwiftUI scroll engine for the majority of playhead transitions where the active row remains visible, saving massive CPU cycles.

### Candidate C: Debounced Active Subtitle Publish & Coalescing
- **Implementation**: Throttle or debounce the `activeSubtitleID` publish cycle inside `PlaybackTimelineStatePublishPolicy` by a minimum frame window (e.g., 2–3 frames or 50ms) during high-speed scrubbing/playback.
- **Rationale**: Prevents SwiftUI from receiving back-to-back layout invalidations in rapid succession, smoothing out the layout workload.

---

## 5. False-Confidence & Verification Risks (서린 & 유진 Perspective)

> [!WARNING]
> **False-Confidence risk (Performance vs. UX Quality Trade-off)**
> Disabling animations (`animated: false`) during active playback will instantly drop the frame-drop count to `0` in automated test scripts, leading to a "False Confidence" that the editor is fully optimized. However, the manual user experience will feel robotic and choppy as the list abruptly jumps from row to row without transition.

- **Mitigation**: Verification must not rely solely on `missed_frames == 0` metrics. A manual verification gate on the actual iPad is required to ensure that the abrupt snap does not cause optical disorientation during long-term editing sessions.
- **State Churn & Conflict Risk**: If the user performs a manual scroll gesture (`scrollDriver.isManualScrollActive`) while playback is active, snapping with `animated: false` could conflict with the gesture velocity, causing viewport bouncing or resetting issues. The integration tests must verify the priority of manual touch gestures.

---

## 6. Handoff Index Update Verification
This analysis has been written to the local sentinel handoffs directory. The index in `handoff.md` and the history in `docs/agent_communication/jammini_history.md` will be updated to reflect these findings.
