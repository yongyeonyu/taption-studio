# Taption 00.02.15 (217)

- Release app version: `00.02.15`
- Document version: `00.02.15-ios`
- App build number: `217`
- Request: consolidate every open branch and worktree onto main, then cut one TestFlight candidate carrying all of it. The owner is away from the device, so this candidate is built and validated statically only.
- Candidate source: the final 00.02.15/217 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime moves from sealed 1.3.3 to sealed 1.3.4.

## Changes

Four branches are merged into main for the first time together; none of them had previously been compiled against the others.

- **Cut-analysis runtime 1.3.4** (`feature/cut-runtime-1.3.4`). Link the app against the sealed 1.3.4 runtime. All four version owners move together: the xcframework and its binary/distribution/profile/sources seals, the generated `DependencyVersions.json`, the boundary pin test and the help version catalog. Binary 25/25, distribution 4/4, profile 1/1, sources 8/8 verified.
- **Cut-analysis thermal pacing** (`feature/thm907k004-analysis-checkpoint`, THM907K004). The sealed cut-analysis path was the only long media pipeline with no checkpoint: it had zero, so a cold decode could start inside a live gesture and a hot device stayed at full analysis speed. Add `BackgroundAnalysisCheckpointPolicy.checkpoint()` before `analyzer.prepare`, `analyzer.analyze` and `analyzer.transitionDiagnostics`, matching the nine checkpoints the other pipelines already use. `.deviceValidation` is exempt through `pacesForInteractionAndHeat`, because that intent exists to time the runtime itself and a wait added for the user would be recorded as runtime work.
- **Retire the multi-pass diagnostic flag** (`chore/retire-allows-multi-pass-diagnostic`). The burned-subtitle writer builds its video input with a nil `outputSettings` dictionary, so it appends VideoToolbox-compressed samples and multi-pass can never apply. The flag was only ever surfaced as an `allows_multi_pass` log field, which reads as a real encoder setting and misled an earlier performance analysis.
- **Wider NLE seek-preview cache lane** (`fix/nle-seek-preview-cache-cap`). A seek-preview entry is one full-length proxy per source, not a set of small artifacts. At 960x540/60fps the 512 MiB lane seated about nineteen minutes of source, so a longer source ran its entire encode and was then rejected on store with `NSCocoaErrorDomain 640` -- 610,192,267 bytes against a 536,870,912 byte ceiling, with no retry, fallback or warning. The lane moves to 1 GiB (about thirty-seven minutes) and the aggregate from 2 GiB to 3 GiB so the three lane ceilings still fit inside it.

## Verification before archive

- Full simulator regression on the merged tree: **1956 tests, 10 failures, 1 skipped**. Against the `DEV917C2` main baseline (1956 tests, 6 failures, 1 skipped) the delta is four failures, all in `AVAssetExportSessionFeasibilityTests`, all reporting `exportSessionUnavailable`.
- Those four are **environmental, not a code regression**: run alone on the same merged tree the suite is 7/7 green. The simulator's export session could not be created during the concurrent full run.
- Cut-analysis boundary suite: **13/13 passed**, including the two new contract tests `sealedAnalysisYieldsToEditingAndHeatBeforeEveryRuntimePhase` and `onlyDeviceValidationRunsSkipPacingBecauseTheirTimingIsMeasured`, and the 1.3.4 pins `canonicalV1_3DistributionIsTheOnlyActivePackage` and `projectReferencesOnlyCanonicalRuntimeAsActiveProduct`.
- NLE cache budget: `managedCacheBudgetKeepsAggregateAtThreeGiB` and `managedCacheLaneCeilingsFitInsideTheAggregateBudget` both passed. Lane ceilings are 1 GiB + 512 MiB + 1 GiB = 2.5 GiB inside a 3 GiB aggregate.
- Dependency version catalog: `build_dependency_version_catalog.py check` reports 47 entries OK.
- Static version agreement: `Scripts/validate_version.sh` at the candidate cut.
- `git diff --check`: passed before the release cut.

## Known issues carried into this candidate

- Six pre-existing failures are unchanged from the main baseline and are unrelated to these four merges: three `ContentViewModelTests` cut-gap alignment tests, `MenuStyleConsistencyTests/noiseFilterUsesSharedPopupCardsAndFooterActions`, `WaveformExtractionMainActorOffloadTests/mainActorStaysAvailableWhileWaveformExtractionRuns` and `MainActorAvailabilityProbeTests/idleMainActorReportsNoStall`.
- `TaptionTemporaryWorkspaceTests` is classified device-hostile, so it is not part of the normal regression lane. Run alone it reports 33 tests with 4-6 issues across repeats, all in the migration and inventory tests and all carrying `NSPOSIXErrorDomain Code=24 "Too many open files"`. Two runs produced different issue counts and different failing assertions, so it is flaky under simulator filesystem pressure rather than failing on a fixed assertion. It is not attributed to these merges: the failures are in migration and inventory paths that none of the four changes touch, and the budget tests in the same file pass. **Not resolved here and not proven environmental -- it needs a clean-simulator rerun.**
- `EditorChromePalette.roleColor` calls `preconditionFailure` when a theme role binding is missing. A user theme persisted under an older schema could therefore crash the editor during render. Left unchanged: replacing the crash with a colour fallback changes rendered output and must not ship without a device check.

## Evidence status

- This is a distribution checkpoint. It is **not** proof of physical-device behaviour. The owner was unable to run the device, so no interaction, timing, thermal or install/readback gate has been executed for this candidate.
- Archive/signing: **PASS**. Built in the main worktree at the candidate commit `59570036f`, which was clean. `ios/Reports/TestFlight217/Taption-00.02.15.xcarchive` (449 MB), automatic signing, team `4FWG8XXYM7`, bundle `com.taption.studio`. Log: `ios/Reports/TestFlight217/archive.log` (`** ARCHIVE SUCCEEDED **`, zero error lines).
- IPA export: **PASS**. `ios/Reports/TestFlight217/Export/Taption.ipa` (98,228,797 bytes), `app-store-connect` method. The embedded profile carries team `4FWG8XXYM7` and has neither `ProvisionedDevices` nor `ProvisionsAllDevices`, so it is an App Store distribution profile rather than ad hoc or enterprise. Log: `ios/Reports/Logs/testflight-export.log`.
- App Store Connect upload: **BLOCKED**. `Scripts/upload_testflight.sh` requires `ASC_API_KEY` and `ASC_API_ISSUER`. The key ID `AGB82JKGT3` and its `~/.appstoreconnect/private_keys/AuthKey_AGB82JKGT3.p8` are present; the Issuer ID is not stored anywhere on this machine -- not in the repository, the shell profiles, `~/.zsh_history`, `~/.appstoreconnect` or the workspace notes. It was supplied interactively by the owner for build 216. The script refuses to submit without it, so **nothing was sent to Apple**.
- Processing state: **not applicable**, no upload occurred.
- Physical-device install: **not performed**. The owner was away from the device.

### To finish the upload

```bash
cd "/Users/u_mo_c/Documents/taption studio/ios"
ASC_API_KEY=AGB82JKGT3 ASC_API_ISSUER=<issuer-uuid> \
  IPA_PATH="$PWD/Reports/TestFlight217/Export/Taption.ipa" \
  bash Scripts/upload_testflight.sh 2>&1 | tee Reports/TestFlight217/upload.log
```

The archive and IPA are already built and signed, so this is the only remaining step. No rebuild is needed.
