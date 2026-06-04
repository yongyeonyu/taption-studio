#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_PATH="${LOCAL_FIXTURE_CONFIG:-$ROOT_DIR/Config/local_test_fixtures.env}"
REPORT_DIR="$ROOT_DIR/Reports/LocalFixtures"
REPORT_JSON="$REPORT_DIR/latest.json"
REPORT_MD="$REPORT_DIR/latest.md"

if [[ -f "$CONFIG_PATH" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_PATH"
fi

LOCAL_TEST_VIDEO="${LOCAL_TEST_VIDEO:-}"
LOCAL_TEST_SRT="${LOCAL_TEST_SRT:-}"

mkdir -p "$REPORT_DIR"

if [[ -z "$LOCAL_TEST_VIDEO" || -z "$LOCAL_TEST_SRT" ]]; then
  echo "LOCAL_TEST_VIDEO and LOCAL_TEST_SRT must be set." >&2
  exit 1
fi

if [[ ! -f "$LOCAL_TEST_VIDEO" ]]; then
  echo "Video fixture not found: $LOCAL_TEST_VIDEO" >&2
  exit 1
fi

if [[ ! -f "$LOCAL_TEST_SRT" ]]; then
  echo "SRT fixture not found: $LOCAL_TEST_SRT" >&2
  exit 1
fi

export LOCAL_TEST_VIDEO LOCAL_TEST_SRT REPORT_JSON REPORT_MD

python3 - <<'PY'
import json
import os
import re
from pathlib import Path

video = Path(os.environ["LOCAL_TEST_VIDEO"])
srt = Path(os.environ["LOCAL_TEST_SRT"])
report_json = Path(os.environ["REPORT_JSON"])
report_md = Path(os.environ["REPORT_MD"])

text = srt.read_text(encoding="utf-8-sig", errors="replace")
normalized = text.replace("\r\n", "\n").replace("\r", "\n")
blocks = [block.strip() for block in normalized.split("\n\n") if block.strip()]
cue_pattern = re.compile(
    r"(?m)^\s*(\d+)\s*\n"
    r"(\d{2}:\d{2}:\d{2}[,.]\d{3})\s*-->\s*"
    r"(\d{2}:\d{2}:\d{2}[,.]\d{3})"
)
cues = cue_pattern.findall(normalized)

payload = {
    "video_filename": video.name,
    "video_size_bytes": video.stat().st_size,
    "srt_filename": srt.name,
    "srt_size_bytes": srt.stat().st_size,
    "srt_block_count": len(blocks),
    "srt_cue_count": len(cues),
    "first_cue_start": cues[0][1] if cues else None,
    "last_cue_end": cues[-1][2] if cues else None,
    "status": "ok" if cues else "warning_no_cues",
}

report_json.write_text(
    json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8",
)

report_md.write_text(
    "\n".join(
        [
            "# Local Test Fixtures",
            "",
            f"- Video: `{payload['video_filename']}`",
            f"- Video size: `{payload['video_size_bytes']}` bytes",
            f"- SRT: `{payload['srt_filename']}`",
            f"- SRT cues: `{payload['srt_cue_count']}`",
            f"- First cue: `{payload['first_cue_start']}`",
            f"- Last cue: `{payload['last_cue_end']}`",
            f"- Status: `{payload['status']}`",
            "",
        ]
    ),
    encoding="utf-8",
)

print(json.dumps(payload, ensure_ascii=False))
PY

echo "Fixture report saved: $REPORT_JSON"
