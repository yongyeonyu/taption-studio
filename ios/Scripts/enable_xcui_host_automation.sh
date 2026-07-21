#!/usr/bin/env bash
set -euo pipefail

echo "Enabling Developer Tools security for physical-device XCUITest..."
sudo /usr/sbin/DevToolsSecurity -enable

echo "Allowing Automation Mode to be enabled without authentication..."
sudo /usr/bin/automationmodetool enable-automationmode-without-authentication

echo
/usr/sbin/DevToolsSecurity -status
/usr/bin/automationmodetool status

cat <<'EOF'

Host XCUITest prerequisites are configured.
If Automation Mode still reports disabled, rerun the physical-device XCUITest;
xcodebuild should enable Automation Mode on demand at test startup.

================================================================================
DEVICE-side requirements (this host script CANNOT set these; a physical-device
"Timed out while enabling automation mode" failure is almost always one of them):

  1. Settings > Privacy & Security > Developer Mode = ON  (reboot if prompted).
  2. Settings > Developer > Enable UI Automation = ON      <-- the #1 fix for the
       "enabling automation mode" timeout. This toggle is per-device and can reset
       on OS updates; confirm it is ON before every device XCUI batch.
  3. Keep the device UNLOCKED during the run (iOS 15+ requires an unlocked device
       to start a new automation session; disable the passcode or unlock first).
  4. Trust the host: connect via USB, accept "Trust This Computer", and open Xcode
       once with the device attached so the Developer Disk Image mounts.
  5. If it still times out after several attempts, the device connection state is
       stuck: reboot the iPad, reconnect, re-trust, then retry.

Run physical-device XCUI through the canonical runner
(ios/Scripts/run_connected_ipad_taption_ui_tests.py), NOT raw `xcodebuild test`,
so this host Automation Mode preflight always runs first.
================================================================================
EOF
