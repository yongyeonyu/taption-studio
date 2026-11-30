# AUTORN1130 — unattended pass over the remaining items (owner away, 2026-11-30)

Owner request: with the iPad wired, continue everything that needs no owner
input (action items, debugging items, AI items), in order.

## What needed no owner input, and what was done

1. Two failing source-pin tests found by the complete unit run (`SILSHR1130/full381b`).
   - `TouchWidgetPopupRoutingTests/trackpadRouteRowIsEmittedOncePerGestureNotPerSample()`:
     `a204a841b` (PLAYRT1129) added one `logTrackpadGestureRoute` call in
     `onPanBegan` (once per gesture). Expected count 11 → 12.
   - `BetaFolderAndAdminModeRemovalTests/burnedExportKeepsItsThreeDeviceFindings()`:
     `33e84560c` replaced `#if !targetEnvironment(simulator)` in
     `HardwareVideoEncoder.swift` with `EncoderPerformanceHints.canPrioritizeSpeed`.
     The pin now names that.
   - Evidence: `pins1`, 24 tests in 2 suites passed.
2. Release stack gate for the 381 tree (all uncommitted changes included):
   `stack381.log`, `Release stack gate passed: 1 test(s) at 896 KB`.
   The script found no simulator by itself (its lookup wants a name starting
   with "iPad"; the installed ones are named `SPKLAN1128-iPad` and similar),
   so it ran with `--simulator E71E995E-…` and
   `TAPTION_STACK_GATE_DERIVED_DATA=/Volumes/QUEHDR1125/dd-stack`.
3. FEAT-028 BYOA Phase 1: separate session, branch `claude/byoa-phase1-257db0`
   (see its own report). Not merged.

4. FEAT-031 "Help entry": `help-clip-cut-editing-slide-5` now says where
   Fillers and Silences is (Project menu), that it needs speech detection,
   how to select candidates and that one undo restores the cut. English and
   authored Korean in `Language/screens/help.json`; generated files written by
   `build_localization.py write`, `check` passes.
   - Test `HelpContentTests/helpClipCutEditingExplainsFillerAndSilenceCleanup()`.
     Evidence: `help1`, 24 tests in 1 suite passed. It asserts text that did
     not exist before, so it fails without the change; that failing run was
     not executed.
   - Not installed on the iPad: the installed 381 build lacks this sentence.
5. BYOA branch review (read only): the key goes to one synchronizable Keychain
   item, the check is one `GET /v1/models/claude-opus-5-5` with
   `anthropic-version: 2026-10-21` (a valid version; the Models endpoint
   accepts it), no provider message text is read. No defect found. Its
   `ContentView.swift` line (`externalAIProjectURL: model.loadedAISSProjectURL,`)
   compiles only after the branch is merged, so it is not applied here.

## Looked at, not changed

- Popups over the video (same class as DMGREP1130). The window-level video
  recognizers skip points registered by `VideoSurfaceControlExclusion`. Media
  Manager, Review Package, Fillers and Silences, Avatar Packs and Help
  register one. The project browser, the export popup, the media relink popup
  and the chapter memo popup do not. Not reproduced and no owner report, so
  no change; open as a check. A simulator tap check was not possible: the simulator control tool asked for the owner's approval and the owner was away.
- Every other open item in `docs/planning_queue/test.md` is an owner hand,
  listening or visual check, or needs an iPhone, a release decision or
  network deploy approval.

## Remaining gates
- Commit of the 380/381 tree: waits for the owner (after the SEGEDT1130 check).
- Work volume `QUEHDR1125` is at 95% (6.9 GB free).
