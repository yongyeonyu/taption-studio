#!/usr/bin/env bash
# Physical Whisper WHOLE-MEDIA recognition lane — the deliberate mirror image of
# `run_stt_apple_recognition_beta_plan.sh`. It runs REAL Whisper recognition to
# COMPLETION through the product entry path (`startWhisperRecognition()`, the
# same Auto Caption entry whose Apple branch the 665 lane exercised), then gates
# on recognition completion, recognized subtitles, the recognized-subtitles/ SRT
# copy, and `engine=whisper` window-accuracy probe records.
# `confidence_sample_count` is reported (>0 proves Whisper provides confidence;
# 0 is recorded as fact for the owner — not a failure).
# Without an installed Whisper model / decodable staged media / any real speech,
# the plan records an honest `skipped` precondition-unmet terminal instead of a
# forced PASS.
#
# WHY THIS LANE EXISTS
# The owner's open "re-promote Whisper?" decision needs both engines' TEXT
# ACCURACY over ONE identical audio file under ONE identical packaging policy.
# 665 produced the Apple half (633 cues, SRT collected). The existing
# `run_stt_installed_small_prewarm_beta_plan.sh` is NOT the Whisper half: it is a
# prewarm / UI-responsiveness plan that stops recognition right after its live
# snapshot, so it ends at `decoded_cue_count: 2` with
# `zero_result_attributed_stage: no_attrition` — the plan stopping on purpose,
# not attrition. Reading that 2 against Apple's 633 is a complete misreading.
#
# ⚠️ HOW TO READ THE OUTPUT — DO NOT COMPARE ENGINES BY SRT SHAPE.
# Cue-length distribution and boundary gaps come from OUR packaging policy,
# applied identically to both engines
# (`WhisperSubtitlePackagingProfile.genericInitial`: hardMaxDurationSec 3.2 /
# minDurationSec 0.3 / maximumGapP95Sec 0.12 / minimumCoverageRatio 0.985).
# In the 665 Apple output 229 of 633 cues are exactly 3200 ms and 580 of 632
# boundaries have a 0 gap — that is the policy, not an Apple trait.
# The ONLY valid contrast is the TEXT in recognized-subtitles/.
#
# FIXTURE PARITY (required for the comparison to mean anything)
# Use the same file the 665 Apple lane used:
#   MEDIA_PATH=/tmp/taption-665-real-speech-proxy.mp4
#   sha256 6202b4bdedc569233dd64c50d01d78daa09e0ad61d8d6850d169a62ce581e628
#   (handoff/01.06.33-665-.../reports/stt-real-speech-proxy-sha256.txt)
# `REQUIRED_MEDIA_FILENAME_PREFIX` below makes a mismatched staging fail loudly
# instead of silently producing an incomparable result.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-whisper-recognition}"

export TEST_PLAN="stt_whisper_recognition"
export RUN_ID
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_whisper_recognition.jsonl}"
# Apple parity: the lane needs a BLANK subtitle document, so no paired SRT.
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
# Pin the comparison fixture by default; override only for a different study.
# `USE_CURRENT_IPAD_VIDEO=1` is left intact (the Apple lane supports it), so the
# pin is only applied when the harness is actually staging a file — otherwise a
# hardcoded MEDIA_PATH would defeat that escape hatch.
if [[ "${USE_CURRENT_IPAD_VIDEO:-0}" != "1" ]]; then
  export MEDIA_PATH="${MEDIA_PATH:-/tmp/taption-665-real-speech-proxy.mp4}"
  export REQUIRED_MEDIA_FILENAME_PREFIX="${REQUIRED_MEDIA_FILENAME_PREFIX:-taption-665-real-speech-proxy}"
fi
# Same model the 666 Whisper run used, so the owner compares like with like.
export WHISPER_MODEL_ID="${WHISPER_MODEL_ID:-small_multilingual}"

# Completion budget. Measured basis, not a guess:
#  - Apple finished this exact 28-minute (1692.6 s) proxy in 25.1 s wall clock
#    (665 `stt_apple_recognition_completed.completion_wait_elapsed_sec`), which
#    is why the Apple lane is comfortable with a flat 1200 s shell budget.
#  - No full-run Whisper datapoint exists for this media in the repository. The
#    only measured Whisper fact is 666's prewarm lane: `planned_window_count=332`
#    (5 s publish windows over the same file), window 0 published ~14.5 s after
#    start, then the plan stopped recognition on purpose — which proves nothing
#    about throughput.
# The app therefore derives its own budget from the media
# (`betaDeviceTestWhisperFullRecognitionTimeoutSeconds` = 2x real time, floored
# at the Apple lane's 900 s, capped at 3600 s). For the 1692.6 s proxy that is
# 3385 s. The shell budget must stay ABOVE it or the harness gives up before the
# app can write its terminal record; 3900 s leaves ~515 s of launch/stage/collect
# headroom. Lower it only together with the Swift cap.
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-3900}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"

DEFAULT_BETA_ANALYZER_ARGS=(
  --require-whisper-recognition
)

if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]} ${BETA_ANALYZER_ARGS}"
else
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]}"
fi
export BETA_ANALYZER_ARGS

exec "$SCRIPT_DIR/run_beta_device_test.sh"
