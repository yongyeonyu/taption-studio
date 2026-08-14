# Taption 00.01.22 (123)

- Release app version: `00.01.22`
- Document version: `00.01.22-ios`
- TestFlight build number: `123`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Previews clip-boundary trims from the exact source frame and waveform on
  every input sample, while committing document, undo and save state once.
- Keeps joined-source playback on the incoming clip at clip boundaries and
  hands trim previews to the rebuilt composition only after an exact seek.
- Separates one-finger double-tap `I` alignment from the 24pt fast-search tail,
  and makes inward/outward pinch fling snaps require a decisive monotonic run.
- Shows 50% canvas overflow dimming, denser adjustment grids and live 240Hz
  preview geometry without changing the snap lattice.
- Moves playback-widget reposition entry to long-held `<<` or `>>`, with five
  collision-safe vertical positions.
- Adds app-run x1, fast and precise x0.5 search modes with theme-owned colors,
  persistent fast ruler presentation and restart-to-x1 behavior.
- Fixes subtitle-origin navigation at x1 and keeps selected/unselected silence
  add and subtitle boundary affordances in parity across SwiftUI and retained
  surfaces for every theme.

## Evidence status

- Frozen pre-cut source base:
  `77f779570f7cb8e67e67b2e6c2386ad4c2658693`.
- TaptionCoreEngine package tests passed `124/124`; TaptionThemeKit package
  tests passed `11/11`; the non-`@testable` engine binary consumer typechecked.
- Phase-focused Simulator suites passed, including the final subtitle/theme
  lane `133/133` with zero failures or skips.
- Final post-cut cross-owner Simulator regression passed `550/550` selected
  tests with zero failures or skips.
- Final Simulator UI coverage passed `4/4`: completed double-tap `I`, held
  double-tap fast search, stationary long-press precise search and live canvas
  adjustment guide.
- Localization generation/checks, documentation validation and
  `git diff --check` passed before this version cut.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the signed installed app rather than inferred from this note.
- Release build, signing, install, launch and installed
  bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback.
  TestFlight upload and owner-finger gesture/dual-source playback verification
  remain separate, unproved gates.
