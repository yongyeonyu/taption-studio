# Taption 00.01.67 (168)

- Release app version: `00.01.67`
- Document version: `00.01.67-ios`
- App build number: `168`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Right-aligns the 21 built-in accent-theme swatches, shortens the custom-theme
  label, and prevents custom-color live preview from querying the built-in-only
  palette catalog and terminating the app.
- Recovers missing local source companions for reopened AV1-origin projects
  without changing the established AV1 decode route.
- Makes Clip Reorder thumbnail and subtitle-column swipes scroll from selected
  or unselected clips, decodes visible-first thumbnails at actual rendered size,
  shows each clip's first subtitle and exposes the red lifted-state border.
- Hides the main playback widget for the full Clip Reorder mode without changing
  the stored Top/Bottom setting; normal Bottom playback remains inside the
  touchpad with its mirrored 10pt margin, and the filmstrip top aligns to the
  special-buttons start line.
- Aligns transition, Auto Caption, Settings and subtitle-style popup
  presentation with the shared UI language.
- Adds project-session Undo/Redo controls and history badge, importable custom
  fonts with live face previews, prefix spacing and Save footer behavior.
- Adds a fully custom accent theme backed by TaptionThemeKit and keeps Obsidian
  Gold as the factory-reset theme.
- Removes low-zoom subtitle whitening while retaining overlap-line visibility.
- Adds complete in-app third-party notice tabs, reviewed privacy content and a
  consent-gated, forced-sanitization support-mail attachment flow.
- Separates transient subtitle-presentation identity from canonical document
  revision so Voice/timing previews cannot reject newer committed edits.

## Evidence status

- Current final focused unit-test evidence is `305 / 305 PASS` across 16 suites
  in `ios/Reports/FV9M4Q2K8D-final.xcresult`. Current TaptionCoreEngine evidence
  is `182 / 182 PASS`; separate focused evidence remains TaptionThemeKit
  `24 / 24`, the Cut package `115 / 115`, E5RT `29 / 29`, and Clip Reorder
  `33 / 33` with document p95 `3.2714 ms` and density p95 `3.3196 ms`.
- Generic iOS `build-for-testing` passed with zero build errors in
  `ios/Reports/FV9M4Q2K8C-generic-final.xcresult`. This is source/build evidence only;
  it is not installation, launch, log, touch or TestFlight evidence.
- AP8 has generation-qualified terminal handoff and instrumentation. Sealed
  v1.2 runs full diagnostics off-main; the long Cut v1.3 tail remains blocked.
  The private ignored corpus at `ios/Reports/CO9P4M2Q7X-corpus` has `60 / 60`
  unique samples (`48` tune, `12` holdout), but labels have not begun and no
  seal/tag exists.
- The exact candidate binary has not been installed, read back, launched,
  logged or touch-tested on a physical device; an older `168` device snapshot
  does not prove candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`. The owner canceled XCUITest, so
  no XCUITest result is claimed or run.
- On `2026-08-25`, after the open Cut Analysis 1.3 and physical-device gaps were
  stated, the owner explicitly authorized this clean `168` source for an
  internal TestFlight archive and upload. That authorization accepts the gaps
  as known internal-test limitations; it does not mark human annotation,
  adjudication, installation, launch, logs or physical behavior as PASS. The
  exact candidate source is
  `cc72f7ad20e513d0243ffd903271491a625a91a0`; archive, distribution export,
  embedded version/build/SHA readback and distribution-signature verification
  passed. The exported IPA SHA-256 is
  `4b0272c622af6a46cae7bc4ffa293e20aa278887e61df51632aac9cdb8dc646b`.
- App Store Connect accepted delivery
  `f61750a7-544c-4f18-8339-248b98055097` and processed build `168` as `VALID`
  with `INTERNAL_ONLY` audience. The official API also returns build `168` in
  the `Internal` beta group, whose all-build access is enabled and which has one
  tester. This closes upload, processing and App Store Connect internal-group
  association only. TestFlight-client display, installation/readback, launch,
  current-device logs and actual touch remain unverified physical gates.
  Archive/export, upload and group evidence is retained in
  `ios/Reports/Archives/Taption-00.01.67-168-cc72f7ad2.xcarchive`,
  `ios/Reports/TestFlightExport-00.01.67-168-cc72f7ad2/` and the matching
  `ios/Reports/Logs/testflight-*168*` reports.
