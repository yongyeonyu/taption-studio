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
  Clean `main` candidate `47d58004361779e625b9e1c8b4976a31f6c97999`
  was pushed to `upstream/main` before the device cycle.
- Serialized generic-iOS Release package resolution, build and signing pass.
  Strict signature verification reports team `4FWG8XXYM7` and CDHash
  `39ec81c937adeed01ba875126ff5d53eaf05b02f`; the built app reads back bundle
  `com.taption.studio`, version `00.01.30`, build `131`, and embedded source SHA
  `47d58004361779e625b9e1c8b4976a31f6c97999`.
- The exact Release app installed and launched on connected iPad Pro
  (12.9-inch, 6th generation), iPadOS 26.6 (`23G71`). Installed-app readback
  reports bundle `com.taption.studio`, version `00.01.30`, and build `131`.
  Cycle evidence: `handoff/00.01.30-131-20260815T205459Z/`.
- Connected-device install/readback is a separate evidence lane from direct
  owner-finger verification. x0.5 speed/double-tap/exit, fast-search ruler and
  maximum, and silence-row movement/highlight/add remain physical observations
  until performed on the installed candidate.
- TestFlight/App Store upload is not authorized for this cycle.
