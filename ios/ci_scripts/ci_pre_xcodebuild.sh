#!/bin/zsh
# Xcode Cloud pre-build hook: validate committed build inputs without fetching
# external content or mutating the checkout.

set -euo pipefail

REPO_ROOT="${CI_WORKSPACE:-$(cd "$(dirname "$0")/../.." && pwd)}"
LOCALIZATION_CHECK="${REPO_ROOT}/ios/Scripts/build_localization.py"
DOCUMENTATION_CHECK="${REPO_ROOT}/ios/Scripts/validate_documentation.py"

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: python3 is required for Taption pre-build validation."
    exit 1
fi

for required_file in "${LOCALIZATION_CHECK}" "${DOCUMENTATION_CHECK}"; do
    if [ ! -f "${required_file}" ]; then
        echo "ERROR: required validation script not found: ${required_file}"
        exit 1
    fi
done

export PYTHONDONTWRITEBYTECODE=1
before_status="$(git -C "${REPO_ROOT}" status --short)"

echo "=== Taption: validating committed localization and documentation ==="
python3 "${LOCALIZATION_CHECK}" check
python3 "${DOCUMENTATION_CHECK}"

after_status="$(git -C "${REPO_ROOT}" status --short)"
if [ "${before_status}" != "${after_status}" ]; then
    echo "ERROR: pre-build validation modified the repository checkout."
    exit 1
fi

echo "=== Taption: deterministic pre-build validation complete ==="
