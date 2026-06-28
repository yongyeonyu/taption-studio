# DEX_REVIEW_READY: Review of Subtitle Handle Visibility, Save Ad Regression, and Short Silence Gap Import Normalization (2026-06-22)

This document details the code-level diagnostics, file paths, minimal patch points, and test requirements for the three outstanding issues reviewed by agent `한결` & `서린`.

---

## 🔍 Part 1: Subtitle Handle Visibility & Grey Boundary Guide Lines

### 1. Diagnosis & Root Cause
- Deleting a subtitle segment replaces it with a silence segment (`isGap == true`).
- In [SubtitleBoundaryAdjustment+Common.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift), `isBoundaryAttached(rows:ranges:index:edge:)` explicitly returns `false` if either adjacent segment is a gap (`!rows[index - 1].isGap` and `!rows[index + 1].isGap` checks).
- In [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), diamond handle and vertical grey guide line (`DiamondGuideLineView`) rendering are gated by `blockLayout.showsStartDiamond` and `showsEndDiamond`. These values are derived from `attachedDiamondHandleKeys` populated by `attachedBoundaryHandleKeys`, which calls `isBoundaryAttached`.
- Because the start/end boundaries of real segments bordering a silence gap are treated as detached, their diamond handles and alignment guide lines disappear.
- Furthermore, under zoom-out levels (> 60 seconds), the single arrow handles (`SubtitleBoundaryArrowHandleView`) are also hidden because `showsSegmentBoundaryArrows` becomes `false`. As a result, adjacent real segments bordering a gap display **no handles at all** and **no vertical guide lines**, rendering their boundaries un-editable.

### 2. Proposed Patch Points
- **Option A (Guideline Preservation)**: Render the vertical guide lines (`DiamondGuideLineView`) for all real segment boundaries regardless of the attachment status in `SubtitleFrameTrackView.swift` (lines 702 and 775), or render them when `SubtitleBoundaryArrowHandleView` is shown.
- **Option B (Arrow Visibility Override)**: Modify `SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows` to always return `true` for a boundary adjacent to a gap even when 60s zoom-out threshold is exceeded, ensuring that the user can always adjust the boundary.
- **Option C (Leniency on Gap Adjacency)**: Update `isBoundaryAttached` in `SubtitleBoundaryAdjustment+Common.swift` to allow boundaries between a real segment and a gap to be considered attached (treating the gap as an adjustable segment), which will naturally preserve the diamond handles and guide lines.

---

## 🔍 Part 2: Save Ad Regression

### 1. Diagnosis & Root Cause
- When a user requests to save a project, `requestSRTExport()` in [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift) sets `pendingSRTExportAdRequest = adRequest`.
- If the ad gate is bypassed (e.g. `shouldShowAd == false`), it proceeds directly via `routeConfirmedSRTSave(.save)`.
- If a speaker-tagged save prompt is presented, the user confirms/cancels, eventually executing `saveCurrentLocalProjectForSaveAction(reason:)` in [ContentViewModel+ProjectImports.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift).
- **The Bug**: Neither `saveCurrentLocalProjectForSaveAction()` nor `cancelSpeakerTaggedSRTSavePrompt()` resets `pendingSRTExportAdRequest = nil`. Thus, the stale request (with `shouldShowAd == false`) is permanently retained in the VM state. On subsequent saves, the stale request is reused, preventing new ads from being requested or shown.
- Additionally, if the full-screen ad gate `FullScreenAdPresentationGate` in [AdMobAdapter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/AdMobAdapter.swift) hangs or is not properly released, all subsequent fullscreen ad requests remain locked out.

### 2. Proposed Patch Points
- **VM Cleanup**: Update `saveCurrentLocalProjectForSaveAction()` and `cancelSpeakerTaggedSRTSavePrompt()` in `ContentViewModel+Export.swift` and `ContentViewModel+ProjectImports.swift` to explicitly reset `pendingSRTExportAdRequest = nil` upon completion or cancellation.
- **Verification Test**:
  - Add a unit test verifying that `pendingSRTExportAdRequest` is properly cleared to `nil` after both successful saves and cancelled speaker-tag prompts.

---

## 🔍 Part 3: Short Silence Gap Import Normalization

### 1. Diagnosis & Root Cause
- When importing external SRT files, very short silence gaps (e.g. 1 to 4 frames) may exist due to quantization or transcription differences. These gaps clutter the timeline and should be absorbed by extending/shrinking the adjacent real segments by up to 2 frames.
- The current implementation of `absorbingShortImportedSilenceGaps` in [ContentViewModel+ImportCorrection.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift) (line 147) acts as a pass-through that does not perform any actual gap absorption.

### 2. Proposed Patch Points
- Update `absorbingShortImportedSilenceGaps` in `ContentViewModel+ImportCorrection.swift` to process the quantized segments at the frame level and absorb gaps of length $\le 4$ frames:

```swift
    func absorbingShortImportedSilenceGaps(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        guard !segments.isEmpty else { return segments }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        if videoState.totalFrames == 0 {
            let sorted = segments
                .filter { !$0.isGap }
                .sorted { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.index < rhs.index
                }
            return SubtitleTimelineRows.renumber(sorted)
        } else {
            var normalized = importedSubtitleFrameSegments(from: segments, fps: normalizedFPS)
            guard normalized.count > 1 else {
                return SubtitleTimelineRows.renumber(
                    subtitleSegments(from: normalized, fps: normalizedFPS)
                )
            }

            var index = 0
            while index < normalized.count - 1 {
                let gapFrames = normalized[index + 1].startFrame - normalized[index].endFrame
                if gapFrames > 0 && gapFrames <= 4 {
                    let absorbLeft = min(2, (gapFrames + 1) / 2)
                    let absorbRight = gapFrames - absorbLeft

                    normalized[index].endFrame += absorbLeft
                    normalized[index + 1].startFrame -= absorbRight
                }
                index += 1
            }

            return SubtitleTimelineRows.renumber(
                subtitleSegments(from: normalized, fps: normalizedFPS)
            )
        }
    }
```

### 3. Critical Edge Cases to Guard
1. **First/Last Gaps**: A gap preceding the first subtitle (from 0 to first start) or succeeding the last subtitle (from last end to video end) does not have actual subtitles on both sides. The loop `index < normalized.count - 1` naturally guards against these since it only processes gaps between adjacent subtitle pairs.
2. **Gap Sizes > 4**: Gaps with sizes $\ge 5$ frames must be left intact as intentional pauses. The guard `gapFrames <= 4` guarantees this.
3. **Project Restore / Load**:
   - **CRITICAL RISK**: When restoring a saved project via `openAISSProjectPackage`, if `videoState.totalFrames` is 0 at the start of load, `needsPostMetadataImportedSubtitleNormalization` might be set to `true`. When the video resolves, it will execute `absorbingShortImportedSilenceGaps`, destroying the user's intentionally saved 1-4 frame gaps.
   - **Mitigation**: Do not set `needsPostMetadataImportedSubtitleNormalization = true` in `openAISSProjectPackage` or project restore paths. Only enable it on raw SRT import.

### 4. Verification Plan
- **Unit Test**: Create a focused unit test in `ContentViewModelTests+Import.swift` checking that:
  - 1-frame, 2-frame, 3-frame, and 4-frame gaps are correctly absorbed by adjacent segments.
  - 5-frame gaps are left untouched.
  - Leading/trailing gaps are not altered.
  - Project restore does not trigger gap absorption.
