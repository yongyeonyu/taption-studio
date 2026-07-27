# Taption 01.06.15 (647)

- Release app version: `01.06.15`
- Document version: `01.06.15-ios`
- App build number: `647`

## Immediate subtitle timing alignment

- The main transport `I` timing-alignment action still commits exactly once on
  touch-down, before touch release.
- Bounded subtitle history and dirty-state updates now operate only on the
  changed rows instead of comparing or filtering the complete subtitle
  document on every press.
- Timing-only timeline-cache splices retain the existing video-owned timeline
  envelope instead of rescanning all subtitle end times.
- Runtime timing evidence now separates row preparation, model commit and
  presentation-state publication so any remaining physical-device overrun is
  attributable to its owning phase.

## Validation

- Forty-four focused timing, history, dirty-state and timeline-cache tests pass.
- Version validation, generic iOS build, connected-iPad install/readback and
  observed physical timing logs are reported as separate evidence.
