# NLE C6b Playback Text Focus UI Smoke Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C6b
phase: Text Focus / Keyboard Owner
lane: simulator UI smoke for playback boundary text-focus stability
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 327ac3b2
device_id: simulator / iPad Air 11-inch (M4)
dirty_state_classification:
  - focused UI smoke proof for C6a owner split
rollback_point: 327ac3b2
owner_exception: none
support_agent:
  - 019f0170-e418-7bb2-8ce8-d22f96dba317 / Kuhn / UI smoke explorer / 채택
```

## Problem

C6a introduced the text-focus owner split in code and focused unit tests, but
the NLE protocol requires simulation proof for edit-mode keyboard/focus paths.
The missing proof was an end-to-end UI smoke that exercises real timeline
inline editing with playback enabled and crosses subtitle boundaries while the
keyboard is visible.

## Change

Added
`testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries`
to `TaptionUITests`.

The smoke:

- launches the iPad burst repro fixture with the real player enabled;
- forces timeline inline editing and timeline keyboard navigation mode;
- starts playback from the video center toggle;
- waits through multiple early subtitle boundaries;
- asserts the active timeline text input identifier stays stable while playing;
- asserts `keyboardHideCount` does not increase while playing or after pause;
- pauses playback;
- taps `Next` once and verifies stop-time retarget/navigation resumes without
  stale transfer diagnostics.

## Validation

Focused simulator UI smoke:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6b-timeline-playback-text-focus-ui.log
```

Static hygiene:

```text
PASS git diff --check
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6b-generic-ios-build.log
```

## Known Non-Proof

This is simulator proof. It does not replace real iPad keyboard/focus proof,
CPU p95 proof, or physical 120Hz smoothness proof.

## Next Checkpoint

Proceed to C7 render-surface owner consolidation or start C8 integrated
device-proof preparation once the next NLE lane is ready.
