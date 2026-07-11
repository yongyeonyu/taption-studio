# RELEASE v01.01.42

Release date: 2026-07-12
Phase: VERIFIED_DEVICE_CANDIDATE
Base branch: `main`
Immediately previous validated release: `v01.01.40`
Rejected predecessor: `v01.01.41 (173)`
Release app version: `01.01.42`
Document version: `01.01.42-ios`
App build number: `174`

## Summary

This release makes the real-device Video Analysis proof use the real source
duration/FPS and a real single-clip NLE timeline, records every refined `+10`
boundary, and tunes the `+10` recall lane against a hand-annotated real-video
fixture. The automation analyzer now evaluates standalone clip-analysis output
instead of conflating it with manual VAD candidates. It also fixes the policy
entry clamp exposed by rejected build `173`.

## Validation

- focused Python analyzer tests: `16/16` PASS.
- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.42`.
- generic iOS app build: PASS,
  `ios/Reports/Logs/video-analysis-generic-build.log`.
- connected-iPad focused version/detector tests: `21/21` PASS.
- connected-iPad install: `01.01.42 (174)` confirmed.
- 60-second real-video ground truth: `11/11`, missed `0`, over `0`,
  mean/max error `0ms`.
- fast-cut/dissolve real-footage fixture: `5/5`, missed `0`, over `0`; dissolve
  midpoint error `33.37ms` (within the `40ms` gate).
- explicit VAD contract: PASS; no premature start, VAD-only preserved clip
  count, auto-cut added clips.
- evidence: `ios/Reports/BetaDeviceTest/dex174-video-analysis-ground-truth/`
  and `ios/Reports/BetaDeviceTest/dex174-video-analysis-fastcuts-dissolve/`.
- visual evidence:
  `docs/handoff/screenshots/dex174-video-analysis-progress-plus10.png`,
  `docs/handoff/screenshots/dex174-video-analysis-vad-auto-cut.png`, and
  `docs/handoff/screenshots/dex174-video-analysis-subtitles-preserved.png`.
