# Taption 00.01.76 (178)

- Release app version: `00.01.76`
- Document version: `00.01.76-ios`
- App build number: `178`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Restores an active subtitle caret immediately after manual playback stop and
  natural media completion while preserving the edit session, software
  keyboard and exact committed playhead frame.
- Re-arms the mounted landscape edit-mode text input when the same subtitle is
  reacquired after playback, without changing the editor layout or seeking back
  to the playback-start row.
- Resolves a natural completion at the exclusive media-end frame through the
  last valid media frame while retaining the existing no-caret result when the
  actual final frame is a subtitle gap.

## Evidence status

- Version/document agreement is valid and the exact-candidate version
  checkpoint is `1 / 1` PASS for `00.01.76 (178)`.
- Candidate-source focused tests are `58 / 58` PASS and the keyboard, text-input,
  editor-mode, playback and overlay regression set is `240 / 240` PASS on an
  iPad Pro 12.9-inch (6th generation) Simulator.
- The focused landscape edit-mode UI flow is `1 / 1` PASS on that Simulator.
  It proves same-row stop, cross-row stop, `>>` navigation and natural media
  completion with a visible keyboard, an active text responder, document-end
  caret application and canonical focused-state publication.
- Generic signed-device build, wired-iPad install/readback, repeated owner-touch
  play/stop, natural-end observation and current-session device logs remain
  pending for this exact candidate.
- Cut Analysis v1.3 remains unsealed and is not adopted by this candidate.
  Runtime, app integration and release metadata remain on
  `TaptionCutAnalysisRuntime 1.2.0`.
