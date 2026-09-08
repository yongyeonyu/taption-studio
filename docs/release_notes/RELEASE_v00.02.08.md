# Taption 00.02.08 (210)

- Release app version: `00.02.08`
- Document version: `00.02.08-ios`
- App build number: `210`
- Request: `IPH908M001`, owner-approved iPhone developer installation.
- Candidate source: `e4867a93773af49ca86ebede502fe21e1926c18c`, based on `766c7f4a394b97f21be301f4fea4afcdb9c05f5b`. Later documentation-only commits are not app source.
- Development checkpoint, not a stable public release or completion of the integration batch.

## Changes

- Includes the committed editor, subtitle, VAD/filter and recorded Help checkpoints on main.
- English/Korean blue-theme Help uses actual UI recordings for ordinary scrubbing; other action/language/theme recordings remain unfinished.
- Sealed cut runtime remains 1.3.3; unsealed review-source improvements are not represented as linked runtime changes.

## Evidence status

- Pre-cut Help source tests: 25 executed, 25 passed, 0 failed, 0 skipped (`ios/Reports/TMP908H001-native-help-r2.xcresult`); not candidate device proof.
- Candidate static version agreement, clean-source serialized Debug build and strict/deep codesign: PASS. Initial canonical script stopped at MLX plug-in validation; the same source built successfully with the existing package/macro validation options.
- iPhone 14 Pro / iOS 26.6.1 developer install, installed `com.taption.studio / 00.02.08 / 210` readback and launch: PASS (`handoff/00.02.08-210-20260908T133250Z/`). Host app embedded SHA matches candidate; independent device executable/SHA readback and physical interaction remain unproved. No candidate XCTest was executed in this install-only cycle.
- Full synchronization, duplicate-project recovery, thermal/performance, Help variants and representative physical interaction remain open in `temp.md` and `test.md`.
- No TestFlight upload or TestFlight-client installation authorized or claimed for this candidate.
