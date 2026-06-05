# RELEASE v00.00.06

Release date: 2026-06-05
Phase: IOS_EDITOR_RELEASE_v00_00_06
Base branch: `main`
Immediately previous release: `v00.00.05`
Release app version: `00.00.06`
Document version: `00.00.06-ios`
TestFlight build number: `8`

## Summary

v00.00.06 remains an archived internal checkpoint draft and is not the active release target in this batch.

## Highlights

- Advances the release version source of truth to `00.00.06` / build `8` across Xcode, app runtime version metadata, TestFlight docs, support-copy drafts, and premium-proof gate scripts.
- Applies the waveform speech-region overlay as a green 50% dimmed highlight so detected voice ranges are easier to read on the timeline without obscuring the waveform body.
- Adds explicit `ITSAppUsesNonExemptEncryption = false` so internal TestFlight builds do not stall in export compliance review.
- Keeps the first public release scope fixed to `iPad landscape only` while preserving the already-landed waveform speech-region path and non-UI refactor slices.
- Leaves UI/UX unchanged and limits this batch to release metadata, proof scripts, and handoff truth sync.

## Verification

- `Scripts/validate_version.sh`
- `Scripts/test_verify_premium_cross_device_evidence.py`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build`

## Remaining Risk

- This batch updates release truth only; it does not prove TestFlight/App Store external state, which remains time-sensitive and must be rechecked at upload time.
- Internal iPad installation still depends on the physical device being unlocked if launch verification is requested in the same turn.
