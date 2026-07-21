# Device XCUI "Timed out while enabling automation mode" — runbook

## Symptom

Physical-device XCUITest fails at init with **`Timed out while enabling automation
mode`**, before any test function runs → `0 executed / 0 PASS / 0 FAIL`. Device
build / install / launch / readback still succeed. Observed on iPad Pro 12.9"
(6th gen), iPadOS 26.5.2, during the v360 (163012) verification (2026-07-21) and
recorded across several prior `ACTION_ITEMS` versions ("iPad Automation Mode
enablement timed out").

This is a **host/device environment** failure, not a product defect.

## Root cause (two independent gates, both required)

1. **Host (Mac) Automation Mode** — `automationmodetool` must have automation mode
   enabled without authentication, and Developer Tools security enabled. Handled by
   `ios/Scripts/enable_xcui_host_automation.sh` (needs sudo; passwordless sudo is
   set up by `ios/Scripts/setup_xcuitest_passwordless_sudo.sh`). The canonical
   runner `ios/Scripts/run_connected_ipad_taption_ui_tests.py` runs this preflight
   and refuses to start `xcodebuild` if the host gate is not satisfied.

2. **Device (iPad) UI Automation** — `Settings > Developer > Enable UI Automation`
   must be **ON**. This per-device toggle is the #1 cause of the timeout, is NOT
   settable from the host/CLI, and can reset on OS updates. Prior tooling covered
   only the host gate, so a device-side reset produced this exact timeout with a
   green host preflight.

## Fix / preflight checklist (run before every device XCUI batch)

On the **host**:

```
ios/Scripts/enable_xcui_host_automation.sh      # DevToolsSecurity + automationmodetool
/usr/bin/automationmodetool status              # expect: enabled, no authentication
```

On the **iPad**:

1. `Settings > Privacy & Security > Developer Mode` = ON (reboot if prompted).
2. `Settings > Developer > Enable UI Automation` = ON. ← the timeout fix.
3. Device UNLOCKED during the run (iOS 15+ requires an unlocked device to start a
   new automation session; disable passcode or unlock first).
4. Trust the host: USB connect, accept "Trust This Computer", open Xcode once with
   the device attached so the Developer Disk Image mounts.
5. If it still times out after several attempts, the device connection state is
   stuck → reboot the iPad, reconnect, re-trust, retry.

## Run through the canonical runner (not raw xcodebuild)

Always invoke physical-device XCUI via
`ios/Scripts/run_connected_ipad_taption_ui_tests.py`, which runs the host
Automation Mode preflight first and records evidence. Invoking `xcodebuild test
-destination platform=iOS,id=<udid>` directly skips the host preflight and is the
likely reason the v360 device run timed out (its evidence was written under a
custom `v417-kpd-v360-device-xcui-*` path, not the runner's output tree).

## Sources

- [Appium XCUITest Driver — Real Device Configuration](https://appium.github.io/appium-xcuitest-driver/7.3/preparation/real-device-config/)
- [Appium XCUITest Driver — Troubleshooting](https://appium.github.io/appium-xcuitest-driver/11.11/troubleshooting/)
- [appium/skills — xcuitest-real-device-config](https://github.com/appium/skills/blob/main/skills/xcuitest-real-device-config/SKILL.md)
