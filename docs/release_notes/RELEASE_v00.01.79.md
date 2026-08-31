# Taption 00.01.79 (181)

- Release app version: `00.01.79`
- Document version: `00.01.79-ios`
- App build number: `181`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`

## Changes

- Adds the ThemeKit palette catalog, responsive Settings gallery, named built-in
  themes and versioned custom-theme persistence.
- Expands the dependency catalog and Help version-detail rows, including the
  existing Cut Analysis 1.2.0 runtime identity.
- Adds AV1 capability-probe coverage and dependency/QE report tooling.
- Includes the owner-authorized server subtitle draft packages and their tests;
  this draft surface is committed for continued work and is not yet a release
  behavior claim.
- Stabilizes the iPad XCTest harness on the production accessibility hierarchy
  for the editor, Home, Settings and Help surfaces.

## Evidence status

- The source, version set and release note are aligned for candidate `00.01.79
  (181)`; focused tests and the serialized Release build for this candidate are
  still required.
- Previous candidate `00.01.78 (180)` archive, IPA, iPad and TestFlight evidence
  remains historical and is not evidence for this candidate.
- iPad/iPhone install, readback, launch/log, owner-finger, render, keyboard,
  VoiceOver, thermal and output-pixel gates are pending for this candidate.
- TestFlight upload, processing, Internal-group exact-build visibility and
  tester-row browser readback are pending for this candidate.
- Cut Analysis v1.3 remains unsealed and is not adopted; runtime remains
  `TaptionCutAnalysisRuntime 1.2.0`.
