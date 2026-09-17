# Taption 00.02.16 (218)

- Release app version: `00.02.16`
- Document version: `00.02.16-ios`
- App build number: `218`
- Request: ship the fixes that came out of the post-merge review. Supersedes `00.02.15 (217)`, which was uploaded before this fix existed and therefore does not match main.
- Candidate source: the final 00.02.16/218 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.4.

## Changes

- **Stop the editor crashing on a theme role it does not have.** `EditorChromePalette.roleColor` called `preconditionFailure` when a role binding was absent, in three places. Two of them read the user's own theme catalog, and a theme persisted under an older schema can legitimately be missing a role that newer code asks for -- so opening the editor with such a theme would terminate the app during a render pass, where there is no useful recovery.
  - The two user-catalog sites now fall back to the bundled catalog before giving up, so an older theme degrades to the shipped colours instead of crashing.
  - All three sites now trap with `assertionFailure` and return `.primary` rather than `preconditionFailure`. The change is confined to the path that previously crashed: no role that resolves today resolves differently, so no working theme renders any differently.

## Verification before archive

- Full simulator regression including the two suites that were missing from the lane: **2002 tests, 7 failures, 1 skipped**, 118 suites.
- Against the 00.02.15 run the delta is favourable and nothing is new:
  - The four `AVAssetExportSessionFeasibilityTests` failures are **gone**. They do not appear in this run at all, which confirms the earlier read that they were a transient simulator export-session failure rather than a code regression.
  - `TaptionTemporaryWorkspaceTests` drops from 4-6 issues when run alone to **1 issue** here (`cancelledVerifiedMigrationPreservesOriginalAndResumes`). See the known issue below.
  - The six baseline failures are unchanged.
- Cut-analysis boundary suite: **13/13 passed**, including the 1.3.4 pins.
- Static version agreement: `Scripts/validate_version.sh` at the candidate cut.
- `git diff --check`: passed before the release cut.

## Known issues carried into this candidate

- Six pre-existing failures, unchanged and unrelated to this change: three `ContentViewModelTests` cut-gap alignment tests, `MenuStyleConsistencyTests/noiseFilterUsesSharedPopupCardsAndFooterActions`, `WaveformExtractionMainActorOffloadTests/mainActorStaysAvailableWhileWaveformExtractionRuns` and `MainActorAvailabilityProbeTests/idleMainActorReportsNoStall`. **Not addressed here.** Each needs an owner decision plus device validation: the cut-gap tests encode alignment behaviour, the menu test asserts a shared-component refactor that was never applied to `AudioEnhancementView.swift`, and the two main-actor tests measure real blocking that would need concurrency work. Changing them blind would ship unverified behaviour edits.
- `TaptionTemporaryWorkspaceTests` still fails one to six tests depending on the run, always with `NSPOSIXErrorDomain Code=24` (EMFILE). Investigated and **not an app defect**: every `FileHandle` in `CaptionGzip` is closed in a `defer`, `compression_stream_destroy` matches every `compression_stream_init`, the one raw `open()` is closed, and the workspace code uses no file handles at all. The failure count tracks run pressure (6 alone with parallelism on, 2 with it off, 1 inside a 2002-test run), which is a resource signature. It is also **not a regression from `ee74f8032`** -- an earlier claim that it was is withdrawn, because the 2026-09-01 comparison ran this suite inside a 7275-test run rather than alone, so the two are not comparable.
- Coverage gap, still open: the standard lane covers 116 of the 557 suites in the manifest. `TaptionTemporaryWorkspaceTests` and `TaptionCutAnalysisRuntimeBoundaryTests` appear in none of the allowlist, quarantine or excluded lists, so they never ran until they were added by hand here. That is why a two-week-old change went unnoticed. Recommend generating a fourth bucket for these and running it in the simulator lane.

## Evidence status

- This is a distribution checkpoint. It is **not** proof of physical-device behaviour. The owner was away from the device, so no interaction, timing, thermal or install/readback gate has been executed.
- Archive/signing: **PASS**. Built in the main worktree at the candidate commit, which was clean. `ios/Reports/TestFlight218/Taption-00.02.16.xcarchive` (450 MB), automatic signing, team `4FWG8XXYM7`, bundle `com.taption.studio`. Log: `ios/Reports/TestFlight218/archive.log` (`** ARCHIVE SUCCEEDED **`, zero error lines).
- IPA export: **PASS**. `ios/Reports/TestFlight218/Export/Taption.ipa` (98,224,533 bytes), `app-store-connect` method. Log: `ios/Reports/Logs/testflight-export.log`.
- App Store Connect upload: **PASS** (2026-09-17 14:31 KST). `xcrun altool` with API key `AGB82JKGT3` and the owner-supplied Issuer ID. Delivery UUID `27fefedb-93de-4c77-b781-99f2a5d10a1b`, `VERSION 218`, `BUNDLE-SHORT-VERSION-STRING 00.02.16`, `UPLOAD SUCCEEDED with no errors`. Log: `ios/Reports/TestFlight218/upload.log`.
- Processing state: **VALID** (`PROCESSINGSTATE: VALID`, `MIN-OS-VERSION 18.0`).
- Distribution audience: **INTERNAL_ONLY**.
- Physical-device install: **not performed**. The owner was away from the device.
