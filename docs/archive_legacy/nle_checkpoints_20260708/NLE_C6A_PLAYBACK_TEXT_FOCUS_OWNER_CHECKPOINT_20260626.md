# NLE C6a Playback Text Focus Owner Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C6a
phase: Text Focus / Keyboard Owner
lane: playback visual selection vs live text input owner split
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: bc3fc01f
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - playback boundary text-focus owner split
  - focused editor mode and text-input navigation proof
rollback_point: bc3fc01f
owner_exception: none
support_agent:
  - 019f016a-7abd-79d2-89e0-6cf711a75c0d / Bacon / text focus explorer / 채택
```

## Problem

Build 73 era owner reports repeatedly described edit-mode playback boundary
crossing as a keyboard/text-view churn source: the subtitle segment changed,
the keyboard could disappear and reappear, and the timeline felt slower. The
current code already suppressed focus acquisition while playing, but playback
selection changes still prepared a text-editor transfer and retargeted the live
editing target to the newly active subtitle.

That meant the visual current-subtitle owner and the live `UITextView` owner
were still coupled on a high-frequency playback boundary path.

## Change

- Added `EditorMode.updatingPlaybackVisualSelection`.
- During playback selection changes, `EditorCanvasView` now updates only the
  visual selected/current subtitle state inside `EditorMode`.
- The live text input target stays on the existing editing segment during
  playback, so playback boundary crossing does not prepare a new focus transfer
  or retarget the `UITextView` owner.
- When playback stops, the editing target is retargeted once to the current
  selected subtitle and normal focus acquisition is restored.

This keeps current subtitle highlighting following playback while preventing
per-boundary live text editor remount/reacquire work.

## Validation

Focused editor mode owner test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6a-editor-mode-tests.log
```

Focused text input navigation lifecycle test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6a-text-input-navigation-tests.log
```

Focused playback subtitle sync test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6a-playback-subtitle-sync-tests.log
```

Static hygiene:

```text
PASS git diff --check
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c6a-generic-ios-build.log
```

## Known Non-Proof

The first parallel run of `EditorTextInputNavigationControllerTests` failed
with an Xcode build database lock because another xcodebuild process was
running against the same DerivedData. The suite was then rerun sequentially and
passed. The DB-lock run is not accepted as a code failure or a validation pass.

Bacon recommended a future UI test that starts inline timeline editing, plays
across two subtitle boundaries, confirms the active timeline text input
identifier is stable while playing, confirms keyboard hide count does not
increase, then pauses and allows one stop-time retarget. That UI smoke is not
implemented in C6a.

This checkpoint has no real iPad keyboard/focus proof yet.

## Non-Goals

This checkpoint does not claim:

- complete C6 keyboard-hide behavior proof on hardware;
- playback CPU improvement proof;
- visual cursor/manual UX proof beyond the focused owner split;
- any release/TestFlight delivery.

## Next Checkpoint

Use Bacon's Text Focus Explorer output to decide whether C6b should harden
explicit keyboard hide during playback, add UI smoke for keyboard lifecycle, or
move to C7 static/dynamic render-surface owner consolidation.
