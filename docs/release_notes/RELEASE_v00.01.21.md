# Taption 00.01.21 (122)

- Release app version: `00.01.21`
- Document version: `00.01.21-ios`
- TestFlight build number: `122`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Cancels a subtitle-split draft synchronously on outside touch-down instead of
  waiting for touch-up or a later main-run-loop turn.
- Preserves the popup and touch-widget exclusion regions, including split
  single-tap cancel, double-tap confirm and divider-drag ownership.

## Evidence status

- Frozen pre-cut source base:
  `781306a9b1dd6f07c75effa2941cee55ed03bf00`.
- Focused Simulator callback coverage passed `3/3` with zero failures or skips.
- Focused Simulator split-routing regression passed `12/12` with zero failures
  or skips.
- Simulator outside-dismiss UI coverage passed `1/1` with zero failures or
  skips.
- Version validation, documentation validation and `git diff --check` passed
  on the frozen candidate source.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the signed installed app rather than inferred from this note.
- Release build, signing, install, launch and installed
  bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback.
  TestFlight upload and direct owner-finger latency verification remain
  unproved.
