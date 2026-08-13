# Taption 00.01.17 (118)

- Release app version: `00.01.17`
- Document version: `00.01.17-ios`
- TestFlight build number: `118`
- Engine contract: `01.12.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Keeps normal-mode subtitle-editor text and row taps selection-only so they
  cannot create an unintended text-editing session.
- Restricts new text-editing sessions to the explicit Pencil and F2 commands,
  while preserving row retargeting inside an existing editing session.
- Rejects and records stale subtitle-editor and timeline text callbacks that
  arrive without a live editing session.

## Evidence status

- Frozen pre-cut app-source base:
  `bad10d13a74bd54a58df49fa5e8bda360a2f2d96`.
- The exact iCloud device log from that source contained one normal-to-editing
  transition; it was admitted by `text_tap`, while keyboard, popup, playback,
  and trackpad state did not create another transition.
- Focused Simulator edit-entry, text-focus, playback-caret, and trackpad
  regression passed `304/304` with zero failures or skips.
- The post-cut version checkpoint passed `1/1` on Simulator.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the installed app rather than inferred from this document.
- Candidate version agreement, Release build, signing, install, launch, and
  installed bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback
  only. TestFlight upload and post-fix physical interaction remain unproved.
