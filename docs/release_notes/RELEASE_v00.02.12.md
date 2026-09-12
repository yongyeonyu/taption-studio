# Taption 00.02.12 (214)

- Release app version: `00.02.12`
- Document version: `00.02.12-ios`
- App build number: `214`
- Request: `REL913A001`, main commit/push and Internal TestFlight distribution.
- Candidate source: `c76f082de1108448fa3cd1b62156d3543a366fbe`;
  archive and exported IPA provenance agree with this SHA.
- Shipping cut-analysis runtime remains sealed 1.3.3; separate 1.3.4 artifacts
  and user projects remain untouched.

## Changes

- Move chapter text/time formatting into existing TaptionProjectFormatKit
  01.01.00 and remove six confirmed-unused app declarations.
- Avoid redundant NLE source-template scans while preserving metadata semantics.
- Preserve edits made during optional save-cache completion; serialize overlay
  writes and reject stale-session completion acknowledgements.
- Propagate explicit subtitle-backup failure through existing save rollback.
- Limit dependency discovery to package roots, preserving nested candidates.

## Evidence status

- Refactoring evidence: `ios/Reports/RFR913A001/summary.md`; focused final save/NLE
  tests 35 executed / 35 passed / 0 failed / 0 skipped; package tests 14/14,
  dependency/CI tests 19/19, final unsigned Release build passed.
- Earlier app-focused run: 144 executed / 140 passed / 4 failed / 0 skipped.
  Four existing Help content expectations remain unresolved as RFR913A008;
  their runtime content was not changed or their tests weakened.
- Candidate version checkpoint: 1 executed / 1 passed / 0 failed / 0 skipped,
  `ios/Reports/REL913A001/checkpoint.xcresult`; static version/docs checks pass.
- Signed archive/export and upload succeeded; evidence:
  `ios/Reports/REL913A001/summary.md`.
- App Store Connect build `daad04e1-b52a-4700-9b7c-b053d2eb1d15` is
  VALID / INTERNAL_ONLY / IN_BETA_TESTING. Internal automatically included 214;
  API and browser group-build readback confirm 00.02.12 (214), 테스트 중.
- Internal tester screen is visible with one tester; its installed label remains
  00.02.07 (209). This does not establish 214 TestFlight-client installation.
- Crash-consistent multi-file recovery design (RFR913A009), physical save/reopen,
  touch/render/performance, and existing temp.md/test.md gates remain open.
- This is an internal test candidate, not a stable public release or proof of
  TestFlight-client installation. Developer install is a separate evidence gate.
