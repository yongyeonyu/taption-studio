# Taption 01.06.66 (698)

- Release app version: `01.06.66`
- Document version: `01.06.66-ios`
- App build number: `698`

This candidate makes the complete subtitle-segment editing surface publish
synchronously for every delivered input sample, restores the required
overwrite proposal, and removes the iPad zoom plateau before 100%.

## Complete live subtitle surface

- Boundary, whole-segment and multi-selection previews publish exact changed
  frame ranges directly to the mounted retained vector scene before the owning
  input callback returns.
- Fill/border, subtitle text, fixed-size arrows, attached diamonds, guide lines,
  selection and merge styling share the same retained presentation.
- A live sample does not rebuild a full subtitle snapshot or document-cadence
  static text/fill surface. Document, undo and save state still commit once on
  release.
- Timing-only commits no longer reconfigure every resident subtitle node merely
  because the document revision changed.

## Overwrite proposal and zoom

- Closing exactly one silence gap at the neighboring subtitle boundary remains
  a plain snap with no popup.
- Fully covering a real subtitle, including across a silence row, exposes
  `Merge | Overwrite | Delete` before the model may remove that subtitle.
- Logical content width can reach the full `maximumScale` on every supported
  viewport up to 4,096 points, so 77/81/86/91/96/100% remain visually
  monotonic on a 1,366-point iPad.
- Strict source comments, product contracts and focused tests define acceptable
  alternatives and forbid partial-surface or deferred substitutes.

## Required gates

- Pass version and documentation validation.
- Execute the release checkpoint and the seven focused subtitle/zoom suites
  with nonzero execution.
- Pass a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.66 (698)` on the connected iPad.
- Treat install/readback separately from representative-project motion,
  overwrite-popup, 77-to-100% zoom and physical 4.167ms verdicts.

## Evidence status

- Seven focused simulator suites execute 230 tests with 230 passed, 0 failed
  and 0 skipped. Direct live-surface proxy: 240 samples, p95 0.0215ms and
  maximum 0.0299ms. Evidence:
  `ios/Reports/20260801-697-subtitle-live-zoom-focused-final.xcresult`.
- The unsigned generic iOS Release build succeeds with zero errors. Evidence:
  `ios/Reports/20260801-697-subtitle-live-zoom-release-build.xcresult`.
- Version and documentation validation pass. The 698 release checkpoint
  executes exactly 1 test with 1 passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/20260801-698-release-checkpoint.xcresult`.
- The signed generic iOS Release build succeeds with 0 errors and 68 existing
  compiler warnings. Bundle readback is `com.taption.app`, `01.06.66 (698)`,
  and strict code-sign verification passes. Evidence:
  `ios/Reports/20260801-698-signed-release-build.xcresult`.
- Commit/push, connected-iPad install/readback and physical behavior remain
  pending.
