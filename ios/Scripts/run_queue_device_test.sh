#!/usr/bin/env bash
#
# run_queue_device_test.sh — Q12 = A: the physical-device batch caption queue test.
#
# The queue panel had no device gate: every test in `BatchCaptionQueueUITests`
# skips on hardware because it seeds from `#filePath` (a Mac path) or from an
# owner-owned `QUE261-*` queue inside the shipping app. This script gives the
# queue a real device gate by staging fixture files into the container and
# letting the tests host add them to the real queue
# (`TAPTION_QUEUE_SEED_STAGED_FILES`).
#
# Staging is owned by `Scripts/lib/ui_test_host.sh` (Q10 = A) and verified by
# readback before the run, so a missing fixture fails here instead of surfacing
# as an unexplained "no queue rows" assertion inside the app.
#
# Usage:
#   DEVICE_ID=<udid> Scripts/run_queue_device_test.sh
#
# Env:
#   DEVICE_ID        (required) physical iPad udid (xcrun devicectl list devices)
#   QUEUE_SEED_COUNT number of seeded rows          (default 3, minimum 3)
#   QUEUE_SEED_MEDIA source media for each row      (default Reports/Fixtures/no_audio_fallback_8s.mp4)
#   SKIP_STAGE       1 = reuse whatever is already in Documents/test

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/ui_test_host.sh"

DEVICE_ID="${DEVICE_ID:-}"
if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is required (xcrun devicectl list devices)." >&2
  exit 2
fi

QUEUE_SEED_COUNT="${QUEUE_SEED_COUNT:-3}"
if [[ "$QUEUE_SEED_COUNT" -lt 3 ]]; then
  echo "QUEUE_SEED_COUNT must be >= 3: the test asserts a first, middle and last row." >&2
  exit 2
fi

QUEUE_SEED_MEDIA="${QUEUE_SEED_MEDIA:-$ROOT_DIR/Reports/Fixtures/no_audio_fallback_8s.mp4}"
SKIP_STAGE="${SKIP_STAGE:-0}"
STAGING_DIR="$ROOT_DIR/build/queue-device-test/staging"

echo "queue device test: $(ui_test_host_describe)"

if [[ "$SKIP_STAGE" != "1" ]]; then
  if [[ ! -s "$QUEUE_SEED_MEDIA" ]]; then
    echo "QUEUE_SEED_MEDIA is missing or empty: $QUEUE_SEED_MEDIA" >&2
    exit 2
  fi

  ui_test_host_stage_begin "$STAGING_DIR" >/dev/null

  seed_names=""
  for index in $(seq 1 "$QUEUE_SEED_COUNT"); do
    name="queue-seed-${index}.mp4"
    ui_test_host_stage_put "$STAGING_DIR" "$QUEUE_SEED_MEDIA" "$name" >/dev/null
    seed_names="${seed_names:+$seed_names,}$name"
  done

  ui_test_host_stage_verify_local "$STAGING_DIR" ${seed_names//,/ } || exit 7

  # Push + readback. The guard fails closed on a short or missing copy.
  ui_test_host_stage_push "$DEVICE_ID" "$STAGING_DIR" || {
    echo "staged queue seeds did not survive the copy; refusing to run." >&2
    exit 7
  }
  echo "staged $QUEUE_SEED_COUNT queue seeds: $seed_names"
else
  echo "SKIP_STAGE=1: reusing the fixture already in $UI_TEST_HOST_FIXTURE_DIR"
fi

# The test defaults to queue-seed-1..3.mp4, so no extra environment plumbing is
# needed when QUEUE_SEED_COUNT is left at its default.
export DEVICE_ID
export LANES=real-touch
export TESTS=TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests

exec "$ROOT_DIR/Scripts/run_all_taption_tests.sh"
