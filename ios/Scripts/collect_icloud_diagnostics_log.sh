#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="$ROOT_DIR/Reports/Automation/iCloud"

SEARCH_DIRS=(
  "$HOME/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs"
  "$HOME/Library/Mobile Documents/com~apple~CloudDocs/TaptionLogs"
)

mkdir -p "$REPORT_DIR"

latest_file=""
for dir in "${SEARCH_DIRS[@]}"; do
  if [[ -d "$dir" ]]; then
    while IFS= read -r -d '' candidate; do
      if [[ -z "$latest_file" || "$candidate" -nt "$latest_file" ]]; then
        latest_file="$candidate"
      fi
    done < <(find "$dir" -maxdepth 1 -type f -name 'TaptionLogs-*.txt' -print0)
  fi
done

if [[ -z "$latest_file" ]]; then
  {
    echo "No iCloud diagnostics log found."
    echo "Checked:"
    printf ' - %s\n' "${SEARCH_DIRS[@]}"
  } >&2
  exit 1
fi

destination="$REPORT_DIR/$(basename "$latest_file")"
cp "$latest_file" "$destination"

echo "source=$latest_file"
echo "copied=$destination"
