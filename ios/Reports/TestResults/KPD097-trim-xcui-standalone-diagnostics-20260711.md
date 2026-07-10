# KPD-097 Trim XCUITest Standalone Diagnostics

## Environment

- Simulator: iPad Air 11-inch (M4), iOS 26.5, `974EE90C-BFCB-4CAA-ACA9-2EFAB4A979D2`
- Branch tip at rerun: `c0364bf80` (contains KPD-096 and Dex handoff commits)
- Before each test, `com.taption.app` and `com.taption.appUITests.xctrunner` were terminated and uninstalled.
- Each test ran alone with its own xcresult.

## Results

1. `testNLEClipControlsAndMergePopupForcedFixture`
   - Result: FAIL, 0 passed / 1 failed.
   - Failure: `Missing diagnostics event nle_multiclip_forced_fixture in latest.jsonl; recent=[]`.
   - Xcresult: `ios/Reports/TestResults/KPD097-trim-controls-standalone-20260711T015131.xcresult`.
   - Log: `ios/Reports/Logs/kpd097-trim-controls-standalone-20260711T015131.log`.
   - Activity: app launched, reached `screen.editor`, then waited 12 seconds for the missing event.

2. `testNLEClipTrimAdjustLogsLatencyForcedFixture`
   - Result: FAIL, 0 passed / 1 failed.
   - Failure: `Missing diagnostics event nle_multiclip_forced_fixture in latest.jsonl; recent=[]`.
   - Xcresult: `ios/Reports/TestResults/KPD097-trim-latency-standalone-20260711T015240.xcresult`.
   - Log: `ios/Reports/Logs/kpd097-trim-latency-standalone-20260711T015240.log`.
   - Activity: app launched, reached `screen.editor`, then waited 12 seconds for the missing event.

## Diagnostics Path Evidence

After the second standalone failure, `xcrun simctl get_app_container ... com.taption.app data` resolved the live app container, but all expected diagnostics paths were absent:

```text
absent: tmp/TaptionTemporaryWorkspace
absent: tmp/TaptionTemporaryWorkspace/Diagnostics
absent: tmp/TaptionTemporaryWorkspace/Diagnostics/Automation
```

There was therefore no `latest.jsonl` or `input.jsonl` to attach. The XCUITest activity tree contains no failure-associated attachment; it only confirms normal app launch and `screen.editor` existence before the diagnostics wait failed. All three KPD-093 trim tests still inject `AISS_NLE_CLIP_TRIM_HANDLES=1`; these two additionally inject `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` through `launchAppWithLocalFixture`.

## Boundary

This rerun proves a repeatable local-fixture diagnostics-workspace creation failure after clean container resets. It does not prove a trim behavior regression because both tests fail before reaching their trim interactions.
