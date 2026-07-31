# Taption 01.06.67 (699)

- Release app version: `01.06.67`
- Document version: `01.06.67-ios`
- App build number: `699`

This candidate restores normal-mode subtitle boundary behavior while a subtitle
text editor is active, makes a completed software-keyboard hide terminate edit
mode, and removes the delayed post-release presentation seen on the 698 iPad.

## Edit-mode parity and keyboard exit

- Every real subtitle segment keeps the same boundary-arrow visibility,
  72-point hit geometry and direct boundary-drag routing in normal and edit
  modes. The active text editor no longer covers the current segment's arrows
  or attached diamonds.
- Arrow press feedback changes colour in the owning input callback.
- A completed software-keyboard hide commits the current draft, exits subtitle
  edit mode and returns the editor to normal mode. Stale responder-retention,
  focus-transfer and persistence flags cannot keep edit mode alive afterward.
- A keyboard hide caused only by connecting a hardware keyboard remains the
  single non-terminal exception unless the user explicitly requested hide.

## Immediate boundary commit and overwrite safety

- A source-backed boundary release publishes only its canonical source
  projection, rather than first publishing virtual-gap rows and requiring a
  later gesture to expose the final geometry.
- The retained vector surface preserves the terminal live-preview geometry
  until the canonical commit is synchronously applied and reconciles only
  segment IDs that structurally changed.
- A raw boundary commit cannot delete a covered real subtitle. If the visual
  proposal route is ever missed, the model rejects the mutation and requires
  the `Merge | Overwrite | Delete` proposal instead of silently overwriting.

## Required gates

- Pass version and documentation validation.
- Execute the 699 release checkpoint and focused edit-mode, keyboard,
  source-projection, overwrite and retained-surface suites with nonzero
  execution.
- Pass a serialized signed iOS Release build and strict code-sign verification.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.67 (699)` on the connected iPad.
- Treat install/readback separately from representative-project physical
  observation of edit-mode arrows, boundary release, overwrite proposal and
  software-keyboard exit.

## Evidence status

- Focused simulator regression executes 300 tests in 9 suites with 300 passed,
  0 failed and 0 skipped. Direct live-surface proxy: 240 samples, p95 0.0181 ms
  and maximum 0.0297 ms. Evidence:
  `ios/Reports/20260801-699-subtitle-edit-regression.xcresult`.
- The 699 release checkpoint executes exactly 1 test with 1 passed, 0 failed
  and 0 skipped. Evidence:
  `ios/Reports/20260801-699-release-checkpoint-r2.xcresult`.
- The serialized signed generic iOS Release build succeeds with 0 errors and
  68 existing compiler warnings. Bundle readback is `com.taption.app`,
  `01.06.67 (699)`, and strict code-sign verification passes. Evidence:
  `ios/Reports/20260801-699-signed-release-build.xcresult`.
- Commit/push, connected-iPad install/readback and physical behavior remain
  pending.
