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
  `ios/Reports/TF9B4M2Q7K-generic-169.xcresult`. Archive, distribution export,
  embedded version/build/SHA readback, signing, upload, App Store Connect
  processing and Internal-group checks remain separate candidate gates.
- The owner explicitly authorized this internal TestFlight cut with the known
  physical gaps still open. No iPad/iPhone installation, installed-binary
  readback, launch, current-session log or direct touch proof is claimed, and
  the owner-canceled XCUITest remains unrun.
- Cut Analysis v1.3 remains corpus-gated. The ignored corpus contains `60`
  unique samples, but labels, adjudication and the seal/tag are incomplete;
  the shipping Cut runtime remains `1.2.0`.
