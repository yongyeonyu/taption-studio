# Taption 00.00.57 (58)

- Release app version: `00.00.57`
- Document version: `00.00.57-ios`
- App build number: `58`
- TestFlight build number: `58`
- Engine contract: `01.08.00`

## Changes

- Split oversized retained SwiftUI waveform pages into contiguous backing
  tiles no wider than 8,192 physical pixels while keeping the complete page in
  one synchronously translated host.
- Laid those tiles out in a zero-spacing horizontal stack so high-zoom time
  mapping remains exact across tile boundaries.
- Preserved the package-owned exact page/host placement and its `0pt`
  correction contract; tiling does not change coordinates, raster resolution
  or waveform contrast.
- Corrected drag telemetry ordering so a new video seek request is recorded
  immediately but cannot be compared with retained timeline lanes from the
  previous input. The first retained-lane callback still schedules the exact
  end-of-tick comparison, without relaxing the `0`-frame and `0pt` contract.
- Added normal-mode 0/20/50/100% and edit-mode 100% physical interaction
  coverage plus a focused regression for the telemetry scheduling boundary.

## Evidence status

- Build 55 reproduced the blank high-zoom lane: its 13,660pt page required a
  27,320px backing surface at 2x, above the 8,192px single-surface ceiling.
- Build 56 restored pixels but shifted high-zoom mapping because an
  offset-only tile stack was centered inside the retained page; it is rejected.
- Build 57 physically showed waveform pixels at 0/20/50/100% in normal mode
  and at 100% with the software keyboard in edit mode. Its exact drag rows had
  zero waveform frame delta, zero Metal correction and matching tracker
  geometry, but the first video seek scheduled one comparison against stale
  pre-input lane samples.
- Build 58 is the exact-SHA device candidate for the repeated normal/edit
  interaction run; source, simulator, signing, install/readback and physical
  behavior remain separately reported gates.
