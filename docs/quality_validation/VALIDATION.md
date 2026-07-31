# Taption validation contract

Use `$taption-validate-change` for proof selection and execution. This document
defines what each proof surface means and the current product gates.

## Proof surfaces

Treat these as separate facts:

- source or document inspection;
- focused unit test;
- generic build;
- simulator behavior;
- physical-device install and version readback;
- physical-device runtime or touch behavior;
- archive, export, upload and App Store state.

A PASS on one surface never implies another.

## Current performance gates

Recheck the named source constant before reporting a changed value.

- Synchronous input work: `4.167 ms` at the 240 Hz work budget
  (`InteractionFrameBudgetPolicy.targetRefreshHz`).
- Visible presentation p95: `8.333 ms` on a 120 Hz display
  (`BetaDeviceTestRunner+EditingLatencyMatrix.swift`).
- Release decoder settle: `<= 100 ms`
  (`TimelineScrubSeekCoalescerTests` and
  `VideoPlaybackUXControllerTests`).
- Playback heartbeat: p95 `<= 50 ms`, max `<= 120 ms`
  (`BetaDeviceTestRunner.swift`), valid only with at least one recognized
  non-gap subtitle.

Do not merge these metrics. Report p50, p95, maximum, invocation count,
timeouts and display-link stalls separately.

## Input callback visibility gate

For every user-visible mutation, the post-callback assertion must pass without
pumping the run loop: logical target, transient visible state and post-cache
publication are current before the owning main-actor callback returns. A
terminal gesture sample is published synchronously, while document, undo and
save state commit once on release.

Timers, tasks, dispatch hops and display links may perform only follow-up work
after that publication. Responder acquisition may wait for a newly mounted
view, but its logical editing target and caret intent may not. Use
`EditorInputCallbackVisibilityContractTests` as the broad source guard and the
nearest owner test for behavior. Physical motion remains a separate gate.

## Evidence boundaries

### Test execution

An exact selector includes its parentheses. A missing-parentheses selector can
exit successfully with zero tests. Prove total, passed, failed and skipped from
the same xcresult. Zero executed tests are neither PASS nor product FAIL.

### Simulator

The simulator cannot prove physical touch, HEVC/device codec behavior or
drawable-presentation acknowledgement that depends on
`MTLDrawable.addPresentedHandler`. A zero counter on a structurally unavailable
simulator path is no evidence about the device path.

### Console and runtime warnings

App-container and exported iCloud JSONL logs do not contain SwiftUI runtime
warnings. A no-warning gate requires console/os_log capture during the exact
interaction window. Missing console capture is an unmet precondition, not zero
warnings.

### Automation-mode timeout

`Timed out while enabling automation mode` is infrastructure evidence until a
named test executes. `host-automation-mode.log` reports the Mac host's state,
not the iPad setting. Keep host preflight, iPad Enable UI Automation state,
pairing/DDI, runner output and xcresult separate.

### Runtime flags

`run_beta_device_test.sh` forwards `AISS_*` variables by prefix. Every A/B lane
must record both the requested value and the app-reported effective value.
Mismatch fails the lane.

### Representative fixture

The canonical long performance fixture is Git-ignored and may need explicit
provisioning in a worktree. Missing media or synthetic subtitles make touch,
playback, editing, keyboard, pinch and performance conclusions inconclusive.

## Verdict discipline

- Product FAIL: quote the exact observed failure.
- Harness or unmet precondition: name the missing prerequisite.
- Regression: compare only with a same-revision baseline.
- Build success: compilation/signing only.
- Install success: app transfer only.
- Readback: installed identity only.
- Physical behavior: current representative-media observation only.

Store generated evidence in `ios/Reports/` or the active `handoff/` cycle.
