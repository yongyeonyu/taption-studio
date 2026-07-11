# RELEASE v01.01.41

Release date: 2026-07-12
Phase: REJECTED_DEVICE_VALIDATION
Base branch: `codex/video-analysis-ground-truth`
Immediately previous validated release: `v01.01.40`
Release app version: `01.01.41`
Document version: `01.01.41-ios`
App build number: `173`

## Summary

This release makes the real-device Video Analysis proof use the real source
duration/FPS and a real single-clip NLE timeline, records every refined `+10`
boundary, and tunes the `+10` recall lane against a hand-annotated real-video
fixture. The automation analyzer now evaluates standalone clip-analysis output
instead of conflating it with manual VAD candidates.

## Validation

- focused Python analyzer tests: `14/14` PASS.
- `git diff --check`: PASS.
- generic iOS app build: PASS,
  `ios/Reports/Logs/video-analysis-generic-build.log`.
- connected-iPad focused tests: FAIL (`1` test), because the policy entry
  clamped the new sensitivity scale from `0.2` back to `0.3`.
- installed checkpoint: `01.01.41 (173)`; rejected and not eligible for main.
- boundary ground-truth and visual gates were not run on the rejected build.
