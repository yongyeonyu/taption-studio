# Taption 00.01.23 (124)

- Release app version: `00.01.23`
- Document version: `00.01.23-ios`
- TestFlight build number: `124`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Preserves persistent source-subtitle indices through clip shorten, lengthen,
  split, join and move commits while retaining exact frame and content truth.
- Keeps large NLE clip/subtitle edit batches inside the 240 Hz synchronous
  input budget with monotonic overlap traversal and placement reuse.
- Gives the complete split-clip surface the same direct move ownership as a
  subtitle segment while limiting trim ownership to the painted arrow.
- Extends the scrub pass-through exclusion to the complete clip surface and
  keeps clear-tap seek coordinates aligned with the visible clip.
- Removes the outward-pinch automatic jump to the triangle zoom preset; the
  explicit triangle control remains available and non-fit releases stay at
  their continuously measured scale.

## Evidence status

- Frozen pre-cut source base:
  `7ca667d63b784ed45650bb83911330d494ad12b5`.
- Pre-cut focused Simulator regression passed `213/213` with zero failures or
  skips, including trackpad pinch policy, zoom state, clip direct manipulation
  and clip-move subtitle/undo coverage.
- Pre-cut CoreEngine and focused NLE synchronization/device-runner evidence
  preserved exact frame, UUID, text and persistent-index behavior and kept the
  measured 300-clip/1,000-subtitle edit lane within the 4.167 ms budget.
- Version agreement, final focused checkpoint, serialized Release build,
  signing, install, launch and bundle/version/build/source-SHA readback must
  pass for the clean candidate revision.
- Connected-iPad clip move, manual triangle zoom, continuous outward-pinch
  release and current-session logs must be captured as distinct physical
  automation evidence.
- Owner-finger gesture feel remains separate from device automation and must
  not be inferred from a passing runner or simulator result.
- TestFlight/App Store upload is not authorized for this cycle.
