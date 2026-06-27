# NLE C35 Goal Protocol Preflight Checkpoint

Date: 2026-06-26

## Purpose

Add one repeatable command that verifies the Complete NLE Transition protocol is
still executable before a broad checkpoint starts.

C35 does not claim the NLE migration is complete. It proves the active protocol
docs, continuity guard, routing guard, core proof scripts, and generic iOS build
can be checked together from the current repository state.

## Change

- Added `ios/Scripts/run_nle_goal_protocol_preflight.sh`.
- The preflight verifies:
  - `docs/nle_engine/NLE_GOAL_PROTOCOL.md` includes `GOAL_PACKET`, `NLE_TARGET_RUN`, agent
    creation, `v01.00.15`, `120Hz`, and `MediaCodecRouteOwner` markers.
  - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md` includes sleep guard, C0 agent set,
    timeline rehearsal, AV1 rehearsal, AVPlayer observer cadence, and
    software-codec release-gate markers.
  - `.codex_work/caffeinate.pid` points to a live `caffeinate` process, unless
    explicitly bypassed with `ALLOW_MISSING_CAFFEINATE=1`.
  - Jammini watchdog status has a canonical conversation id.
  - `git diff --check`, version validation, device-log analyzer tests,
    AV1 current-path audit tests, software-codec release-gate tests, and generic
    iOS build pass.
- Optional heavier lanes:
  - `RUN_TIMELINE_REHEARSAL=1` runs
    `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`.
  - `RUN_AV1_REHEARSAL=1` runs `ios/Scripts/run_av1_hevc_rehearsal.sh`.

## Validation

- Command:
  `TAPTION_NLE_GOAL_PREFLIGHT_RUN_ID=nle-c35-goal-protocol-preflight ios/Scripts/run_nle_goal_protocol_preflight.sh`
- Result: passed.
- Logs:
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-protocol-docs.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-caffeinate.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-jammini-status.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-git-diff-check.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-validate-version.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-device-log-analyzer-tests.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-av1-current-path-tests.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-software-codec-release-gate-tests.log`
  - `ios/Reports/Logs/nle-c35-goal-protocol-preflight-generic-ios-build.log`

## Proof Boundary

- This is a protocol execution guard and non-device preflight.
- It does not prove real iPad 120Hz smoothness, blur/jitter behavior, CPU p95,
  keyboard/focus behavior, or AV1 thermal/backend behavior.
- Timeline rehearsal and AV1 rehearsal remain optional heavier lanes for the
  checkpoints that touch those owners.

## Verdict

C35 turns the NLE goal protocol into a repeatable preflight command. Future broad
NLE checkpoints should run it first, then add owner-specific rehearsal and
connected-device proof as needed.
