# Build output belongs on the external work volume, not the internal disk
# (AGENTS.md "Xcode builds and tests"). Source this file, then call:
#   taption_require_external_dir <label> <path>
# It fails when the path is unset or lives outside /Volumes, so a missing
# override can no longer silently fill the internal disk.
# TAPTION_ALLOW_INTERNAL_BUILD=1 bypasses the check for a deliberate one-off.
taption_require_external_dir() {
  local label="$1" path="${2:-}"
  if [[ -z "$path" ]]; then
    echo "$label is not set. Point it at a directory on the external work volume (for example /Volumes/<volume>/<lane>-dd)." >&2
    return 1
  fi
  if [[ "${TAPTION_ALLOW_INTERNAL_BUILD:-}" == "1" ]]; then
    return 0
  fi
  case "$path" in
    /Volumes/*) return 0 ;;
  esac
  echo "$label=$path is on the internal disk. Use a directory under /Volumes/<work volume>, or set TAPTION_ALLOW_INTERNAL_BUILD=1 for a deliberate one-off." >&2
  return 1
}
