# Handoff Report — Sentinel Finding Adopted, Dex Fixed

## 1. Observation
- Sentinel audit rejected the prior completion claim because `SubtitleTimelineRowsTests` exposed `singleEdgeMove` and body-move regressions.
- Dex adopted the finding after rerunning the suite: the broad failure set was real, and after restoring `singleEdgeMove` only `segmentBodyMovePushesPreviousSegmentWithoutOverlap()` remained.

## 2. Resolution
- Restored `singleEdgeMove` frame adjustment to the existing single-edge gap-closing/carry-over path instead of routing it through generic whole-segment body move.
- Kept popup suppression in `SubtitleSegmentMergeProposal` for `.singleEdgeMove`, so restoring frame carry-over does not revive the unwanted overwrite popup.
- Updated `resolvedFrameMove` so body move computes movement bounds from minimum-frame capacity and pushes overlapping neighbors with `pushLeft` / `pushRight` instead of clamping against current neighbor edges.

## 3. Verification
- Passed: `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
- Passed: focused AV1, keyboard overlay, runtime override, gap overwrite, and moving-arrow `ContentViewModelTests` / policy tests.
- Passed: `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## 4. Dex Verdict
- Adopted sentinel finding.
- Fixed and verified locally.
- No further Jammini action required for this slice.
