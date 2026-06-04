#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOC_PATH="$ROOT_DIR/Docs/DESKTOP_REFERENCE_CODEMAP.md"

required_terms=(
  "## SRT Parser"
  "## Subtitle List"
  "## Player Controls"
  "## Timeline"
  "## Project Model"
  "## Help And Monetization Impact"
  "core/srt_parser.py"
  "ui/editor/ux/subtitle_text_edit.py"
  "ui/editor/video_player_widget.py"
  "ui/timeline/timeline_widget.py"
  "core/project/project_format.py"
  "Taption/Core/SRT/SRTParser.swift"
  "Taption/Core/Models/SubtitleSegment.swift"
  "Taption/UI/Editor/SubtitleEditorPanelView.swift"
  "Taption/UI/Editor/VideoTimelinePanels.swift"
  "Config/local_test_fixtures.env"
)

if [[ ! -f "$DOC_PATH" ]]; then
  echo "missing codemap: $DOC_PATH" >&2
  exit 1
fi

for term in "${required_terms[@]}"; do
  if ! grep -Fq "$term" "$DOC_PATH"; then
    echo "missing codemap term: $term" >&2
    exit 1
  fi
done

echo "desktop reference codemap ok: $DOC_PATH"
