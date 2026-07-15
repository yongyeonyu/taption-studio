# Editing latency matrix — 30-minute / 1,000-subtitle device proof

Date: 2026-07-15

Candidate: `01.02.51 (283)` Debug

Device: connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2

Fixture: 1,800 seconds / 1,000 real subtitles / 300 clips

## Outcome

- The structured Tier A/B/C matrix is implemented and the final connected-iPad
  run emitted exactly `35/35` unique case records. The analyzer found no missing
  or duplicate IDs.
- Product result is `PASS 0 / OPEN 35`. Twenty-four cases have the primary felt-
  lag discriminator: Tier A p95 is within `8.33 ms`, but Tier B records one or
  more dropped display intervals.
- Every measured body-evaluation case identifies `TimelineViewportCanvas` as the
  largest counted surface. Allocated main-hop ratio is `0` in the measured
  playback/edit paths, so allocation is not the leading signal in this run.
- This is an event-to-next-`CADisplayLink` display-opportunity proxy. It is not a
  true camera-measured finger-to-emitted-light result.

## Case results

| ID | Tier A p95 ms | Tier B p95 ms | Dropped intervals | Body evals | Verdict |
|---|---:|---:|---:|---:|---|
| A1 | 20151.10 | 76.06 | 5 | 66 | OPEN: already-launched project-open proxy |
| A2 | 9.90 | 0.00 | 1 | 13 | OPEN: known cold budget miss |
| A3 | 0.08 | 490.59 | 10 | 130 | OPEN: Tier-A-pass/Tier-B-drop |
| A4 | 0.06 | 16.48 | 1 | 7 | OPEN: Tier-A-pass/Tier-B-drop |
| B1 | 0.03 | 367.63 | 44 | 446 | OPEN: Tier-A-pass/Tier-B-drop |
| B2 | 0.04 | 173.59 | 47 | 304 | OPEN: XCUI scroll follow-up required |
| B3 | 1.52 | 893.59 | 3 | 99 | OPEN: Tier-A-pass/Tier-B-drop |
| B4 | 0.02 | 143.89 | 30 | 275 | OPEN: Tier-A-pass/Tier-B-drop |
| B5 | 0.00 | 0.00 | 10 | 53 | OPEN: idle display stalls |
| C1 | 4.39 | 166.94 | 1 | 17 | OPEN: Tier-A-pass/Tier-B-drop |
| C2 | 2.93 | 116.81 | 1094 | 3480 | OPEN: sustained playback stalls |
| C3 | 2.94 | 11.35 | 150 | 498 | OPEN: highlight/display stalls |
| C4 | 2.87 | 378.19 | 5 | 101 | OPEN: play/pause display stalls |
| D1 | 1.82 | 345.37 | 34 | 308 | OPEN: portrait/real-touch follow-up plus STEP1 |
| D2 | 3.21 | 440.84 | 30 | 333 | OPEN: STEP1 publish contract |
| D3 | 3.16 | 455.26 | 29 | 336 | OPEN: STEP1 publish contract |
| D4 | 2.66 | 11.10 | 1 | 22 | OPEN: release publishes twice |
| E1 | 5.37 | 23.60 | 4 | 36 | OPEN: Tier-A-pass/Tier-B-drop |
| E2 | 5.26 | 16.56 | 3 | 7 | OPEN: Tier-A-pass/Tier-B-drop |
| E3 | 5.63 | 37.79 | 3 | 19 | OPEN: Tier-A-pass/Tier-B-drop |
| E4 | 5.71 | 22.94 | 3 | 14 | OPEN: Tier-A-pass/Tier-B-drop |
| E5 | 13.47 | 16.03 | 1 | 16 | OPEN: split compute and display |
| E6 | 11.90 | 258.73 | 2 | 21 | OPEN: merge compute and display |
| E7 | 9.23 | 17.63 | 1 | 21 | OPEN: delete compute and display |
| E8 | 14.80 | 401.58 | 1 | 32 | OPEN: add compute/display and D1 rebuild `1` |
| E9 | 33.15 | 48.19 | 24 | 41 | OPEN: multi-select move compute/display |
| F1 | 0.00 | 16.54 | 3 | 18 | OPEN: Tier-A-pass/Tier-B-drop |
| F2 | 10.03 | 16.58 | 1 | 14 | OPEN: text commit compute/display |
| F3 | 20.21 | 28.57 | 1 | 20 | OPEN: undo compute/display |
| F4 | 10.24 | 18.62 | 2 | 26 | OPEN: redo compute/display |
| F5 | 0.04 | 16.57 | 4 | 15 | OPEN: Tier-A-pass/Tier-B-drop |
| G1 | 0.02 | 474.02 | 19 | 266 | OPEN: Tier-A-pass/Tier-B-drop |
| G2 | 20151.10 | 76.06 | 5 | 66 | OPEN: project-open waveform proxy |
| H1 | 2.92 | 282.79 | 1449 | 12331 | OPEN: five-minute sustained macro |
| H2 | 3.13 | 416.38 | 1475 | 15622 | OPEN: 1,800-operation accelerated stream |

The build-diffable full table is
`ios/Reports/BetaDeviceTest/01.02.51-283-editing-latency-matrix-35case-final/editing-latency-case-summary.tsv`.

## Deterministic regressions exposed

1. STEP1 scrub coalescing is not complete at runtime. Mid-scrub root
   `videoState` publishes are D1/D2/D3 = `14/21/19`; D4 release publishes `2`.
   The target is `0/0/0` and at most one release commit.
2. Gap-row add is the only measured D1-supported structural edit that rebuilds:
   E5 split `0`, E6 merge `0`, E7 delete `0`, E8 add `1`. Source inspection
   shows `addSubtitleFromSilenceSegment` publishes append state and then publishes
   its sorted/persistent-index state, losing the warm splice on the first seam.
3. Structural/text operations above the synchronous budget include split,
   merge, delete, add, multi-select move, text commit, undo and redo.

## Sustained-resource evidence

- C2 real 60-second playback: CPU p50/p95 `84.0/96.0%`; RSS
  `236.33 -> 240.19 MiB`, peak `252.45 MiB`; thermal nominal.
- H1 real five-minute mixed macro: `1,003` operations, CPU p50/p95
  `98.8/100.7%`; RSS `253.09 -> 246.06 MiB`, peak `266.84 MiB`; thermal nominal.
- H2 accelerated 1,800-operation stream: CPU p50/p95 `99.8/100.8%`; RSS
  `246.06 -> 258.38 MiB`, peak `274.94 MiB`; thermal nominal.

## Validation and proof boundaries

- Focused physical tests: `18/18 PASS`, failures `0`, skipped `0`:
  `ios/Reports/Logs/editing-latency-matrix-focused-device-v283.xcresult`.
- Analyzer tests: `2/2 PASS`.
- Generic Debug and generic Release builds PASS; `git diff --check` PASS.
- Two physical XCUI attempts were blocked before any test executed because the
  iPad timed out enabling UI automation mode. The device was unlocked and unit
  XCTest remained healthy. Results:
  `editing-latency-matrix-v283-xcui-gestures.xcresult` and
  `editing-latency-matrix-v283-xcui-gestures-retry.xcresult`.
- Therefore real XCUI/finger behavior and high-speed-camera touch-to-photon for
  portrait waveform scrub, boundary drag and typing remain OPEN. They are not
  inferred from the internal automation proxy.

## Artifacts

- Raw proof: `ios/Reports/BetaDeviceTest/01.02.51-283-editing-latency-matrix-35case-final/beta-device-test.jsonl`
- Analyzer summary: `ios/Reports/BetaDeviceTest/01.02.51-283-editing-latency-matrix-35case-final/editing-latency-summary.json`
- Per-case TSV: `ios/Reports/BetaDeviceTest/01.02.51-283-editing-latency-matrix-35case-final/editing-latency-case-summary.tsv`
- Host log: `ios/Reports/Logs/01.02.51-283-editing-latency-matrix-final-host.log`

## P0/P1 remediation remeasurement — `01.02.52 (284)`

The same connected iPad and 1,800-second / 1,000-subtitle / 300-clip fixture
emitted `35/35` unique case records again. The analyzer reports missing cases
`0`, STEP1 contract failures `0`, and D1 rebuild cases `0`.

- D1/D2/D3 mid-scrub root `videoState` publishes: `14/21/19 → 0/0/0`.
- D4 release root publish count: `2 → 1`.
- E8 gap-add D1 rebuild count: `1 → 0`.
- E8 Tier-A p95: `14.80 → 12.69 ms`; improved but still above `8.33 ms`.
- D1/D2/D3 body-eval counts: `308/333/336 → 282/293/309`.
- Felt-lag discriminator count remains `24`; Tier-B dropped intervals and the
  `TimelineViewportCanvas` cascade remain OPEN.
- Sustained-resource thermal worst stayed `nominal`; H1 RSS peak was
  `260.56 MiB` and H2 RSS peak was `261.17 MiB`.

Focused physical tests passed `25/25`; generic Debug/Release and static gates
passed. A dedicated physical scrub XCUI attempt did not enter the test body
because Xcode waited indefinitely for the device-side UI worker to materialize;
visual/finger feel therefore remains OPEN.

Candidate artifacts:

- `ios/Reports/BetaDeviceTest/01.02.52-284-latency-remediation-full/beta-device-test.jsonl`
- `ios/Reports/BetaDeviceTest/01.02.52-284-latency-remediation-full/editing-latency-summary.json`
- `ios/Reports/BetaDeviceTest/01.02.52-284-latency-remediation-full/editing-latency-case-summary.tsv`
