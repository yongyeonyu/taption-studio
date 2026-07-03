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
EOF
