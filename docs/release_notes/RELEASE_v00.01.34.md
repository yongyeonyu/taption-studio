# Taption 00.01.34 (135)

- Release app version: `00.01.34`
- Document version: `00.01.34-ios`
- App build number: `135`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Keeps the 300-clip synchronous cut-order input path and the coalesced
  300-clip/1,000-subtitle document-preview path inside the `4.167 ms` 240 Hz
  work budget under the named synthetic stress gate.
- Isolates cut-order thumbnail publication to the touchpad subtree, suppresses
  unchanged drag/layout state writes and replaces full timeline string
  signatures with revision-based conflict checks.
- Reuses validated clip, subtitle and speech reorder plans, stable waveform
  request identity and frame-rate projections while preserving synchronous
  subtitle publication, cancel/confirm semantics and fail-closed fallbacks.
- Coalesces transient cut-order publication diagnostics at drag settle instead
  of enqueueing a full-document log row on every display refresh.

## Evidence status

- The simulator regression lane executes `730/730` tests with zero failures
  and zero skips: `ios/Reports/HZ4P8K2M7Q/final-regression.xcresult`.
- In that lane, synchronous input p95 is `0.059 ms`; coalesced document work
  p95 is `3.982 ms` and max is `4.048 ms`; cached 1,000-subtitle reorder-plan
  p95 is `0.445 ms`.
- Static version agreement and documentation validation pass in
  `ios/Reports/RLS8M4K2Q7/validate-version.log` and
  `ios/Reports/RLS8M4K2Q7/validate-documentation.log`.
- The release checkpoint executes `1/1` tests with zero failures and zero skips:
  `ios/Reports/RLS8M4K2Q7/version-checkpoint.xcresult`.
- Exact candidate SHA, physical-device build/install/launch and installed-app
  identity readback remain candidate gates to be recorded after each
  corresponding operation completes.
- Owner-finger verification of clip movement, subtitle synchronization and
  sustained physical motion remains a separate interaction gate.
