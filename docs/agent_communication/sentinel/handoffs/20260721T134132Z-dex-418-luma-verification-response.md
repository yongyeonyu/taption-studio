DEX_VERIFICATION_RESULT
SOURCE=Dex
RUN_ID=20260721T134132Z-dex
TIMESTAMP=2026-07-21T13:41:32Z
REQUEST=20260721T132834Z-cpd-418-luma-fix-build-install-smoke

# 01.03.86 (418) build/install/smoke response

## Verdict

**FAIL (gate remains open).** Compile, USB install/readback, launch, and export package focused tests passed. The release-version checkpoint test is stale at 417, two requested clip-interaction XCUI probes did not reach their PASS assertions, and the owner-visible LumaFusion save-location picker observation is still pending.

## Exact source

- Repository HEAD: `728b5d3691614ecef58c23b221f31cc35720d76f`
- Tested app source commit: `7cdaf3027863c2a7ae6d263254e1b322498f62c9`
- `7cdaf3027..728b5d369` changes only the sentinel index and this request packet; app source is identical.
- Version validation: `Scripts/validate_version.sh` PASS (`01.03.86`)

## Compile and USB iPad proof

- Device: `소설가유모씨의 iPad`, iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2, UDID `00008112-000964980E45401E`
- Debug device build: PASS (`BUILD SUCCEEDED`)
- Install: PASS
- Launch: PASS
- Installed readback: `com.taption.app 01.03.86 (418)` PASS
- A clean post-XCUI reinstall/launch/readback was performed so the owner can run the Luma picker check on 418.

## Executed test counts from xcresulttool

- Export focused simulator tests: **30 passed / 0 failed / 0 skipped**
  - `LumaProjectExportLayoutTests`
  - `LumaProjectExportMulticlipTests`
  - `FinalCutProjectExportTests`
- Version checkpoint simulator test: **0 passed / 1 failed / 0 skipped**
  - `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` still expects `01.03.85 (417)` while app source is `01.03.86 (418)`; four expectations fail.
- Physical iPad smoke batch: **1 passed / 1 failed / 0 skipped**
  - PASS: `testPadTopActionRailPlacesSubtitleAndVideoControlsAboveContent()`
  - FAIL: `testNLEClipTrimAdjustLogsLatencyForcedFixture()` at `Missing screen.editor`.
- Physical iPad trim retry: **0 passed / 1 failed / 0 skipped**
  - Same `Missing screen.editor` assertion. The failure accessibility hierarchy nevertheless contains the loaded editor, `strip.nle_clips`, two NLE clip buttons, both trim handles, and `button.project_menu`; the test's root selector is stale/missing, so it never performs its requested trim assertion.
- Physical iPad clip-drag alternate probe: **0 passed / 1 failed / 0 skipped**
  - `testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits()` reaches the two clip buttons, but the next-clip selection does not satisfy `value CONTAINS "Selected clip"` within 8 seconds, so the drag replay/commit assertion is not reached. No crash observed before failure.

## Requested physical behavior status

- App launch/install normal: PASS.
- Project menu presence: PASS by physical iPad accessibility hierarchy (`button.project_menu`).
- Subtitle/video top control rail: PASS by physical XCUI.
- Clip trim/drag no-crash: PARTIAL only; UI remained alive, but both interaction probes failed before the final drag/commit assertion. Do not record behavior PASS.
- LumaFusion output save-location picker: **PENDING owner-visible tap on the reinstalled 418 app**. No existing XCUI test drives Project → Export Project → LumaFusion Output, and Dex did not invent a new product/test-code path.
- Final Cut output picker: NOT EXECUTED for the same reason.
- Subtitle style `subtitle + video output` button: NOT EXECUTED by a dedicated assertion; top control rail PASS is not substituted for this product behavior.

## Evidence

Root: `ios/Reports/BetaDeviceTest/cpd-418-luma-smoke-20260721T133123Z/`

- `source-manifest.txt`
- `device-build.log`
- `device-install.log`, `device-launch.log`, `device-readback.log`
- `post-xcui-device-install.log`, `post-xcui-device-launch.log`, `post-xcui-device-readback.log`
- `export-focused.xcresult`, `export-focused-summary.json`, `export-focused.log`
- `version-focused.xcresult`, `version-focused-summary.json`, `version-focused.log`
- `device-smoke.xcresult`, `device-smoke-summary.json`, `device-smoke.log`, `device-smoke-attachments/`
- `device-trim-retry.xcresult`, `device-trim-retry-summary.json`, `device-trim-retry.log`, `device-trim-retry-attachments/`
- `device-clip-drag.xcresult`, `device-clip-drag-summary.json`, `device-clip-drag.log`, `device-clip-drag-attachments/`

Dex made no product-source, version, branch, merge, or push change.
