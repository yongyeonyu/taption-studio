# Taption 00.01.20 (121)

- Release app version: `00.01.20`
- Document version: `00.01.20-ios`
- TestFlight build number: `121`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Gives every editor theme distinct, readable global-canvas clip, subtitle and
  silence segment colors while preserving stable theme identifiers and removing
  racing-team names from public theme copy.
- Aligns Settings popup surfaces with the popup footer and Auto Caption item
  surface roles, and gives subtitle-editor silence-add controls distinct active
  and inactive presentation without disabling gap insertion.
- Uses the active theme's primary subtitle text color in the subtitle-split
  popup and lets a single tap outside the popup and touch widget cancel the
  draft without committing it.
- Preserves one shared playhead line, removes the duplicate local canvas line,
  and restores the held-double-tap x1-x6 shuttle guide while keeping the normal
  playhead-knob colors.
- Preserves the complete touch-widget contract: long press enters precise
  search, completed double tap runs transport `I`, held-double-tap travel runs
  fast search, and split single/double taps cancel/confirm exactly once.

## Evidence status

- Frozen pre-cut source base:
  `80808f64db0e19f6166a22ed60b6968e7d9d26a2`.
- Current-source ThemeKit tests passed `10/10` with zero failures.
- Focused Simulator theme, localization, settings, silence, waveform, split and
  touch-widget regression passed `370/370` with zero failures or skips.
- Simulator UIKit gesture coverage passed `6/6`: split outside/single/double
  taps and precise, completed-double and held-double touch-widget routes.
- Localization generation and `git diff --check` passed on the frozen source.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the signed installed app rather than inferred from this note.
- Release build, signing, install, launch and installed
  bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback.
  TestFlight upload and direct owner-finger gesture/color feel remain unproved.
