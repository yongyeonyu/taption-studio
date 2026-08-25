# Taption 00.01.68 (169)

- Release app version: `00.01.68`
- Document version: `00.01.68-ios`
- App build number: `169`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Prevents an unattached queued continued-processing request from outliving a
  successful foreground Auto Caption run and later showing a contradictory
  system failure notification.
- Resolves the project editor's playhead color through the runtime custom-theme
  palette, preventing the bundled-only theme catalog from terminating on the
  persisted `custom` theme identifier.
- Waits for the active scene's fullscreen reference width before presenting the
  first player subtitle, so a reopened project never flashes an oversized
  provisional subtitle before settling to its saved style.
- Removes the retired Start Fresh state and copy. STT-only, VAD-only and
  combined Auto Caption starts now invoke the existing guarded fresh-analysis
  reset exactly once, while Save remains settings-only.

## Evidence status

- The pre-cut current-tree regression is `359 / 359 PASS` across `23` app
  suites in `ios/Reports/TF9B4M2Q7K-precut-focused.xcresult`. It combines the
  previous release's focused owner set with the four changed-owner boundaries.
  Localization generation/check and `git diff --check` pass.
- The exact `00.01.68 (169)` version checkpoint passes in
  `ios/Reports/TF9B4M2Q7K-version-checkpoint.xcresult`, and the generic iOS
  `build-for-testing` passes in
  `ios/Reports/TF9B4M2Q7K-generic-169.xcresult`.
- Candidate commit `8aa84f2e7c9ae8acfb97c499531119a7faae7341` is pushed on
  `main`. Its archive and distribution export pass at
  `ios/Reports/Archives/Taption-00.01.68-169-8aa84f2e7c9a.xcarchive` and
  `ios/Reports/TestFlightExport-00.01.68-169-8aa84f2e7c9a`. Both embedded apps
  read back `00.01.68 (169)` and that exact commit SHA; strict deep code-sign
  verification passes. The exported IPA is `49,425,837` bytes with SHA-256
  `cf2efc3470e70188d8556a99b2ccfad9e2f6784abac7a35758efbeafbec7de10`.
- TestFlight delivery `2d204457-2b8f-4868-ad9f-98a63a4445c8` is accepted and
  App Store Connect reports `VALID`, import `VALID`, and `INTERNAL_ONLY` for
  build `169`. The `Internal` group is an internal all-build group, contains
  this exact build ID and has `1` tester. The structured readback is
  `ios/Reports/TF9B4M2Q7K-testflight-evidence.json`.
- The owner explicitly authorized this internal TestFlight cut with the known
  physical gaps still open. No iPad/iPhone installation, installed-binary
  readback, launch, current-session log or direct touch proof is claimed, and
  the owner-canceled XCUITest remains unrun.
- Cut Analysis v1.3 remains corpus-gated. The ignored corpus contains `60`
  unique samples, but labels, adjudication and the seal/tag are incomplete;
  the shipping Cut runtime remains `1.2.0`.
