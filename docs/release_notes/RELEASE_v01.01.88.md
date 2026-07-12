# RELEASE v01.01.88

Release app version: `01.01.88`
Document version: `01.01.88-ios`
App build number: `220`

## Scope

- Makes subtitle boundary crossing apply overwrite immediately while preserving the dragged subtitle and a single undo step.
- Runs Auto Caption, VAD, and precise Video Analysis concurrently; exact cut boundaries have priority for existing and future subtitle snapping.
- Adds the iPadOS 26 CPU continued-processing route and iPadOS 18 through 25 finite fallback. Real-device AVFoundation background completion remains blocked on the unavailable Background GPU Access provisioning capability and is not claimed complete.
- Applies only sanitized aggregate desktop subtitle-packaging statistics to Korean line length, duration, and reading-speed policy. No source transcript, personal audio, user path, or unavailable LoRA adapter is bundled.

## Validation

- Generic Debug iOS build: PASS (`ios/Reports/Logs/codex-learned-packaging-generic-build.log`).
- Test targets build-for-testing: PASS (`ios/Reports/Logs/codex-focused-tests-build-for-testing.log`).
- Focused connected-iPad boundary/cut-snap tests: `3/3 PASS` (`ios/Reports/XCResult/combined-analysis-boundary-220.xcresult`).
- Resource/packaging focused suite: changed tests PASS; aggregate `91/92`, with one unrelated pre-existing Medium gate reason-string mismatch (`ios/Reports/XCResult/combined-analysis-policy-220.xcresult`).
- iPadOS 26 continued-processing registration/start: PASS. Background AVFoundation completion: FAIL/open; see `docs/validation_evidence/continued_analysis_background_gate_20260713.md`.
- Final generic Debug and Release builds: PASS (`ios/Reports/Logs/final-generic-debug-220.log`, `ios/Reports/Logs/final-generic-release-220.log`).
- Connected-iPad build/install/launch: PASS; device metadata reports `01.01.88 (220)` (`ios/Reports/Logs/device-build.log`, `device-install.log`, `device-launch.log`).
