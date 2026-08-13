# Taption 00.01.13 (114)

- Release app version: `00.01.13`
- Document version: `00.01.13-ios`
- TestFlight build number: `114`
- Engine contract: `01.11.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Adds the UI-free NLE clip, immutable timeline index and single-video-track
  trim, split, move and delete engine to `TaptionCoreEngine`.
- Routes the existing app editor and synchronized multiclip index through the
  packaged engine while preserving app-owned model conversion and metadata.
- Adds public API, binary-consumer, differential regression, architecture
  boundary and 10,000-clip performance coverage for the NLE integration.
- Makes duplicate clip identifiers and malformed frame ranges fail closed
  without partial edits or integer-overflow traps.

## Evidence status

- Frozen feature source base: `18ec96ab13e6a2496bdcc186e7379f79707cf930`.
- The exact candidate revision is embedded in the signed archive and recorded
  with generated evidence under `ios/Reports/`.
- Candidate-source package, focused simulator, boundary, Release performance,
  archive, signing, export and TestFlight processing gates must pass before
  delivery is reported.
- This internal TestFlight cycle does not prove physical iPad trim, split,
  move, delete, save/reopen, touch or trackpad behavior.
