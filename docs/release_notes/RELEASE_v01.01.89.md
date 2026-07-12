# RELEASE v01.01.89

Release app version: `01.01.89`
Document version: `01.01.89-ios`
App build number: `221`

## Scope

- Carries the `01.01.88 (220)` boundary overwrite, exact-cut subtitle snapping, concurrent Auto Caption/VAD/cut analysis, sanitized learned subtitle-packaging policy, and CPU continued-processing route.
- Closes continued-session VAD/cut components when manual analysis or waveform work is cancelled so an abandoned component cannot keep a stale background session alive.

## Validation

- Inherited `01.01.88 (220)` focused iPad proof: boundary overwrite/cut snap `3/3 PASS`; changed resource/packaging tests PASS within aggregate `91/92` (one unrelated Medium reason-string mismatch).
- Background GPU capability/completion gate remains open and is not claimed complete: `docs/validation_evidence/continued_analysis_background_gate_20260713.md`.
- Final generic Debug and Release builds: PASS (`ios/Reports/Logs/final-generic-debug-221.log`, `ios/Reports/Logs/final-generic-release-221.log`).
- Connected-iPad build/install/launch: PASS; device metadata reports `01.01.89 (221)` (`ios/Reports/Logs/device-build.log`, `device-install.log`, `device-launch.log`).
