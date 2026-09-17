# Taption 00.02.17 (219)

- Release app version: `00.02.17`
- Document version: `00.02.17-ios`
- App build number: `219`
- Request: ship the timeline regression that came out of the failure triage. Supersedes `00.02.16 (218)`, which was uploaded before this fix existed.
- Candidate source: the final 00.02.17/219 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.4.

## Changes

- **Restore panning that starts on a silence gap.** Commit `f7b4a87f0` ("Integrate editor fixes and cut developer checkpoint 00.02.06 (208)") replaced the silence-add overlay's three pan closures with empty stubs while leaving everything around them intact: the overlay still declares `onPanBegan/Changed/Ended`, still calls them for movement that happens before the 0.4 s hold activates, and its type documentation still states the contract "movement before hold activation -> the lane's existing pan owner". `beginSubtitleEditModeSegmentPan` and `updateSubtitleEditModeSegmentPan` also still exist in `SubtitleEditModeCoordinator.swift`.
  - The practical effect was that those two methods had no production caller left, so since build 208 a drag that starts on a gap did nothing instead of scrubbing the playhead.
  - The three closures are wired back up in `SubtitleFrameTrackView`. The path was a no-op before this change, so nothing that currently works can regress.

Test-suite work that ships with the candidate but does not change app behaviour:

- Six tests were parking threads on shared pools, which starved every other work item in the process and made them fail with a semaphore timeout under parallel execution. They now run parked work on a dedicated thread (`TaptionTests/Core/TestParkedThread.swift`). This is why the same suites pass in about a second with parallelism off but failed for twelve seconds with it on.
- Two source-scan expectations were resynced with code that had since been refactored (the clip surface host moved to `TimelineClipSurfaceHostView.swift` and its frame handover became `view.bind(...)`; a multitouch-cancellation gesture now sits between the jump buttons' view builder and their padding).
- The Noise Filter style contract was resynced with its current design: the two engine cards come from a helper that owns their only card literal, level controls are shared sliders rather than segmented pickers, and there is no manual Run button because VAD starts the enabled pipeline.

## Verification before archive

- Full unit regression: **6916 tests in 516 suites, 16 issues**, of which 13 are non-passed test cases and 2 are intentional skips, giving **11 real failures**. The same measurement before this work was 18 failures.
- Every fix below was verified individually as well as in the full run: 40 cache tests, 88 tests across the cache/workspace/main-actor suites, 82 tests across the four source-scan suites, 49 tests across the three pan/contract suites.
- Static version agreement: `Scripts/validate_version.sh` at the candidate cut.

## Known issues carried into this candidate

- Eleven pre-existing failures remain, and **none is addressed here**:
  - Five are load artefacts that pass when their suites run alone and only fail inside the full run. Two of them are main-actor availability probes (they measure the runner occupying the main actor, not a product stall); the other three are `ProjectFolderImportSafetyTests`, `NLESubtitleTrimSyncTests` (a 0.2 % p95 timing overshoot) and `AISSProjectVADAssetStoreTests/concurrentSavesPublishOneCompleteVADKeyPayloadPair`.
  - Three are simulator timing: two `SubtitleMultilineTextInputViewTests` first-responder cases and one accessibility-frame case.
  - Three are `ContentViewModelTests` cut-gap alignment cases. These encode alignment behaviour and need an owner decision: when cut analysis cannot start, `ContentViewModel+WhisperRecognitionExecution` deliberately zeroes the run flag, and the tests supply a video path that does not exist, so the fallback fires.
- `AISSProjectVADAssetStore` deserves a look from its owner. Its concurrent-save test fails only under load, and while the save path already holds a lock across an atomic replace with backup/rollback, the failure is a missing `waveform-vad.key`. It became visible once the thread starvation above was fixed and more tests actually run concurrently, so it is a latent race rather than a new defect.
- One sibling regression was found and deliberately **not** changed: the subtitle-body overlay at `SubtitleFrameTrackView.swift` still passes `nil` for the same three pan closures. Its old handlers (`beginBodySubtitleDrag`, `updateBodySubtitleDrag`, `hitTestLayout`) were deleted in the same commit and replaced by the long-press merge route, so this one reads as intentional. It does mean a drag on a subtitle block currently does nothing, and that needs a device check.

## Evidence status

- This is a distribution checkpoint. It is **not** proof of physical-device behaviour. The owner was away from the device, so no interaction, timing, thermal or install/readback gate has been executed.
- Archive/signing: **PASS**. Built in the main worktree at the candidate commit, which was clean. `ios/Reports/TestFlight219/Taption-00.02.17.xcarchive` (449 MB), `generic/platform=iOS` destination, automatic signing. Log: `ios/Reports/TestFlight219/archive.log` (`** ARCHIVE SUCCEEDED **`). The archive needs the same macro-plugin workaround as a local build (`-skipPackagePluginValidation -skipMacroValidation` plus `-Xfrontend -disable-sandbox` and an explicit `-plugin-path`); `Scripts/archive_testflight.sh` does not pass them, so the first attempt failed validating the `CudaBuild` plug-in in `mlx-swift`.
- IPA export: **PASS**. `ios/Reports/TestFlight219/Export/Taption.ipa` (98,229,241 bytes), `app-store-connect` method. Log: `ios/Reports/Logs/testflight-export.log`.
- App Store Connect upload: **PASS** (2026-09-17 17:35 KST). `xcrun altool` with API key `AGB82JKGT3` and the owner-supplied Issuer ID. Delivery UUID `ebf166b8-df10-49bb-a833-180c9b236eb4`, `VERSION 219`, `PROCESSINGSTATE: VALID`, `MIN-OS-VERSION 18.0`, `UPLOAD SUCCEEDED with no errors`. Log: `ios/Reports/TestFlight219/upload.log`.
- Distribution audience: **INTERNAL_ONLY** (inherited from the previous candidate; confirm before widening).
- Physical-device install: **not performed**. The owner was away from the device.
