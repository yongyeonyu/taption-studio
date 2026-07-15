# RELEASE v01.02.48

Release app version: `01.02.48`
Document version: `01.02.48-ios`
App build number: `280`

## Changes

- Memoizes the per-session cut-candidate count used by boundary-drag diagnostics.
- Defers whole-segment move diagnostic field construction until its signature-deduplicated log fires.
- Preserves drag, move, snap, preview, commit and diagnostic payload behavior.

## Validation

- `git diff --check`, version validation and generic iOS Debug/Release builds
  PASS.
- M5 simulator boundary/move focused gate: `168/168 PASS`, failures `0`,
  skipped `0`; xcresult
  `Test-Taption-2026.07.15_12-49-57-+0900.xcresult`.
- Connected-iPad 1,800-second / 1,000-subtitle / 300-clip triangle lane passed
  the fixture, document-equivalence, D1 splice and `120Hz` gates. Candidate p95:
  boundary length `5.412 ms`, whole-subtitle move `5.210 ms`, edit-mode move
  `5.217 ms`, edit-mode boundary length `5.425 ms`; all are below the `8.33 ms`
  frame budget.
- The historical `01.02.41` reference was `4.797 / 4.960 / 4.979 / 5.037 ms`,
  so this non-controlled comparison does not prove the expected micro-gain.
  It spans many intervening commits and followed a separate 120-codec Encoder
  device load; the result is recorded as behavior/frame-budget PASS, performance improvement
  unproven rather than a controlled regression claim.
- The first device attempt had no staged media after app-container replacement
  and stopped correctly at the fixture gate (`subtitle_count=24`). The accepted
  restaged session is `2F6FBC29-92F8-430A-80AC-A9A89E6B5A8D` under
  `ios/Reports/BetaDeviceTest/01.02.48-280-kpd-interaction-microopts-restaged-30m-1000/`.
- Cold p95 remains intentionally OPEN at `9.632 > 8.33 ms`. This synchronous
  lane does not measure real-finger touch-to-photon or dropped-frame time series.
  No TestFlight upload is claimed.
