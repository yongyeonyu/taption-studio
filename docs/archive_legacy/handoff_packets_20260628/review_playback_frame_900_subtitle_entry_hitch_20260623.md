# Handoff Report — Playback Frame 900 Subtitle Entry Hitch Review

- **Date**: 2026-06-23
- **Author**: Antigravity (Jammini bounded support delegate)
- **Roles Involved**: 서린 (QA & False-Confidence Guard), 한결 (Architecture & Logic), 유진 (Interaction Clarity)
- **Status**: DONE (Review-only analysis packet, no code modifications applied)

---

## 1. Context & Observation
During the 60-second playback performance metrics run on the default Metal candidate, a significant frame-drop spike occurred precisely around frame `900`–`905`:
- **11-inch M4 Simulator**: Missed 4 frames (`anchor_frame=902`).
- **13-inch M5 Simulator**: Missed 10 frames (`anchor_frame=905`, delay of `163.34ms`).

The test SRT fixture starts its first real caption at frame `900` (transitioning from a long silence segment where `activeSubtitleText` was empty `""`). This indicates that the hitch is directly tied to the layout invalidation and state publishing cost during active subtitle entry, rather than a steady-state Metal draw overhead.

---

## 2. Root Cause Analysis & Architectural Bottlenecks

### A. StyledSubtitleTextView & GeometryReader Preference Loop (Primary Render Bottleneck)
In `StyledSubtitleTextView.swift` (lines 87–100):
- Individual text lines use `GeometryReader` to report their layout width back via `SubtitleLineWidthPreferenceKey`:
  ```swift
  .background(
      GeometryReader { proxy in
          Color.clear.preference(
              key: SubtitleLineWidthPreferenceKey.self,
              value: [line.index: proxy.size.width]
          )
      }
  )
  ```
- The view observes this preference change to update a local `@State var measuredLineWidths: [Int: CGFloat]`:
  ```swift
  .onPreferenceChange(SubtitleLineWidthPreferenceKey.self) { nextWidths in
      measuredLineWidths = nextWidths
  }
  ```
- **The Loop**: When the active subtitle text changes from `""` to `"Hello World"` at frame 900:
  1. The new view hierarchy is mounted.
  2. `GeometryReader` computes line widths and pushes the preference values up the hierarchy.
  3. The `.onPreferenceChange` block modifies `@State measuredLineWidths`.
  4. This state mutation invalidates the view and forces a second-pass layout/render cycle in the same frame.
- This **2-pass render cycle** blocks the main thread precisely on the frame of subtitle entry.

### B. SelectedSubtitleID State Mutation & Broadcast
In `ContentViewModel+Playback.swift` (lines 359–362):
```swift
let selectionID = selectionIDForPlaybackSync(nextID: nextID, currentFrame: currentFrame)
if selectedSubtitleID != selectionID {
    selectedSubtitleID = selectionID
}
```
- During playback, if the playhead transitions to a new subtitle block, the model synchronizes `selectedSubtitleID` with `activeSubtitleID` (unless overridden).
- Mutating `@Published var selectedSubtitleID` causes SwiftUI to invalidate any view tracking the view model, triggering deep recalculations for the entire `EditorCanvasView`, `SubtitleEditorPanelView`, and timeline highlight states in the exact same frame as the video text update.

---

## 3. Minimal Patch Candidates (UI/UX Invariant)

### Candidate 1: Conditional GeometryReader Guard (Lowest Risk)
- **Concept**: Only mount the `GeometryReader` and evaluate line preferences when background fit mode is explicitly enabled (`backgroundWidthMode == .fit`).
- **Proposed Seam**:
  ```swift
  @ViewBuilder
  private func subtitleLine(_ line: SpeakerDecoratedTextLine, settings: SubtitleStyleSettings) -> some View {
      let content = Text(line.text)...
      if usesFitBackgroundWidth {
          content.background(
              GeometryReader { proxy in
                  Color.clear.preference(...)
              }
          )
      } else {
          content
      }
  }
  ```
- **Benefit**: Completely eliminates the 2-pass preference mutation cycle for default styles where background-fit is not active or backgrounds are disabled.

### Candidate 2: Playback-locked selectedSubtitleID Publishing
- **Concept**: Prevent redundant or immediate `selectedSubtitleID` changes during active playback.
- **Proposed Seam**: In `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`, if `isPlaying` is true, avoid setting `selectedSubtitleID` unless it is strictly necessary to keep the focus (or debounce the selection sync). Alternatively, let the subtitle list highlights follow `activeSubtitleID` without synchronizing the edit selection pointer.

### Candidate 3: Subtitle Text Animation Transaction Stripping
- **Concept**: When updating the `activeSubtitleText` string, wrap the state update in a transaction that explicitly disables animations.
- **Proposed Seam**: In `VideoPlayerPanelView.swift`, apply `.transaction { $0.disablesAnimations = true }` or enclose the text update in `withTransaction` to prevent SwiftUI from propagating layout interpolation animations to adjacent components on text entry.

---

## 4. False-Confidence & Verification Risks (QA Perspective)

> [!WARNING]
> **False-Confidence Risk (Silent Player vs. AVPlayer Thread Contention)**
> In automated UI test profiles, if the player is mock-disabled (`AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`), the UI loop runs without AVPlayer decoding thread contention. This can mask layout hitches because the CPU has extra headroom. However, on a real iPad running 4K H.264/HEVC decoding, thread starvation on the main runloop will amplify this 2-pass preference layout bottleneck, making it feel worse than the tests report.

- **Mitigation**: Performance gates must be measured with `AISS_DISABLE_PLAYER_FOR_UI_TESTS=0` enabled under typical video loads.
- **Visual Regression Risk**: Changing the `GeometryReader` implementation or bypassing width measurements might lead to background clipping issues for multi-line subtitles. Verification must include snapshot regression tests covering:
  - Long multi-line text with `.fit` backgrounds.
  - Multi-line text with custom line spacings.
  - Right-to-left and mixed-language string layout boundaries.
