# Taption 00.01.18 (119)

- Release app version: `00.01.18`
- Document version: `00.01.18-ios`
- TestFlight build number: `119`
- Engine contract: `01.13.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Restores one-finger stationary long press as precise search and publishes its
  current frame immediately when the hold threshold is reached.
- Keeps held-double-tap horizontal travel on the separate fast-search route,
  with the existing release, popup-priority, and multi-finger contracts.
- Includes the packaged touch-widget policies, bidirectional pinch-fling zoom,
  video side-rail centering, and subtitle boundary-arrow text clearance from
  the post-`00.01.17` editor batch.

## Evidence status

- Frozen pre-cut source base:
  `3b69e02963177ac4492c933510b90ae2945d62ad`.
- Focused Simulator touch-widget policy, shuttle, frame-detent, audio, and knob
  regression passed `154/154` with zero failures or skips.
- Simulator UIKit gesture coverage passed `2/2`: stationary long press emitted
  `precise_scrub` plus `timeline_navigation_scrubbed`, and held double tap kept
  the fast-search route.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the installed app rather than inferred from this document.
- Candidate version agreement, Release build, signing, install, launch, and
  installed bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback
  only. TestFlight upload and physical gesture feel remain unproved.
