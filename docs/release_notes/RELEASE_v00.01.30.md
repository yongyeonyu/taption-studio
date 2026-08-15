# Taption 00.01.30 (131)

- Release app version: `00.01.30`
- Document version: `00.01.30-ios`
- App build number: `131`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Makes selected x0.5 touchpad search move twice as quickly, restores its
  one-finger double-tap transport-I action, and returns x0.5 or fast search to
  normal mode on a one-finger tap or either shared playback action.
- Adds a persisted Settings > Controls maximum fast-search rate from x2 through
  x6. The touchpad snapshots the selection at gesture begin, and its ruler and
  detents use eleven equal x1.0-to-maximum steps with theme-safe contrast.
- Keeps the highlighted silence row's `+` visually active and directly
  actionable through the promoted transcript surface, including the exposed
  live-row window, while non-highlighted silence retains the inactive palette.
- Hardens the packaged shuttle policy against non-finite and extreme maximum
  values, and pins source-structured silence moves through projection, one
  Undo/save transaction, and frame-sidecar save/reopen representation.

## Evidence status

- Multi-lane source review covered touch-widget/package boundaries, subtitle
  and silence interaction/persistence, release metadata and device handoff.
- Frozen-source `TaptionCoreEngine` validation executed `139/139` tests with
  zero failures; the long-document subtitle reorder measured p95 `1.172 ms`
  against the `4.167 ms` 240 Hz work budget.
- Focused Simulator validation executed `225/225` tests in 11 suites with zero
  failures, including version, settings persistence, all-theme ruler contrast,
  playback-search routing, highlighted-silence add, source projection, Undo and
  frame-sidecar round-trip. Result: `ios/Reports/RV6N3K8Q2M-final.xcresult`.
- Version checkpoint and localization catalog/generated-resource checks pass.
  Release build and device readback are recorded only after the clean candidate
  is committed and installed.
- Connected-device install/readback is a separate evidence lane from direct
  owner-finger verification. x0.5 speed/double-tap/exit, fast-search ruler and
  maximum, and silence-row movement/highlight/add remain physical observations
  until performed on the installed candidate.
- TestFlight/App Store upload is not authorized for this cycle.
