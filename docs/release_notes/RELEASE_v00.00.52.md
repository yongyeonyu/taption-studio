# Taption 00.00.52 (53)

- Release app version: `00.00.52`
- Document version: `00.00.52-ios`
- App build number: `53`
- Engine contract: `01.06.00`

## Changes

- Finalized VAD-aware subtitle timing refinement through the final DL stage.
- Aligned release documentation, candidate version policy and feature ownership
  boundaries for the first stable public candidate.
- Replaced Xcode Cloud's network-backed, source-mutating Help import with
  deterministic checks of committed localization resources and documentation.
- Preserved the existing subtitle timing and waveform stabilization scope for
  physical iPad verification.

## Evidence status

- Documentation, localization and version static validation are required for
  the final candidate revision.
- Connected-device install/readback and physical timing verification remain
  separate gates for this candidate.
