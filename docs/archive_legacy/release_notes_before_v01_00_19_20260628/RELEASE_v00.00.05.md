# RELEASE v00.00.05

Release date: 2026-06-05
Phase: IOS_EDITOR_RELEASE_v00_00_05
Base branch: `main`
Immediately previous release: `v00.00.04`
Release app version: `00.00.05`
Document version: `00.00.05-ios`
TestFlight build number: `10`

## Summary

v00.00.05 is the current Taption release checkpoint on `main`.

## Highlights

- Advances the release version source of truth to `00.00.05` / build `10` across Xcode, app runtime version metadata, TestFlight docs, and premium-proof gate scripts.
- Ships the current editor batch including VAD settings, speech-region waveform overlay tuning, paired media-subtitle import recovery, and save/export ad-gate fixes.
- Keeps the first public release scope fixed to `iPad landscape only` while preserving the current connected-iPad internal verification flow.

## Verification

- `Scripts/validate_version.sh`
- `Scripts/test_verify_premium_cross_device_evidence.py`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build`

## Remaining Risk

- The focused simulator test filter for `EditorWidgetLayoutTests` still resolves to `Executed 0 tests` in the current Swift Testing/Xcode setup, so the strong proof for this batch remains `generic iOS build + added regression test source`.
- Internal iPad installation succeeds, but automatic launch still depends on the physical device being unlocked at launch time.
