# Phase2 keyboard fix validation — 2026-07-16

## Candidate

- Phase2 tip: `1fd164d08` (`b36614c5a` keyboard flicker / hide-always-dismiss fix)
- Candidate version: `01.02.74 (306)`
- Branch: `codex/phase2-validation` / `origin/phase2`

## Automated and install proof

- `KeyboardUserInitiatedHidePolicyTests`: `6/6 PASS` on iPad Air 11-inch (M4)
  simulator.
- Generic iOS `build-for-testing`: PASS.
- Connected iPad install/launch/readback: `01.02.74 (306)` PASS.

## Physical UX gate

The physical keyboard contract test was attempted with the staged-fixture
runner. The first direct invocation was correctly excluded because the local
fixture was not staged. A bounded re-staging run then proved the app received
the 320-subtitle media/SRT pair (`media_file_exists=true`,
`paired_subtitle_file_exists=true`, `status=ok`), but the existing UI test still
stopped at `Missing timeline edit next button` before any keyboard assertion.
The accessibility hierarchy showed the text-editing special grid with cursor
buttons; the `next` button is intentionally absent in that mode. No keyboard
flicker or hide assertion was executed, so this is an OPEN physical-proof/test
contract gate, not a product PASS or FAIL.

- CoreDevice diagnostics warning: auxiliary collection only; test result remains
  separately recorded.
- TestFlight upload: not performed.
