# Taption 00.01.12 (113)

- Release app version: `00.01.12`
- Document version: `00.01.12-ios`
- App build number: `113`
- Engine contract: `01.10.01`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Expands UI-free package ownership for global-canvas geometry, canvas snapping,
  trackpad layout, theme boundary colors, bottom-menu status policy and STT2
  regional-model selection while retaining thin app adapters.
- Keeps minimum-width global-canvas viewport boxes fully visible at both
  timeline edges, including their painted stroke.
- Makes STT2 regional selection fail closed unless commercial use is accepted
  and every required Boolean proof is true; malformed or false proof falls
  back to the verified multilingual model.
- Removes Swift 6 actor-isolation warnings from pure theme appearance lookups
  and aligns a stale boundary-role test with the distinct arrow/diamond catalog
  contract.

## Evidence status

- Candidate app revision: the source/version commit containing this note; its
  exact SHA is recorded immediately after that commit is created.
- Package tests: Core `99/99`, Speech `7/7`, Theme `9/9`, Bottom Menu `8/8`
  PASS (`123/123` total).
- Focused simulator global-canvas, STT2, theme and boundary-policy tests:
  `58/58 PASS`.
- STT2 regional catalog audit: `PASS`; accepted regional slots remain `0`.
- Version, documentation and localization validation: `PASS`.
- Signed Release build, wired iPad install, launch and version/build readback:
  pending.
- Physical global-canvas edge rendering and recognition behavior remain
  unproved until observed on the installed candidate.
