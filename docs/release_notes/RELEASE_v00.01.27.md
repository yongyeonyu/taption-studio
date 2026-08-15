# Taption 00.01.27 (128)

- Release app version: `00.01.27`
- Document version: `00.01.27-ios`
- TestFlight build number: `128`
- Engine contract: `01.15.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Keeps fixed-center subtitle edge auto-scroll advancing at the intended x1
  speed when the visible layout snapshot does not refresh between display-link
  ticks; leaving the 64 pt edge band, release and cancellation still stop it.
- Preserves timeline-derived silence rows during subtitle segment move commit,
  so the released timing matches the visible preview while canonical subtitle
  storage continues to exclude synthetic rows.

## Evidence status

- Candidate source, focused regression, serialized device build, installation,
  installed identity readback and requested iPad interaction checks are pending
  for this `00.01.27 (128)` candidate.
- TestFlight/App Store upload is not authorized for this cycle.
