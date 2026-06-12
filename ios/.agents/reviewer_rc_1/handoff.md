# Release Candidate Review Report (handoff.md)

## Observation
We reviewed the local ahead commits (`af7768bd`, `d08466dd`, and `54dc6700`) and the current clean workspace status. The implementation covers:
1. **AV1 playback/HEVC export separation**: Direct playback of AV1 files without generating compatibility HEVC proxy files. Export is forced to use HEVC pipeline presets.
2. **Single-gap overwrite popup suppression**: Raw release finger position is prioritized over smoothed magnet snap targets to prevent stale merge proposals.
3. **Keyboard / floating editor behavior**: Removed bottom padding on the timeline panel; replaced with frame-level coordinate shifts.
4. **singleEdgeMove / body move timeline shifts**:Pushes neighboring segments using `pushLeft`/`pushRight` inside `resolvedFrameMove`.
5. **Release version surfaces**: AppVersion updated to `"01.00.01"`.

---

## Logic Chain & Release-Blocking Risks

We identified **3 critical release-blocking risks** that must be resolved before release:

### 1. [Blocker] Keyboard Lift Layout Separation Mismatch
- **Observation & Mechanism**:
  - `EditorCanvasView+Widgets.swift` removes `.padding(.bottom, ...)` from the `.subtitleSegments` panel case. Instead, it computes a lifted frame via `subtitleSegmentsWidgetFrame(...)`.
  - However, in `EditorCanvasView.swift`, the `specs` array passed to `EditorWidgetHostView(specs: specs)` remains **unmodified**.
  - Since `EditorWidgetHostView` positions the `SubtitleSegmentsPanelView` using the unmodified frames in `specs`, the timeline tracks stay at their static bottom position under the software keyboard.
  - Meanwhile, `TimelinePlayheadOverlayView` and overlay hit-tests use `subtitleSegmentsWidgetFrame`, which returns the **lifted** frame.
  - **Result**: The playhead line and overlay dragging handles float up by `keyboardHeight` in empty space, while the actual subtitle tracks and segments stay below at the bottom, creating a major visual and hit-testing misalignment.
- **Safe Small Fix**:
  - In `EditorCanvasView.swift`, adjust the `specs` array mapping before passing it to `EditorWidgetHostView`, ensuring `.subtitleSegments` frame is replaced by the lifted frame returned from `subtitleSegmentsWidgetFrame(...)`:
    ```swift
    let specs = EditorWidgetLayoutBuilder.specs(...)
    let adjustedSpecs = specs.map { spec -> EditorWidgetSpec in
        if spec.kind == .subtitleSegments,
           let lifted = subtitleSegmentsWidgetFrame(from: [spec], topReservedHeight: topReservedHeight) {
            return EditorWidgetSpec(
                kind: spec.kind,
                frame: lifted,
                opacity: spec.opacity,
                allowsHitTesting: spec.allowsHitTesting,
                accessibilityHidden: spec.accessibilityHidden
            )
        }
        return spec
    }
    ```
    Pass `adjustedSpecs` to both `EditorWidgetHostView` and overlays.

### 2. [Blocker] singleEdgeMove / Body Move Gap Compression Regression
- **Observation & Mechanism**:
  - In `SubtitleBoundaryAdjustment+Paired.swift`'s `resolvedFrameMove` (body move), the neighboring segments are shifted using the `pushLeft` and `pushRight` helper functions.
  - However, inside `pushLeft` and `pushRight` (defined in `SubtitleBoundaryAdjustment+Common.swift`), the loop applies the minimum frames constraint `minFrames = max(1, minimumFrames)` (3 frames at 30fps) to **all** segments, including virtual gap segments (`isGap == true`).
  - **Result**: When a segment is pushed, any virtual gap segment in the path is forced to expand to at least 3 frames, squeezing the adjacent actual subtitle segments below their minimum 3-frame capacity (to 1 or 0 frames), corrupting the timeline data.
- **Safe Small Fix**:
  - In `pushLeft` and `pushRight` inside `SubtitleBoundaryAdjustment+Common.swift`, check if the segment is a gap, and allow it to compress to 0:
    ```swift
    // For pushLeft
    let endFrame = boundary
    let effectiveMin = segment.isGap ? 0 : minFrames
    let startFrame = min(range.startFrame, max(0, endFrame - effectiveMin))

    // For pushRight
    let startFrame = boundary
    let effectiveMin = segment.isGap ? 0 : minFrames
    let endFrame = max(range.endFrame, startFrame + effectiveMin)
    ```

### 3. [Blocker] Hardcoded Version Checksum Test Failure
- **Observation & Mechanism**:
  - `AppVersion.swift` defines `current = "01.00.01"`.
  - However, `TaptionTests.swift` still asserts:
    ```swift
    #expect(AppVersion.current == "01.00.00")
    #expect(AppVersion.releaseTag == "v01.00.00")
    #expect(AppVersion.documentVersion == "01.00.00-ios")
    ```
  - **Result**: These assertions fail during test execution, causing build/test suite failures.
- **Safe Small Fix**:
  - Update `TaptionTests.swift` to match `"01.00.01"` and `"v01.00.01"`.

### 4. [Info] AV1 Playback Limit on Legacy Hardware
- **Observation & Mechanism**:
  - Removing the HEVC playback proxy means older iPads without hardware AV1 decoders (M1/M2 or older) will show a black screen during AV1 playback.
  - This is an accepted design constraint as the user requested: *"AV1 preview/playback must use the original AV1 asset directly, no compatibility HEVC proxy replacement."*

---

## Caveats
- Since Xcode database lock issues occur when concurrent builds run in DerivedData, a custom `-derivedDataPath /tmp/taption-build` must be used for CLI unit testing.

---

## Dex Resolution
Dex reviewed the three reported blockers and applied localized release fixes:
- The subtitle segment widget frame is now lifted at the host spec level while preserving the internal raw layout inputs needed by overlays and hit testing.
- Gap rows can now compress to zero frames during `pushLeft` / `pushRight`, preventing body-move pushes from inflating virtual gaps and crushing real subtitles.
- Version assertions now match `01.00.01`, and the project build number is aligned to `26`.

## Conclusion & Action Item
The release-blocking review findings have been addressed by Dex. The release candidate can proceed after the final focused tests, generic iOS build, commit, push, TestFlight archive/upload, and connected iPad install complete successfully.

## Verification Method (Must-Run Tests)
Run the following unit test target to verify the timeline and model logic:
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -derivedDataPath /tmp/taption-build -quiet
```
