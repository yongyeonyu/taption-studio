# Taption 00.01.16 (117)

- Release app version: `00.01.16`
- Document version: `00.01.16-ios`
- TestFlight build number: `117`
- Engine contract: `01.12.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Removes subtitle-editor row movement mode and its retained drag preview so
  ordinary scrolling, playback follow, and active-subtitle presentation stay
  on the canonical synchronization path.
- Routes a completed one-finger touch-widget double tap through the same `I`
  timing-alignment action as the transport control while preserving popup,
  split, shuttle, and cancellation gates.
- Aligns the subtitle and video top-rail controls to the speaker-filter pill's
  22-point visual height and the shared black rail's vertical center while
  retaining larger accessibility hit targets.
- Records a clean-room ShortGPT architecture audit and bounded Taption ideas
  without importing third-party code, runtimes, dependencies, or data models.

## Evidence status

- Frozen pre-cut app-source base:
  `5c9258aae2273b21ff298f4104106e38e1165510`.
- Focused Simulator unit regression passed `398/398`; the three affected UI
  routes passed, with the top-rail case rerun against the checked-in 30-second
  media fixture after the machine-local benchmark fixture was unavailable.
- The post-cut version checkpoint passed `1/1` on Simulator.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the installed app rather than inferred from this document.
- Candidate version agreement, Release build, signing, install, launch, and
  installed identity must pass for this device cycle.
- This cycle is authorized for direct iPad installation and identity readback
  only. TestFlight upload and physical interaction behavior remain unproved.
