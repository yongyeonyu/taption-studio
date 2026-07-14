# RELEASE v01.02.35

Release app version: `01.02.35`
Document version: `01.02.35-ios`
App build number: `267`

## Changes

- Retains the R1/R5 cold-rebuild reductions and D1 v1-v3 timeline-cache splice
  implementation from the `01.02.34 (266)` device build checkpoint.
- Adds DEBUG-only connected-device counters that distinguish supported warm
  timeline splices from the intended unsupported full-rebuild fallback.
- Retains the 0.5-second held-detent promotion to delete/merge.

## Validation

- Simulator focused regressions: `66/66 PASS`; generic Debug and generic
  Release builds PASS before the device checkpoint.
- Connected-iPad cold timeline p95 improved from `12.090 ms` to `11.117 ms` at
  1,000 subtitles and 2,000 timeline rows; all five zoom/drag checks passed at
  `120Hz`. The expected `8.33 ms` cold-budget assertion remains OPEN.
- Connected-iPad DEBUG splice probe PASS: timing/cancel/delete/add mutations
  caused full rebuild `0/0/0/0`; intended unsupported reorder fallback rebuilt
  once. The final cold p95 was `11.212 ms`, with `120Hz` and zoom failures `0`.
- Physical detent feel remains OPEN. Archive and TestFlight delivery were held
  and are not claimed by this note.
