#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

EXPECTED_BUNDLE_ID="${EXPECTED_BUNDLE_ID:-com.soseolgayumossi.iPadSubtitleEditor}"
EXPECTED_PRODUCT_ID="${EXPECTED_PRODUCT_ID:-com.soseolgayumossi.easycaption.removeads}"
RUNBOOK="Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md"
COLLECTOR="Scripts/collect_device_automation_log.sh"
VERIFIER="Scripts/verify_premium_cross_device_evidence.py"
VERIFIER_TEST="Scripts/test_verify_premium_cross_device_evidence.py"

failures=0

section() {
  printf '\n== %s ==\n' "$1"
}

check_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    echo "OK: $path"
  else
    echo "FAIL: missing $path"
    failures=$((failures + 1))
  fi
}

check_executable() {
  local path="$1"
  if [[ -x "$path" ]]; then
    echo "OK: executable $path"
  else
    echo "FAIL: not executable $path"
    failures=$((failures + 1))
  fi
}

section "Premium Cross-Device Gate Preflight"
echo "This preflight is read-only: no app install, app deletion, purchase, restore, or account prompt is performed."
echo "A PASS here only means local release-gate tooling is ready. It is not StoreKit cross-device proof."
echo "Expected bundle id: $EXPECTED_BUNDLE_ID"
echo "Expected product id: $EXPECTED_PRODUCT_ID"

section "Required Files"
check_file "$RUNBOOK"
check_file "$COLLECTOR"
check_file "$VERIFIER"
check_file "$VERIFIER_TEST"
check_executable "$COLLECTOR"
check_executable "$VERIFIER"
check_executable "$VERIFIER_TEST"

section "Verifier Regression"
if "$VERIFIER_TEST"; then
  echo "OK: verifier regression suite passed"
else
  echo "FAIL: verifier regression suite failed"
  failures=$((failures + 1))
fi

section "Connected Device Visibility"
echo "Listing physical devices only for visibility. This does not prove account state or StoreKit entitlement sharing."
if xcrun devicectl list devices; then
  echo "OK: devicectl device listing completed"
else
  echo "WARN: devicectl device listing failed; resolve device trust/lock/Xcode pairing before proof."
fi

section "User Approval Still Required"
cat <<'EOF'
- Confirm sandbox/TestFlight/App Store purchase environment.
- Confirm both devices use the same Apple account or sandbox tester.
- Approve app delete/reinstall on both devices for fresh-free proof.
- Approve purchase/restore prompt interaction.
- Approve evidence logs/screenshots containing device names, product id, app version/build, and purchase state.
EOF

section "Claims Not Allowed From This Preflight"
cat <<'EOF'
- Do not claim premium purchase succeeded.
- Do not claim restore succeeded.
- Do not claim same-account iPhone+iPad entitlement sharing is proven.
- Do not count DEBUG local unlock fallback as StoreKit proof.
- Do not count simulator StoreKit Testing as this real-device release gate.
EOF

section "Next Command After Approval"
cat <<'EOF'
Collect fresh evidence after each approved proof step:
DEVICE_ID=<device-id> DEVICE_LABEL=<step-label> Scripts/collect_device_automation_log.sh

Then verify the five collected JSONL/app metadata bundles:
Scripts/verify_premium_cross_device_evidence.py \
  --fresh-free-a Reports/Automation/<device-a-fresh-free>-latest.jsonl \
  --fresh-free-a-app Reports/Automation/<device-a-fresh-free>-app.json \
  --fresh-free-b Reports/Automation/<device-b-fresh-free>-latest.jsonl \
  --fresh-free-b-app Reports/Automation/<device-b-fresh-free>-app.json \
  --purchase Reports/Automation/<device-a-purchase>-latest.jsonl \
  --purchase-app Reports/Automation/<device-a-purchase>-app.json \
  --cross-device Reports/Automation/<device-b-unlock>-latest.jsonl \
  --cross-device-app Reports/Automation/<device-b-unlock>-app.json \
  --restore Reports/Automation/<restore-after-reinstall>-latest.jsonl \
  --restore-app Reports/Automation/<restore-after-reinstall>-app.json \
  --expected-version 00.00.03 \
  --expected-build 2 \
  --min-timestamp <proof-start-iso8601>
EOF

section "Preflight Result"
if [[ "$failures" -eq 0 ]]; then
  echo "PASS: local gate tooling is ready for a user-approved real-device StoreKit proof run."
else
  echo "FAIL: $failures local preflight check(s) failed."
  exit 1
fi
