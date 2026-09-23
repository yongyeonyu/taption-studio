#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGISTRY="$ROOT_DIR/Scripts/lib/help_tutorial_registry.py"
BUILDER="$ROOT_DIR/Scripts/build_help_slide_frames.sh"
INPUT_DIR="$ROOT_DIR/Reports/HelpTutorial/staging"
RESOURCE_DIR="$ROOT_DIR/Taption/Resources"
LANGUAGE="all"
STEP="all"

usage() {
  echo "usage: $0 [--input-dir path] [--resource-dir path] [--language en|ko|all] [--step id|all]"
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input-dir) INPUT_DIR="${2:-}"; shift 2 ;;
    --resource-dir) RESOURCE_DIR="${2:-}"; shift 2 ;;
    --language) LANGUAGE="${2:-}"; shift 2 ;;
    --step) STEP="${2:-}"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
done

case "$LANGUAGE" in
  en|ko|all) ;;
  *) echo "--language must be en, ko, or all" >&2; exit 2 ;;
esac

if [[ "$STEP" == "all" ]]; then
  STEPS="$(python3 "$REGISTRY" list-all)"
else
  python3 "$REGISTRY" crop-region "$STEP" | grep -q . || {
    echo "unknown tutorial step: $STEP" >&2
    exit 2
  }
  STEPS="$STEP"
fi

languages="$LANGUAGE"
[[ "$LANGUAGE" == "all" ]] && languages=$'en\nko'
missing=0

while IFS= read -r language; do
  [[ -n "$language" ]] || continue
  bundle="HelpNatureBlue"
  [[ "$language" == "ko" ]] && bundle="HelpNatureBlueKO"
  while IFS= read -r step; do
    [[ -n "$step" ]] || continue
    clip="$INPUT_DIR/$language/$step.mp4"
    if [[ ! -s "$clip" && "$language" == "en" && -s "$INPUT_DIR/$step.mp4" ]]; then
      clip="$INPUT_DIR/$step.mp4"
    fi
    if [[ ! -s "$clip" ]]; then
      echo "missing reviewed clip: $INPUT_DIR/$language/$step.mp4" >&2
      missing=1
      continue
    fi
    "$BUILDER" --clip "$clip" --slide-id "$step" --bundle "$bundle" \
      --frames 12 --fps 12 --spread-across-clip --resource-dir "$RESOURCE_DIR"
    target="$RESOURCE_DIR/$bundle.bundle/Slides/$step"
    unique_count="$(shasum -a 256 "$target"/frame-*.jpg | awk '{print $1}' | sort -u | wc -l | tr -d ' ')"
    if [[ "$unique_count" -lt 2 ]]; then
      echo "static or duplicate frame sequence: $language/$step" >&2
      exit 5
    fi
  done <<< "$STEPS"
done <<< "$languages"

if [[ "$missing" != "0" ]]; then
  echo "tutorial frame build incomplete; every selected language/step requires a reviewed clip" >&2
  exit 4
fi
