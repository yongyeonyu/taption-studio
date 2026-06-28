# Handoff Report — Playback Frame 900 Active Subtitle Entry Hitch Next Patch Proposal

- **Date**: 2026-06-23
- **Author**: Antigravity (Jammini bounded support delegate)
- **Roles Involved**: 한결 (Architecture & Logic), 서린 (QA & False-Confidence Guard), 유진 (Interaction Clarity)
- **Status**: DONE (Review-only analysis packet, no code modifications applied)

---

## 1. Executive Summary & Optimization Target
To resolve the frame `900`–`905` playback hitch (where SwiftUI drops 4–10 frames during transition from silence to a real caption), we target the **Active Subtitle Publish/Layout Fanout** bottleneck.

We propose a narrow, fully reversible, behavior-preserving optimization: **Playback-aware Playhead Subtitle Widget Width Measurement Bypass**. This directly eliminates the 2-pass SwiftUI layout loop triggered by `GeometryReader` preference changes when new subtitle text mounts during active video playback.

---

## 2. Root Cause & Fanout Details
Inside `TimelinePlayheadView.swift`, `PlayheadSubtitleWidget` is mounted to display the active subtitle text next to the playhead:
```swift
Text(activeSubtitleText.isEmpty ? "No Subtitle" : activeSubtitleText)
    ...
    .background(
        GeometryReader { proxy in
            Color.clear
                .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
        }
    )
```
- When the video advances past frame `900`, `activeSubtitleText` changes from `""` to `"Hello World"`.
- This causes the SwiftUI text length to change, forcing the `GeometryReader` to measure the new width and publish a new preference value.
- The parent container (`PlayheadUnifiedOverlayView`) observes this change via `.onPreferenceChange` to recalculate its boundary-clamping X-offset, mutating `@State private var measuredSubtitleWidth` which triggers a **second layout pass in the same frame**.
- This layout fanout, combined with the video player's overlay redraw, locks the main thread.

---

## 3. Proposed Next Patch: Playback-locked Static Width Cache (Target: TimelinePlayheadView.swift)

### A. The Optimization Seam
Introduce a conditional bypass in `PlayheadSubtitleWidget`'s preference dispatch using the existing `isPlaying` flag (passed from `TimelinePlayheadView`'s context):
1. **Define a Measurement Policy**:
   - When `isPlaying == true` (active playback), bypass the dynamic `GeometryReader` and return a pre-cached width or a quick estimation (e.g., character count * font size factor).
   - Alternatively, reuse the **last measured width** from the previous idle state and skip updating the preference value to prevent the layout invalidation cascade.
   - When `isPlaying == false` (idle/scrubbing), keep the original dynamic measurement fully active.

2. **Draft Implementation Sketch (Reversible & Environment-Gated)**:
   ```swift
   struct PlayheadSubtitleWidget: View {
       let activeSubtitleText: String
       let isPlaying: Bool
       let onWidthMeasured: (CGFloat) -> Void

       var body: some View {
           content
               .background(
                   Group {
                       if isPlaying {
                           Color.clear // Skip GeometryReader preference dispatch
                       } else {
                           GeometryReader { proxy in
                               Color.clear
                                   .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
                           }
                       }
                   }
               )
       }
   }
   ```

---

## 4. Risks & QA Countermeasures (서린 & 유진 Perspective)

### A. Risk Points
- **Visual Clamping Jitter (Minor Layout Shift)**:
  - If a very long subtitle text appears during playback, and we use a static estimated width instead of dynamic measurement, the playhead subtitle widget might momentarily clip or bleed past the timeline edge (under-clamped layout).
  - *Mitigation*: The estimated width function must implement a safe upper clamp. Since the playhead is mostly centered during active playback (`followsPlaybackCentered == true`), edge collision is extremely rare during continuous playback anyway.
- **State Stale Recovery**:
  - The moment playback stops, the dynamic measurement must instantly trigger to align the widget boundary with pixel-perfect accuracy for editing.
  - *Mitigation*: Ensure the transition of `isPlaying` to `false` immediately invalidates the bypass, triggering the correct width measurement.

### B. Focused Test Validation
We must verify that this optimization preserves the layout structure:
- **Unit Test**: `testTimelinePlayheadViewBypassesMeasurementDuringPlayback`
  - Injects a long mock subtitle text during simulated playback and asserts that the preference callback is not triggered, while verifying that stopping playback restores dynamic measurement callback.
- **UI Smoke Test**:
  - Run `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate` to verify the frame `900` outlier drops or is minimized, and measure p95 drop times.
