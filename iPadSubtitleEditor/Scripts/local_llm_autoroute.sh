#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DELEGATE_SCRIPT="$ROOT_DIR/Scripts/local_llm_delegate.sh"

usage() {
  cat <<'EOF'
Usage:
  Scripts/local_llm_autoroute.sh <mode> [path]

Modes:
  summarize-log <file>   Summarize a log file and list likely causes.
  review-diff [path]     Review git diff for the whole repo or one path.
  review-file <file>     Review one file and point out risks or cleanup ideas.
  todo <file>            Break one file/task into small TODO items.
  patch-idea <file>      Suggest a minimal single-file patch idea.
EOF
}

if [[ $# -lt 1 ]]; then
  usage >&2
  exit 1
fi

MODE="$1"
shift || true

if [[ ! -x "$DELEGATE_SCRIPT" ]]; then
  echo "Delegate script not found or not executable: $DELEGATE_SCRIPT" >&2
  exit 1
fi

cd "$ROOT_DIR"

case "$MODE" in
  summarize-log)
    if [[ $# -ne 1 ]]; then
      echo "summarize-log requires a log file path." >&2
      exit 1
    fi
    bash "$DELEGATE_SCRIPT" \
      --task summarize-log \
      --prompt "이 로그를 짧게 요약하고, 가장 가능성 높은 원인 3개와 바로 다음 확인 명령 1개를 적어줘." \
      --file "$1" \
      --show-output
    ;;
  review-diff)
    TARGET="${1:-}"
    if [[ -n "$TARGET" ]]; then
      git diff -- "$TARGET" | bash "$DELEGATE_SCRIPT" \
        --task review-diff \
        --prompt "이 diff를 짧게 요약하고, 명백한 리스크나 회귀 가능성을 적어줘. 필요하면 단일 파일 수준의 수정 아이디어만 제안해줘." \
        --stdin \
        --show-output
    else
      git diff | bash "$DELEGATE_SCRIPT" \
        --task review-diff \
        --prompt "이 diff를 짧게 요약하고, 명백한 리스크나 회귀 가능성을 적어줘. 필요하면 단일 파일 수준의 수정 아이디어만 제안해줘." \
        --stdin \
        --show-output
    fi
    ;;
  review-file)
    if [[ $# -ne 1 ]]; then
      echo "review-file requires a file path." >&2
      exit 1
    fi
    bash "$DELEGATE_SCRIPT" \
      --task review-file \
      --prompt "이 파일을 빠르게 읽고, 현재 작업에서 눈에 띄는 리스크, 복잡한 부분, 테스트 포인트를 짧게 정리해줘." \
      --file "$1" \
      --show-output
    ;;
  todo)
    if [[ $# -ne 1 ]]; then
      echo "todo requires a file path." >&2
      exit 1
    fi
    bash "$DELEGATE_SCRIPT" \
      --task todo \
      --prompt "이 파일 기준으로 작은 작업 단위 TODO를 3~5개로 나눠줘. 각 항목은 단일 배치로 끝날 정도로 작게 써줘." \
      --file "$1" \
      --show-output
    ;;
  patch-idea)
    if [[ $# -ne 1 ]]; then
      echo "patch-idea requires a file path." >&2
      exit 1
    fi
    bash "$DELEGATE_SCRIPT" \
      --task patch-idea \
      --prompt "이 파일에서 현재 맥락상 가능한 최소 단일 파일 패치 아이디어를 제안해줘. 실제 수정했다고 말하지 말고, 변경 포인트와 주의점만 적어줘." \
      --file "$1" \
      --show-output
    ;;
  --help|-h)
    usage
    ;;
  *)
    echo "Unknown mode: $MODE" >&2
    usage >&2
    exit 1
    ;;
esac
