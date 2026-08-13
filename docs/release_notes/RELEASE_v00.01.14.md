# Taption 00.01.14 (115)

- Release app version: `00.01.14`
- Document version: `00.01.14-ios`
- TestFlight build number: `115`
- Engine contract: `01.11.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Retains the packaged NLE clip/index/single-video-track edit engine and its
  app adapter introduced in the preceding internal candidate.
- Deletes the waveform-only scrub function and seek coalescer, routing waveform
  panel, waveform playhead and landscape waveform input through the same
  timeline-navigation drag function used by the touch widget.
- Publishes the same frame-exact live surface, preview seek, selection and
  release behavior for both drag inputs, including terminal cancellation.
- Keeps input-source labels only for diagnostics and compares both routes with
  the same internal editing-latency benchmark parameters.

## Evidence status

- Frozen integrated app-source base:
  `98926d2cc3492fff9b0357132282601c8461d827`.
- The exact candidate revision is embedded in the signed archive and recorded
  with generated evidence under `ios/Reports/`.
- Candidate-source NLE/package, unified-drag simulator, archive, signing,
  export and TestFlight processing gates must pass before delivery is reported.
- Per owner direction, this office TestFlight cycle skips physical-device
  install and touch/trackpad observation; those behaviors remain unproved.
