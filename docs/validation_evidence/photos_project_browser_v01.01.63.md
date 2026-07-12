# Photos project-browser reopen — 01.01.63 (195)

Date: 2026-07-12  
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5  
Installed app: `01.01.63 (195)`

## Scope

Close the real Photos-backed project-browser gate using a current PhotoKit asset,
the production managed `.aissproj` save path, and a real project-row tap.

## Candidate audit

Three Photos identifiers were found in existing Taption edit sidecars. A
temporary device-only PhotoKit probe showed one current asset and two stale
identifiers. The probe code was removed after its result bundle was retained.

The permanent Debug/internal fixture now discovers sidecar identifiers without
hardcoding device data and resolves the first available PhotoKit asset.

## Validation

- version validation: PASS.
- generic iOS build: PASS.
- fixture policy tests: `4/4` PASS.
- project-browser Photos reopen XCUITest: `1/1` PASS.
- installed app version/build: `01.01.63 (195)`.
- analyzer: `status=passed`, failures `0`, missing steps `0`, invalid JSON `0`.

The single current trace contains:

- `project_row_touch_down` and `project_browser_dismiss_started`;
- `recent_project_opened`, background load and interactive shell;
- first subtitle paint for 320 cues;
- `project_photo_video_restore_requested` and `project_photo_video_loaded`;
- runtime PhotoKit asset attachment for one video clip;
- `project_photo_video_restored` and `project_photo_video_player_ready`;
- `project_open_complete` with a ready player.

## Timing

| From row touch | Elapsed |
| --- | ---: |
| Interactive shell | 28ms |
| First subtitle paint | 35ms |
| Photos media/open complete | 278ms |
| Player ready | 441ms |

## Visual proof

The first capture shows `Taption Photos Project Browser Fixture` in the real
Projects sheet. The second shows the reopened Photos video, 320-row subtitle
editor, waveform and advancing playhead without a blank preview.

## Evidence paths

- `ios/Reports/TestResults/photos-project-identifier-probe-ipad-193.xcresult`
- `ios/Reports/TestResults/photos-project-browser-policy-ipad-195.xcresult`
- `ios/Reports/TestResults/photos-project-browser-reopen-ipad-195.xcresult`
- `ios/Reports/BetaDeviceTest/photos-project-browser-reopen-ipad-195/`
- `ios/Reports/Logs/photos-project-browser-generic-build-195.log`

## Proof boundary

Build 194 proved PhotoKit resolution but was blocked by a file-only automation
readiness condition; it did not produce a reopen verdict. Build 195 fixed that
automation seam and proved the complete project-browser reopen chain. This does
not claim manual Photos picker UX, which is a different surface.
