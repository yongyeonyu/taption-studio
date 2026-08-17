# Taption 00.01.45 (146)

- Release app version: `00.01.45`
- Document version: `00.01.45-ios`
- App build number: `146`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Restores the build-137 subtitle containment margins while keeping style
  preview, editor player, fullscreen player, subtitle-only video and burned
  video on one width-projected layout contract.
- Adds persisted background-height control and applies background width,
  height, corner radius, margin and opacity consistently across preview and
  output surfaces.
- Aligns subtitle seams and the stopped playhead to the exact projected
  dissolve center at the project FPS without a fixed-frame offset.
- Forces a new cut-analysis lifecycle for each explicit full Auto Caption run,
  including runs after VAD, cut-boundary and speaker-recognition completion.
- Adds route, source revision and lifecycle diagnostics for repeated cut
  analysis without recording transcript text.
- Type-erases the root editor bridge so Debug device builds do not overflow the
  iPad main-thread stack while SwiftUI materializes the editor canvas.

## Evidence status

- Focused simulator validation: 143 passed, 0 failed, 0 skipped across six
  subtitle, transition and export suites.
- The deterministic three-second fixture covers all seven selectable aspect
  ratios with a 30px high-contrast subtitle and validates preview, player,
  fullscreen projection, subtitle-only video, burned video and background
  geometry/opacity parity.
- Version, localization, documentation, simulator build, device build, install
  and readback evidence is recorded at candidate handoff.
- A physical iPad run over the deterministic 90-frame fixture detected frames
  30 and 60 on all three cut-analysis passes; the two reruns reset the existing
  splits and completed with the same exact frames.
- Repeated full Auto Caption, representative 4K H.264/HEVC performance and
  owner-finger interaction verification remain separate physical-device gates.
