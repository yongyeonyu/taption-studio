# Taption 00.02.39 (243)

- Release app version: `00.02.39`
- Document version: `00.02.39-ios`
- App build number: `243`
- Delivery request: `ALL930R257`
- Feature requests: `CLP929R254`, `EDX929B255`, `LLC929F253`, `PLB928R249`, `KBD928R252`, `CLP928R251`, `BGT929P256`

## Changes

- Preserve subtitle identity and Undo when clip reorder settling fails or returns to the original order.
- Coalesce Korean text composition into usable Undo steps; retain the editor and caret after merging; keep time fields above the keyboard and show read-only delete controls as disabled.
- Add smart-cut export for hard-cut timelines: copy eligible compressed video samples, re-encode boundary GOPs, and optionally write a soft subtitle track. Boundary re-encoding is not bit-for-bit lossless.
- Reduce playback-boundary publication and reuse subtitle overlay identities; retain keyboard responders across scrub-related remounts.
- Allow horizontal clip movement from the subtitle area while preserving vertical scrolling and subtitle taps.
- Apply bounded silence-deletion/merge edits and reuse unaffected subtitle-row presentations.
- Precompile localization patterns, defer SRT formatting, decode Help images and scan temporary storage off the main thread, and improve Apple speech-model reservation handling.
- Include the previously local main commits `7906b33e5` and `d93dbd50e` in this delivery.

## Evidence status

- Pre-cut functional source: the requested nine simulator suites executed 775 tests, all passed, zero failed/skipped. Exact suite counts and selectors are in `ios/Reports/ALL930R257/suite-readback.json` and `focused-tests.json`; raw result: `focused-r1.xcresult`. Source fingerprints did not change during execution.
- Xcode's post-test simulator diagnostic collection timed out at 600 seconds; the test runner and xcodebuild exited successfully. This is not a test failure.
- Earlier iPad measurements are retained in `ios/Reports/BGT929P256/` and the related request reports. They do not establish this candidate's installation or owner-touch behavior. Owner-listed failures outside the requested nine suites were not rerun or closed by this pass.
- Candidate archive/export/upload, App Store processing and Internal-group readback are pending.
- OPEN: candidate device installation/launch, `CLP929R254`, `EDX929B255`, `KBD928R252`/`KBD928V248`, `CLP928R251`, keyboard/caret after editing playback, row appearance and remaining split/silence measurements, plus real AUDI_A6 HEVC 10-bit/B-frame smart-cut output, timing and independent player/subtitle-track checks. See `temp.md` and `test.md`.
