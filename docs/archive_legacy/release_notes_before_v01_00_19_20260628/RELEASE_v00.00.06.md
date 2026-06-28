# RELEASE v00.00.06

Release date: 2026-06-06
Phase: IOS_EDITOR_RELEASE_v00_00_06
Base branch: `main`
Immediately previous release: `v00.00.05`
Release app version: `00.00.06`
Document version: `00.00.06-ios`
TestFlight build number: `16`

## Summary

v00.00.06 remains the active Taption release line for this batch, now advanced to build `16`.

## Highlights

- Advances the release source of truth to `00.00.06` / build `16` across Xcode, release notes, TestFlight setup docs, and premium-proof gate scripts.
- Lands the current editor polish batch, including the playhead-tail snap priority fix, release-mode centered adjacent-segment move, and the latest help/manual restructuring.
- Keeps the waveform speech-region path, settings popup stabilization, and release-mode gating on the active release line without widening the release surface.
- Refreshes handoff and queue docs so the next session starts from current repo truth instead of older build notes.

## Verification

- `Scripts/validate_version.sh`
- `Scripts/test_verify_premium_cross_device_evidence.py`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' build-for-testing`

## Remaining Risk

- This batch updates repo release truth and local proof only; TestFlight/App Store external state remains time-sensitive and must be rechecked at upload time.
- Internal iPad installation still depends on the physical device being unlocked if launch verification is requested in the same turn.
