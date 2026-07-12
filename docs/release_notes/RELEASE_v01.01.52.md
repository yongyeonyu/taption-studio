# RELEASE v01.01.52

Release date: 2026-07-12
Phase: IPAD_DEVICE_VALIDATED_IPHONE_PENDING
Base branch: `codex/perf-memory-184`
Immediately previous validated release: `v01.01.51`
Release app version: `01.01.52`
Document version: `01.01.52-ios`
App build number: `184`

## Summary

This candidate adds sampled process-RSS peak measurement to the existing AV1
route and cancellation device automation. It reuses the production
`PlaybackResourceSampler` and records start, peak and end RSS, minimum available
memory, sample count and peak pressure stage. The public Release target remains
iPad-only.

## Validation

- `git diff --check`: PASS.
- generic iOS build: PASS.
- connected-iPad memory accumulator tests: `7/7` PASS.
- media-memory analyzer unit tests: `5/5` PASS.
- connected-iPad 4K AV1 -> HEVC cold/warm: peak RSS `507.0/509.3MB`, elapsed
  `13.104/13.087s`, thermal nominal.
- connected-iPad 4K AV1 cancellation: peak RSS `476.9MB`, temp files after
  cancel `0`, thermal nominal.
- connected-iPad 4K HEVC cold/warm playback: peak RSS `400.6/400.6MB`, player
  ready/keep-up, analyzer PASS.
- connected-iPhone proof for the inherited compact-device changes remains
  pending device unlock; public Release stays iPad-only.
