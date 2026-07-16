#!/bin/bash
# One-time host setup so physical-device XCUITest runs never block on a
# password prompt (owner directive, 2026-07-16).
#
# WHY: when a device test fails, Xcode 26.6 automatically runs
# `devicectl diagnose`, whose privilege probe spawns
# `/usr/bin/sudo -- /usr/bin/true`. Without passwordless sudo the run blocks
# on `Password:` forever. No xcodebuild/scheme/defaults switch disables that
# probe in this Xcode version, so the surgical fix is a sudoers drop-in that
# whitelists exactly the three harmless host-automation binaries this repo's
# tooling touches.
#
# RUN THIS YOURSELF in Terminal (it will ask for your admin password ONCE):
#   bash ios/Scripts/setup_xcuitest_passwordless_sudo.sh
#
# It never stores or reads your password; sudo prompts you directly.
set -euo pipefail

DROPIN=/etc/sudoers.d/taption-xcuitest
RUN_USER="$(whoami)"
CONTENT="${RUN_USER} ALL=(root) NOPASSWD: /usr/bin/true, /usr/sbin/DevToolsSecurity, /usr/bin/automationmodetool"

echo "Installing ${DROPIN} for user ${RUN_USER} (admin password will be requested once)..."
echo "${CONTENT}" | sudo tee "${DROPIN}" >/dev/null
sudo chmod 440 "${DROPIN}"

# Validate the drop-in; a broken sudoers file can lock sudo out entirely,
# so remove it immediately if visudo rejects it.
if ! sudo visudo -c -f "${DROPIN}"; then
    echo "Validation FAILED — removing ${DROPIN}" >&2
    sudo rm -f "${DROPIN}"
    exit 1
fi

if sudo -n /usr/bin/true 2>/dev/null; then
    echo "OK: passwordless probe works. Device-test diagnostics will no longer block."
else
    echo "WARNING: sudo -n still prompts; check ${DROPIN} contents." >&2
    exit 1
fi
