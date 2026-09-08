# Taption 00.02.08 (210)

- Release app version: `00.02.08`
- Document version: `00.02.08-ios`
- App build number: `210`
- Request: `IPH908M001`, owner-approved iPhone developer installation.
- Candidate source: the commit introducing this version set, based on `766c7f4a394b97f21be301f4fea4afcdb9c05f5b`. Exact build SHA is recorded in generated handoff provenance.
- Development checkpoint, not a stable public release or completion of the integration batch.

## Changes

- Includes the committed editor, subtitle, VAD/filter and recorded Help checkpoints on main.
- English/Korean blue-theme Help uses actual UI recordings for ordinary scrubbing; other action/language/theme recordings remain unfinished.
- Sealed cut runtime remains 1.3.3; unsealed review-source improvements are not represented as linked runtime changes.

## Evidence status

- Pre-cut Help source tests: 25 executed, 25 passed, 0 failed, 0 skipped (`ios/Reports/TMP908H001-native-help-r2.xcresult`); not candidate device proof.
- Candidate version agreement, serialized build, signing, iPhone install, readback and launch: pending this cycle; record independent results under handoff.
- Full synchronization, duplicate-project recovery, thermal/performance, Help variants and representative physical interaction remain open in `temp.md` and `test.md`.
- No TestFlight upload or TestFlight-client installation authorized or claimed for this candidate.
