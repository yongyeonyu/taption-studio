# Taption 00.00.58 (59)

- Release app version: `00.00.58`
- Document version: `00.00.58-ios`
- App build number: `59`
- TestFlight build number: `59`
- Engine contract: `01.09.00`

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
- Sealed the proven raster-tiling and retained-page placement policies inside
  `TaptionWaveformRuntime.xcframework`. The app now consumes their compiled ABI
  through compatibility aliases; review source edits cannot affect shipping
  behavior until an explicitly regenerated source- and binary-hash-locked
  runtime passes the same waveform gates.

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
- Build 58 was the exact-SHA device candidate for the repeated normal/edit
  interaction run. That physical waveform verdict predates the sealed binary
  boundary and remains behavior evidence, not physical integration proof for
  the libraryized artifact.
- The sealed `01.09.00` runtime passed every source and binary hash check,
  direct binary-consumer typechecking for iOS device, iOS simulator and macOS,
  all 87 package tests, 180 selected iPad-simulator timeline tests, and the
  final independent library-boundary test. The simulator app embedded, linked
  and signed `TaptionWaveformRuntime`.
- Build 59 is the libraryized physical-device candidate. Its version
  checkpoint, source/build agreement, signing, install/readback and physical
  interaction are reported as separate gates; no physical behavior result is
  claimed by this note.
