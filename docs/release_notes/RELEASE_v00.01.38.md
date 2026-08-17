# Taption 00.01.38 (139)

- Release app version: `00.01.38`
- Document version: `00.01.38-ios`
- App build number: `139`
- Engine contract: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Restores the build-137 subtitle canvas projection across the player,
  fullscreen player, style preview, and burn-in export while preserving Retina
  raster sharpness and center clipping across aspect-ratio changes.
- Applies the approved outline-only bottom-menu icon set without changing menu
  order, sizing, touch targets, selection tint, underline, or accessibility.
- Restricts clip-reorder entry to the special control and replaces transition
  boundary activation with explicit selection plus a dedicated transition
  editor control that remains paused at the edit point.
- Presents dissolve overlap as an independently selectable and resizable
  timeline segment, prioritizes transition deletion under the playhead, and
  commits a resize once on gesture release.
- Removes the red and hidden clip-merge targets and exposes exact same-source
  boundary merge through the context-sensitive scissors control.

## Evidence status

- Candidate-focused simulator regression executes `189/189` tests in nine
  suites with zero failures and zero skips; focused TaptionCoreEngine transition
  tests execute `8/8` with zero failures.
- Version agreement, localization, documentation, diff validation, and the
  serialized arm64 simulator build pass for this cut.
- The signed Release candidate builds, installs, and launches on the connected
  12.9-inch iPad Pro running iPadOS 26.6. Installed-app readback reports
  `00.01.38 (139)` and the built provenance embeds candidate source
  `cf0b8c8d1aadbf4f05057e18c5cef232e82f17f3`.
- Direct owner-finger verification of subtitle placement, transition resize,
  clip merge, and clip-reorder entry remains a separate physical observation.
- TestFlight and App Store distribution are not requested for this candidate.
