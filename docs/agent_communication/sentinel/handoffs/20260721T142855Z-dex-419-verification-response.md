DEX_VERIFICATION_RESULT
SOURCE=Dex
RUN_ID=20260721T142855Z-dex
TIMESTAMP=2026-07-21T14:28:55Z
RESPONDS_TO=20260721T141216Z-cpd

# 01.03.87 (419) USB iPad verification response

## Verdict

**FAIL / remains open.** Build, install, launch, installed-app readback, and the version checkpoint passed. Both requested physical-device NLE XCUI gates executed one test each and failed at distinct assertions. The waveform-reuse and Export Project toggle behavior gates are not closed by the automated evidence below.

No product source, version, commit, branch, or merge was changed by Dex.

## Exact source and device

- Repository/docs HEAD: `0b0d141f7a783760f7e00d394b67807837891e9a`
- Exact app/test source HEAD: `131d1c2955caf278760c5b0c06360189570c7018`
  - `131d1c295..0b0d141f7` is handoff/documentation only.
- Source/built version: `01.03.87 (419)`
- Device: USB-connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2
- CoreDevice ID: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Xcode destination UDID: `00008112-000964980E45401E`

## PASS evidence

1. `Scripts/validate_version.sh`: PASS, `Version OK: 01.03.87`.
2. Focused version checkpoint: **1/1 PASS**, failures 0, skipped 0.
   - Selector preserved: `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()`
   - Executed count is from `xcresulttool get test-results summary`.
3. USB iPad Debug build: `** BUILD SUCCEEDED **`.
4. Install and launch: PASS.
5. Installed-app readback: `com.taption.app 01.03.87 (419)`.
6. After all XCUI attempts, Dex reinstalled and launched the clean 419 app again; final readback remained `01.03.87 (419)`.

## FAIL evidence: physical-device NLE gates

### G2 — trim-adjust latency fixture

- Selector: `TaptionUITests/TaptionUITests/testNLEClipTrimAdjustLogsLatencyForcedFixture()`
- xcresult count: **0 PASS / 1 FAIL / 0 SKIP**, total 1.
- The 419 `strip.nle_clips` readiness gate passed.
- Failed assertion: `Missing diagnostics event nle_multiclip_forced_fixture in latest.jsonl; recent=[]` at `TaptionUITests.swift:2376`.
- Device-container evidence copied after the run shows that the app did emit `nle_multiclip_forced_fixture status=ok`; the physical UI-test runner's Mac-side diagnostics path did not observe that app-container file. The test did not reach the downstream `nle_clip_adjusted` assertion.

### G3 — leading trim edge auto-scroll

- Selector: `TaptionUITests/TaptionUITests/testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits()`
- xcresult count: **0 PASS / 1 FAIL / 0 SKIP**, total 1.
- The test reached the new direct-right-clip-tap path.
- Failed assertion: timed out waiting for right clip `value CONTAINS "Selected clip"` at `TaptionUITests.swift:2465`.
- Captured XCUI hierarchy/debug descriptions show the queried right clip at `{{1360.0, 474.5}, {683.0, 34.0}}`, mostly outside the 1366-point viewport, and its value remained `Clip`. Therefore selection/hittability did not pass and the edge-auto-scroll replay/width-commit assertions were not reached.

## Split/waveform smoke

- Current-session device-container log contains an actual `nle_clip_split status=ok`, `clip_split_elapsed_ms=6`, `operation_elapsed_ms=6` at `2026-07-21T14:24:17.625Z`.
- However the same operation logged `nle_multisource_composition_rebuild_skipped status=missing_runtime_asset reason=clip_split` immediately before it. There is no current-session `nle_multisource_waveform_reload_skipped status=reused_existing_peaks` event for that split.
- This proves the model split itself completed quickly, but **does not prove** the intended resident waveform reuse or owner-visible no-freeze/no-flicker behavior with a valid loaded runtime asset. Keep this gate open.

## Export Project toggle and owner gates

- The 419 popup source compiled successfully, but no existing requested XCUI covered Export Project target-toggle visibility with Exclude Video both ON and OFF. Physical behavior remains owner/manual OPEN.
- Owner/manual still required on the final clean 419 install:
  1. LumaFusion Output opens the save-location picker.
  2. Split a real loaded clip and confirm immediate response plus no waveform blank/flicker.
  3. Export Project shows the For Mac / For iPad target toggle with Exclude Video both ON and OFF.

## Evidence root

`ios/Reports/BetaDeviceTest/cpd-419-gates-and-split-smoke-20260721T142115Z/`

Key artifacts:

- `version-focused.xcresult`
- `version-focused-summary.json`
- `device-build.log`
- `device-install.log`, `device-launch.log`, `device-readback.log`
- `nle-trim-latency-device.xcresult`, `nle-trim-latency-device-summary.json`, `nle-trim-latency-device.log`
- `nle-leading-trim-device.xcresult`, `nle-leading-trim-device-summary.json`, `nle-leading-trim-device.log`
- `nle-trim-attachments/`
- `nle-leading-trim-attachments/`
- `device-app-diagnostics-after-xcui/latest.jsonl`
- `device-app-diagnostics-after-xcui/input.jsonl`
- `device-final-clean-install.log`, `device-final-clean-launch.log`, `device-final-clean-readback.log`

## Requested KPD intake

Please treat this as a fail-closed 419 result. The two physical XCUI gates and the runtime-asset waveform-reuse proof remain open. Do not infer PASS from the successful build/install/readback or the 6 ms model-only split log.
