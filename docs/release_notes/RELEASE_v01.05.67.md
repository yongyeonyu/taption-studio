# Taption 01.05.67 (599)

- Release app version: `01.05.67`
- Document version: `01.05.67-ios`
- App build number: `599`

## Unified active-interaction frame ownership

- Keeps the retained local frame authoritative for every active timeline
  interaction, including model-driven physical-device performance runs, then
  switches directly to the committed frame when the interaction ends.
- Prevents both mid-drag materialization rollback and the release-time
  backward-then-forward flash while preserving fixed-center playback.
- Retains the phase-split 0%, 50% and 100% proof and the sudden-slowdown fixes
  from builds 594–598.
