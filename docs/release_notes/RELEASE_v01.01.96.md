# RELEASE v01.01.96

Release app version: `01.01.96`
Document version: `01.01.96-ios`
App build number: `228`

## Scope

- Carries the validated bounded `_enc` cache policy from `01.01.95 (227)`.
- Extends the real-device AV1 route proof to reopen the same source after its first successful transcode and require prompt-free, transcode-free reuse of the identical managed cache output.

## Validation

- Cache policy, stale-source/duration invalidation, LRU bound, Clear Cache and legacy `_HEVC` gate: inherited connected-iPad `7/7 PASS` from `01.01.95 (227)`.
- Connected-iPad AV1 first transcode + same-source reopen: PASS. The 4K AV1 10-second fixture encoded to `hvc1` in `13.25s`; reopen reported `prompt_present=false`, `second_transcode_started=false`, and selected the identical existing `_enc` output.
- Debug generic iOS build: PASS (`ios/Reports/Logs/optimize-av1-cache-debug-228.log`).
- Release generic iOS build: PASS (`ios/Reports/Logs/optimize-av1-cache-release-228.log`).
- Installed metadata and final normal-app launch: `01.01.96 (228)` PASS (`ios/Reports/Logs/optimize-av1-cache-final-launch-228.log`).
- Evidence: `docs/validation_evidence/optimize_av1_enc_cache_20260713.md`.
