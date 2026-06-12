# Handoff Report — 2026-06-12T19:46:00Z

## Observation
We reviewed the local ahead commits and current clean tree for release-blocking risks before version 01.00.01. The review focused on the following areas:
1. AV1 direct playback/HEVC export separation.
2. Single-gap overwrite popup suppression.
3. Keyboard/floating editor behavior.
4. singleEdgeMove/body move timeline regressions.
5. Release version surfaces.

We identified three critical release-blocking risks in the codebase. Dex has since applied the corresponding localized fixes for this release candidate.

## Logic Chain & Key Findings
1. **Keyboard Lift Layout Separation Mismatch**:
   - `EditorCanvasView+Widgets.swift` calculates a lifted frame for the timeline tracks under the software keyboard, but `EditorCanvasView.swift` passes unmodified `specs` to `EditorWidgetHostView`, keeping the actual tracks static at the bottom. The playhead line and touch overlays float up, creating a visual/hit-testing split.
   - **Fix**: In `EditorCanvasView.swift`, adjust the `specs` array mapping before passing to `EditorWidgetHostView` by replacing the timeline track spec frame with the lifted frame.

2. **singleEdgeMove / Body Move Gap Compression Regression**:
   - In `SubtitleBoundaryAdjustment+Common.swift`, `pushLeft` and `pushRight` enforce `minFrames` (3 frames) for all segments. This forces virtual gap segments (`isGap == true`) to expand to at least 3 frames instead of compressing/disappearing, crushing adjacent actual subtitle segments.
   - **Fix**: Check if the segment is a gap (`segment.isGap`), and if so, set `effectiveMin = 0` instead of `minFrames` in `pushLeft`/`pushRight`.

3. **Hardcoded Version Checksum Test Failure**:
   - `AppVersion.swift` version is `"01.00.01"`, but `TaptionTests.swift` still asserts `"01.00.00"`.
   - **Fix**: Update the assertions in `TaptionTests.swift` to match `"01.00.01"`.

## Caveats
- Older iPad devices lacking a hardware AV1 decoder (e.g. M1/M2 or older) will show a black screen during direct AV1 playback, which is an accepted constraint of the direct AV1 playback instruction.

## Dex Resolution
Dex applied the localized fixes for all three findings:
1. The subtitle segment widget host spec is lifted above the software keyboard, while internal overlay geometry still uses the raw layout inputs.
2. Virtual gap segments can compress to zero frames during push-left / push-right operations.
3. Version tests now assert `01.00.01` / `v01.00.01` / `01.00.01-ios`.

## Conclusion
The three blockers identified by the review have been addressed. The release candidate can proceed once the focused tests, generic iOS build, commit, push, TestFlight archive/upload, and connected iPad install all complete successfully.

## Verification Method
Execute the unit tests using a custom derivedData path to avoid concurrent database locking:
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -derivedDataPath /tmp/taption-build -quiet
```
