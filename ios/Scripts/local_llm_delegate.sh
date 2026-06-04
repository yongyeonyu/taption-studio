#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="$ROOT_DIR/Reports/LocalLLM"
HOST="${OLLAMA_HOST:-http://127.0.0.1:11434}"
MODEL="${LOCAL_LLM_MODEL:-deepseek-coder:6.7b}"
TASK_TYPE="general"
PROMPT=""
USE_STDIN=0
SHOW_OUTPUT=0
MAX_FILE_CHARS="${LOCAL_LLM_MAX_FILE_CHARS:-12000}"
MAX_TOTAL_CHARS="${LOCAL_LLM_MAX_TOTAL_CHARS:-36000}"
FILES=()
STARTED_SERVER=0
SERVER_PID=""

usage() {
  cat <<'EOF'
Usage:
  Scripts/local_llm_delegate.sh --task <type> --prompt <text> [--file <path> ...] [--stdin] [--model <name>] [--show-output]

Examples:
  Scripts/local_llm_delegate.sh \
    --task summarize-log \
    --prompt "Summarize the failing unit test log and list the top 3 causes." \
    --file Reports/Logs/unit-tests.log

  git diff -- iPadSubtitleEditor/UI/Editor/ContentViewModel.swift | \
    Scripts/local_llm_delegate.sh \
      --task review-diff \
      --prompt "Summarize this diff and flag obvious risks." \
      --stdin \
      --show-output
EOF
}

cleanup() {
  if [[ "$STARTED_SERVER" -eq 1 && -n "$SERVER_PID" ]]; then
    kill "$SERVER_PID" >/dev/null 2>&1 || true
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --task)
      TASK_TYPE="$2"
      shift 2
      ;;
    --prompt)
      PROMPT="$2"
      shift 2
      ;;
    --file)
      FILES+=("$2")
      shift 2
      ;;
    --stdin)
      USE_STDIN=1
      shift
      ;;
    --model)
      MODEL="$2"
      shift 2
      ;;
    --show-output)
      SHOW_OUTPUT=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "$PROMPT" ]]; then
  echo "--prompt is required." >&2
  usage >&2
  exit 1
fi

if [[ "$USE_STDIN" -eq 0 && "${#FILES[@]}" -eq 0 ]]; then
  echo "Provide at least one --file or use --stdin." >&2
  usage >&2
  exit 1
fi

if ! command -v ollama >/dev/null 2>&1; then
  echo "ollama is not installed." >&2
  exit 1
fi

mkdir -p "$REPORT_DIR"

STDIN_FILE="$(mktemp)"
REQUEST_FILE="$(mktemp)"
RESPONSE_FILE="$(mktemp)"
trap 'rm -f "$STDIN_FILE" "$REQUEST_FILE" "$RESPONSE_FILE"; cleanup' EXIT

if [[ "$USE_STDIN" -eq 1 ]]; then
  cat > "$STDIN_FILE"
fi

if ! curl -fsS "$HOST/api/tags" >/dev/null 2>&1; then
  ollama serve >/tmp/ollama.log 2>&1 &
  SERVER_PID="$!"
  STARTED_SERVER=1
  sleep 3
fi

if ! curl -fsS "$HOST/api/tags" >/dev/null 2>&1; then
  echo "Failed to reach Ollama server at $HOST" >&2
  exit 1
fi

export ROOT_DIR REPORT_DIR HOST MODEL TASK_TYPE PROMPT USE_STDIN
export MAX_FILE_CHARS MAX_TOTAL_CHARS STDIN_FILE REQUEST_FILE RESPONSE_FILE
export FILES_JOINED="$(printf '%s\n' "${FILES[@]}")"

python3 <<'PY'
import json
import os
from datetime import datetime
from pathlib import Path
from urllib import request

root_dir = Path(os.environ["ROOT_DIR"])
report_dir = Path(os.environ["REPORT_DIR"])
host = os.environ["HOST"].rstrip("/")
model = os.environ["MODEL"]
task_type = os.environ["TASK_TYPE"]
prompt = os.environ["PROMPT"].strip()
use_stdin = os.environ["USE_STDIN"] == "1"
max_file_chars = int(os.environ["MAX_FILE_CHARS"])
max_total_chars = int(os.environ["MAX_TOTAL_CHARS"])
stdin_file = Path(os.environ["STDIN_FILE"])
request_file = Path(os.environ["REQUEST_FILE"])
response_file = Path(os.environ["RESPONSE_FILE"])
files = [line for line in os.environ.get("FILES_JOINED", "").splitlines() if line]

timestamp = datetime.now().strftime("%Y%m%d-%H%M%S")
total_used = 0
context_parts = []
used_files = []

def add_block(title: str, body: str) -> None:
    global total_used
    remaining = max_total_chars - total_used
    if remaining <= 0:
      return
    trimmed = body[: min(len(body), remaining)]
    if not trimmed:
      return
    context_parts.append(f"## {title}\n{trimmed.rstrip()}\n")
    total_used += len(trimmed)

for raw_path in files:
    path = Path(raw_path)
    if not path.is_absolute():
        path = root_dir / raw_path
    if not path.exists():
        add_block(f"Missing file: {raw_path}", "File not found.")
        continue
    text = path.read_text(encoding="utf-8", errors="replace")
    trimmed = text[:max_file_chars]
    rel = path.relative_to(root_dir) if path.is_relative_to(root_dir) else path
    add_block(f"File: {rel}", trimmed)
    used_files.append(str(rel))

if use_stdin:
    stdin_text = stdin_file.read_text(encoding="utf-8", errors="replace")
    add_block("STDIN", stdin_text)

system_prompt = """You are a low-cost local coding helper for the Taption iPad subtitle editor repository.
Stay narrow and practical.
You may summarize logs, explain diffs, suggest a minimal single-file patch, or list likely causes.
Do not claim that files were edited or tests were run.
Do not propose multi-file rewrites unless the prompt explicitly asks for architecture notes.
Keep the answer concise and structured for Codex review.
Prefer Korean for the explanation, but keep code identifiers and commands in their original language."""

full_prompt = "\n".join(
    [
        system_prompt,
        "",
        f"Task type: {task_type}",
        f"Request: {prompt}",
        "",
        "Repository context follows.",
        "",
        *context_parts,
        "Answer format:",
        "1. Quick conclusion",
        "2. Top findings or likely causes",
        "3. If useful, a minimal patch idea or next command",
    ]
)

payload = {
    "model": model,
    "stream": False,
    "prompt": full_prompt,
    "options": {
        "temperature": 0.2,
    },
}

req = request.Request(
    f"{host}/api/generate",
    data=json.dumps(payload).encode("utf-8"),
    headers={"Content-Type": "application/json"},
    method="POST",
)

with request.urlopen(req, timeout=600) as resp:
    result = json.loads(resp.read().decode("utf-8"))

content = result.get("response", "").strip()
metadata = {
    "timestamp": timestamp,
    "model": model,
    "task_type": task_type,
    "prompt": prompt,
    "files": used_files,
    "used_stdin": use_stdin,
    "host": host,
    "response": content,
}

latest_md = report_dir / "latest.md"
latest_json = report_dir / "latest.json"
timestamp_md = report_dir / f"{timestamp}.md"
timestamp_json = report_dir / f"{timestamp}.json"

md_body = "\n".join(
    [
        f"# Local LLM Result",
        "",
        f"- Timestamp: `{timestamp}`",
        f"- Model: `{model}`",
        f"- Task: `{task_type}`",
        f"- Files: `{', '.join(used_files) if used_files else '(stdin only)'}`",
        "",
        "## Prompt",
        "",
        prompt,
        "",
        "## Response",
        "",
        content,
        "",
    ]
)

for path in (latest_md, timestamp_md):
    path.write_text(md_body, encoding="utf-8")

json_text = json.dumps(metadata, ensure_ascii=False, indent=2) + "\n"
for path in (latest_json, timestamp_json):
    path.write_text(json_text, encoding="utf-8")

request_file.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
response_file.write_text(content + "\n", encoding="utf-8")
print(content)
PY

if [[ "$SHOW_OUTPUT" -ne 1 ]]; then
  echo "Local LLM draft saved to $REPORT_DIR/latest.md"
fi
