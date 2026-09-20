# Taption 00.02.30 (233)

- Release app version: `00.02.30`
- Document version: `00.02.30-ios`
- App build number: `233`
- Requests: `BGR920A001`, `AVS920D001`

## Changes

- Persist the burned-export renderer timing trace before frame-count validation and emit a structured mismatch event with job ID, frame range, expected and actual counts, and Reader status.
- Correct the independent 59.94 fps media fixture timescale and its frame-marker/audio-pulse generation so the fixture represents exact source cadence.

## Evidence status

- On the iPad Pro 12.9-inch (6th generation), the 59.94 fps MP4 resume fixture passed: 1 executed, 1 passed, 0 failed, 0 skipped. The decoded output contained frame markers 0...719 and 12 expected 48 kHz audio pulses (`ios/Reports/REL920D001/ipad-mp4-59_94-correct-fixture.xcresult`).
- The focused BGR and AVS content-sync set passed on the same source snapshot before the 233 version cut: 30 executed, 30 passed, 0 failed, 0 skipped (`ios/Reports/REL920D001/ipad-focused-no-webm.xcresult`).
- WebM/AV1 resume did not complete. The device job remained in `renderingVideo` for `[0,300)` with no committed chunks and no progress events; the run was stopped after more than 3.5 minutes. It is not counted as a pass (`ios/Reports/REL920D001/ipad-webm-av1-rerun.log`, `ipad-webm-av1-job.json`).
- Main commit `94c3ea544e77f1fc8ecc0b107fb75ae7ecd0d9df` was pushed, and its developer build `00.02.30 (233)` was installed on the iPad Pro 12.9-inch (6th generation), iOS 27.0. `devicectl` read back the version/build and the app's `TaptionBuildProvenance.commit_sha` matched that SHA (`ios/Reports/REL920D001/ipad-candidate-233-focused.log`).
- The exact-candidate focused XCTest ran 31 tests: 30 passed, 1 failed, 0 skipped. The failure occurred while the MOV test generated its XCTest source fixture: `AVAssetWriter.append` returned `AVFoundationErrorDomain -11819`. All other tests, including the version checkpoint and five AVS content-sync selectors, passed. An isolated rerun of the MOV selector passed 1/1; the initial full-suite failure remains open as intermittent fixture behavior (`ipad-candidate-233-focused-tests.xcresult`, `ipad-candidate-233-mov-repro.xcresult`).
- The XCTest host used temporary signing entitlements that omit the product's unavailable Background GPU/iCloud entitlements. This proves foreground device rendering only; background GPU, lock/relaunch recovery, actual-project Photos style/playback, and WebM/AV1 remain open.
- The prior candidate 231 AVS full matrix had 13 executed, 12 passed, 1 failed, 0 skipped; the remaining failure is a 44.1 kHz video Reader timeout. Photos playback observation is unverified.
- The owner requested TestFlight distribution on 2026-09-20. The read-only App Store Connect lookup found no uploaded build 233; the Internal group existed with one installed tester. Archive, upload, group assignment, tester visibility and TestFlight-client installation are pending and must be recorded separately.
