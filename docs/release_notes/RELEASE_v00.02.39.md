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
- Candidate source `677f74d0250dcee4d766902aee5369567035d132` was committed and pushed to `origin/main`, including the two previously local commits. GitHub reported `protected=false`; the candidate had no registered status contexts, check runs or Actions runs. This is not a CI pass claim.
- Archive/export/upload completed with Xcode 27 and the repository build lock. Archive and IPA readback matched `com.taption.studio`, `00.02.39 (243)` and the candidate source SHA. IPA SHA-256: `4fe408621535b27feaed2b9ef629361252f29cf045bf5e977bfbeea872c287d8`. Signing and ZIP integrity checks passed.
- App Store Connect delivery `ff953000-5651-455a-8d03-aa0d9c3c8c56` is `VALID` / `INTERNAL_ONLY`. API and browser readback confirmed build 243 in Internal (67 builds, one tester), with the build marked Testing. The tester page reported installed `00.02.39 (243)`; this server observation does not establish independent physical launch or behavior. Evidence: `ios/Reports/ALL930R257/asc-readback-243.json`, `browser-readback.md`, `archive-readback.json`, `ipa-readback.json` and `upload.log`.
- OPEN: candidate device installation/launch, `CLP929R254`, `EDX929B255`, `KBD928R252`/`KBD928V248`, `CLP928R251`, keyboard/caret after editing playback, row appearance and remaining split/silence measurements, plus real AUDI_A6 HEVC 10-bit/B-frame smart-cut output, timing and independent player/subtitle-track checks. See `temp.md` and `test.md`.
