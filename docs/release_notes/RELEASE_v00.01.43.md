# Taption 00.01.43 (144)

- Release app version: `00.01.43`
- Document version: `00.01.43-ios`
- App build number: `144`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Uses a full-height dissolve mask and centered property-only bowtie while
  preserving hard-cut handle and adjacent trim-arrow hit targets.
- Keeps authored subtitle points visually consistent between the style preview,
  editor player, fullscreen player, and supported aspect ratios.
- Fits the subtitle-time editor to its controls, cancels live drafts from the
  outside scrim, and aligns chapter and player-side controls with theme contrast.
- Promotes a highlighted clip-reorder thumbnail into an immediate stable-ID
  drag and settles both local and coordinator state when a gesture is cancelled.

## Evidence status

- Focused simulator behavior tests: 193 passed, 0 failed, 0 skipped.
- Isolated 240 Hz reorder document-preview performance test: 1 passed,
  0 failed, 0 skipped; p95 3.977ms against the 4.167ms budget.
- Version, documentation, localization, and diff checks passed before the
  candidate cut. Signed-device build, install, launch, and installed-app
  readback are pending.
- Owner-finger interaction verification and TestFlight/App Store distribution
  remain separate gates.
