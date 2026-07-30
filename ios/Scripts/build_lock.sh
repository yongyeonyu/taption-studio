#!/bin/zsh
# Build serialisation lock with owner liveness.
#
# The plain `mkdir /tmp/.taption-build.lock` idiom has no way to tell a held
# lock from an abandoned one. A build that is killed — by a timeout, by a
# disk-full abort, by an operator — leaves the directory behind, and every
# later attempt reads that as "someone is building" and waits or silently
# skips. That happened repeatedly on the night of 2026-07-29: several tracks
# stalled behind a lock whose owner had been dead for hours, and one device
# build produced a half-written .app because the caller assumed the lock
# meant a real build was in flight.
#
# So the lock records the pid that took it. Anyone who finds the directory
# checks whether that process is still alive, and reclaims it if not.
#
#   source ios/Scripts/build_lock.sh
#   taption_build_lock_acquire  || exit 1
#   ... build ...
#   taption_build_lock_release
#
# Release is also wired to shell-exit/INT/TERM by acquire, so a killed caller
# frees the lock on its way out for every signal the shell can catch. zsh
# treats an EXIT trap installed inside a function as a function-return trap, so
# its EXIT trap is installed once at source-file scope below. SIGKILL still
# cannot be caught, which is exactly why the liveness check has to exist too.

TAPTION_BUILD_LOCK="${TAPTION_BUILD_LOCK:-/tmp/.taption-build.lock}"

taption_build_lock_cleanup_hook() {
  taption_build_lock_release
}

taption_build_lock_install_cleanup() {
  if [[ -n "${ZSH_VERSION:-}" ]]; then
    # Named signal traps defined by a zsh function remain active after the
    # function returns, unlike `trap ... EXIT` in that same function.
    TRAPINT() {
      taption_build_lock_release
      return 130
    }
    TRAPTERM() {
      taption_build_lock_release
      return 143
    }
  else
    trap 'taption_build_lock_release' EXIT
    trap 'taption_build_lock_release; exit 130' INT
    trap 'taption_build_lock_release; exit 143' TERM
  fi
}

taption_build_lock_uninstall_cleanup() {
  if [[ -n "${ZSH_VERSION:-}" ]]; then
    # Keep the source-scope EXIT trap installed so this shell can acquire the
    # lock again later. With no owned lock, its final release is a no-op.
    unfunction TRAPINT TRAPTERM 2>/dev/null || true
  else
    trap - EXIT INT TERM
  fi
}

taption_build_lock_owner() {
  cat "$TAPTION_BUILD_LOCK/owner.pid" 2>/dev/null
}

# Reclaims the lock if the recorded owner is gone. Returns 0 if it freed one.
taption_build_lock_reap() {
  [[ -d "$TAPTION_BUILD_LOCK" ]] || return 1
  local owner
  owner="$(taption_build_lock_owner)"

  # No pid file means a caller from before this script, or a partial write.
  # Treat it as stale only once it has stopped changing for two minutes, so a
  # lock that is mid-acquisition is never stolen out from under its owner.
  if [[ -z "$owner" ]]; then
    local age
    age=$(( $(date +%s) - $(stat -f %m "$TAPTION_BUILD_LOCK" 2>/dev/null || echo 0) ))
    (( age > 120 )) || return 1
    echo "build lock: reclaiming unowned lock (${age}s old)" >&2
    rm -rf "$TAPTION_BUILD_LOCK"
    return 0
  fi

  if kill -0 "$owner" 2>/dev/null; then
    return 1
  fi

  echo "build lock: reclaiming lock from dead pid $owner" >&2
  rm -rf "$TAPTION_BUILD_LOCK"
  return 0
}

# Waits up to TAPTION_BUILD_LOCK_TIMEOUT seconds (default 3600).
taption_build_lock_acquire() {
  local timeout="${TAPTION_BUILD_LOCK_TIMEOUT:-3600}"
  local waited=0

  while true; do
    if mkdir "$TAPTION_BUILD_LOCK" 2>/dev/null; then
      printf '%s\n' "$$" > "$TAPTION_BUILD_LOCK/owner.pid"
      taption_build_lock_install_cleanup
      return 0
    fi

    taption_build_lock_reap && continue

    (( waited >= timeout )) && {
      echo "build lock: timed out after ${waited}s, held by pid $(taption_build_lock_owner)" >&2
      return 1
    }
    sleep 5
    (( waited += 5 ))
  done
}

# Only releases a lock this process owns, so a caller that already lost the
# lock to a reaper cannot delete the new owner's.
taption_build_lock_release() {
  if [[ ! -d "$TAPTION_BUILD_LOCK" ]]; then
    taption_build_lock_uninstall_cleanup
    return 0
  fi
  local owner
  owner="$(taption_build_lock_owner)"
  if [[ -n "$owner" && "$owner" != "$$" ]]; then
    taption_build_lock_uninstall_cleanup
    return 0
  fi
  rm -rf "$TAPTION_BUILD_LOCK"
  taption_build_lock_uninstall_cleanup
}

# Must remain at source-file scope. In zsh, placing this trap inside
# `taption_build_lock_acquire` runs it as soon as that function returns; the
# lock then vanishes before the build begins. A `zshexit` hook is not sufficient
# because zsh does not run it when `ERR_EXIT` terminates the shell.
if [[ -n "${ZSH_VERSION:-}" ]]; then
  trap 'taption_build_lock_release' EXIT
fi
