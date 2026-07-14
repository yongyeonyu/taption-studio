# Cold timeline and triangle-zoom performance — 2026-07-15

## Scope

- Device: connected iPad Pro 12.9-inch (6th generation), maximum refresh 120Hz.
- Fixture: 1,800-second H.264/AAC video, 1,000 real subtitles, 300 synthetic
  clip blocks and 2,000 canonical timeline rows.
- A/B flag: `AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING` retained shipping-default
  ON. Both compared sessions use identical profiling and triangle instrumentation.
- Cold metric: 24 forced `timelineDerivedState()` full rebuilds after clearing
  `timelineCache`; the numbers do not include SwiftUI rendering.
- Triangle metric: physical-device model/controller/gesture-engine computation.
  It excludes SwiftUI focus completion and real-finger touch-to-photon latency.

## Same-instrumentation A/B

| Metric (ms) | `01.02.40 (272)` baseline | `01.02.41 (273)` candidate | Result |
| --- | ---: | ---: | ---: |
| Cold p50 | 11.001 | 9.446 | -14.1% |
| Cold p95 | 12.120 | 9.542 | -21.3% |
| Cold max | 13.853 | 9.901 | -28.5% |
| Timeline rows p95 | 4.960 | 2.538 | -48.8% |

Baseline session: `CCD2F9B7-1AA3-4ADB-BE00-C6D0414C4C0F`.
Candidate session: `3E81EAD3-BC26-438A-8802-BEAE9C1A46C8`.

The accepted change replaces per-silence-row formatted String creation and UUID
parsing with direct bytes that preserve the historical UUID exactly, and reserves
the maximum expected timeline-row capacity. A subsequent frame-index offset-map
candidate (`01.02.42 (274)`) measured cold p95 `10.091 ms`; the regression
exceeded the 2% gate, so that source change was reverted.

## Cold-cache substage p95

| Stage (ms) | Baseline | Accepted candidate |
| --- | ---: | ---: |
| Source order check | 0.204 | 0.199 |
| Quantization correction | 0.221 | 0.230 |
| Displayed ID index | 0.419 | 0.401 |
| Timeline extent | 0.264 | 0.260 |
| Timeline rows | 4.960 | 2.538 |
| Overlap detection | 1.130 | 1.122 |
| Displayed frame index | 1.261 | 1.265 |
| Timeline frame index | 2.580 | 2.493 |
| Subtitle index snapshot | 1.060 | 1.101 |

The accepted candidate remains `1.209 ms` above the 120-Hz cold budget. The
largest remaining measured owners are timeline rows, timeline frame index,
displayed frame index, overlap detection and subtitle index snapshot.

## Triangle-zoom results

| Computation path (ms) | Baseline p95 | Candidate p95 | Candidate max |
| --- | ---: | ---: | ---: |
| Subtitle length adjustment | 4.264 | 4.797 | 11.933 |
| Subtitle segment drag | 4.688 | 4.960 | 5.064 |
| Edit-mode entry preparation | 0.032 | 0.035 | 0.196 |
| Text input synchronization | 0.002 | 0.002 | 0.003 |
| Edit-mode subtitle drag | 4.695 | 4.979 | 5.790 |
| Edit-mode subtitle length adjustment | 4.253 | 5.037 | 12.333 |

All six p95 values passed `8.33 ms`; the source subtitle document was unchanged.
The two boundary lanes have isolated max outliers above one frame, so this proof
does not replace real-finger or Instruments touch-to-photon validation.

## Cache and refresh regressions

- D1 supported timing/cancel/delete/add rebuilds: `0/0/0/0`.
- D1 intended unsupported fallback rebuilds: `1`.
- Maximum device refresh: `120Hz`; zoom failures: `0`.
- The workflow status is `failed` only because cold p95 `9.542 ms` is above the
  deliberate `8.33 ms` assertion.
- This synchronous lane did not collect CPU/RSS time series or a display-link
  dropped-frame counter. Earlier playback proof remains separate and is not
  reused as evidence for this candidate.

## Validation and artifacts

- Historical formatted/direct silence UUID parity, timeline rows, sorted-hint,
  playback sync, subtitle indexing and timeline-cache splice focused tests
  `153/153 PASS`, failures `0`, skipped `0`; xcresult
  `Test-Taption-2026.07.15_08-25-56-+0900.xcresult`.
- Generic Debug and generic Release builds, version validation and
  `git diff --check` PASS.
- `01.02.43 (275)` connected-iPad Debug install/launch/readback PASS and keeps
  the accepted row source while excluding the rejected frame-index experiment.
- That device install predates the final rebase over nine unrelated performance
  commits already on `main`. The exact integrated `main` passed the same focused
  gate and generic Debug/Release builds after rebase, but was not reinstalled
  under version `01.02.43`; the next physical install must be `01.02.44 (276)`
  or later.
- Baseline proof:
  `ios/Reports/BetaDeviceTest/01.02.40-272-triangle-extended-baseline-30m-1000/beta-device-test-triangle-extended-baseline.jsonl`.
- Candidate proof:
  `ios/Reports/BetaDeviceTest/01.02.41-273-timeline-optimized-candidate-30m-1000/beta-device-test-timeline-optimized-candidate.jsonl`.
- Rejected experiment proof:
  `ios/Reports/BetaDeviceTest/01.02.42-274-timeline-final-candidate-30m-1000/beta-device-test-timeline-final-candidate.jsonl`.
