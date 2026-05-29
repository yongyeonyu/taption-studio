#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IPA_PATH="${IPA_PATH:-$ROOT_DIR/Reports/TestFlightExport/iPadSubtitleEditor.ipa}"

if [[ ! -f "$IPA_PATH" ]]; then
  echo "IPA not found: $IPA_PATH" >&2
  exit 1
fi

if [[ -z "${ASC_API_KEY:-}" || -z "${ASC_API_ISSUER:-}" ]]; then
  echo "Set ASC_API_KEY and ASC_API_ISSUER before uploading." >&2
  echo "Keep AuthKey_<ASC_API_KEY>.p8 outside this repo, for example ~/.appstoreconnect/private_keys/." >&2
  exit 1
fi

xcrun altool \
  --upload-package "$IPA_PATH" \
  --api-key "$ASC_API_KEY" \
  --api-issuer "$ASC_API_ISSUER" \
  --show-progress \
  --wait
