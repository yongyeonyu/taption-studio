# Taption 00.00.67 (68)

- Release app version: `00.00.67`
- Document version: `00.00.67-ios`
- App build number: `68`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Integrated the VAD, word-boundary provenance and final Auto Caption boundary
  policy while preserving project reset, cancellation and reopen ownership.
- Integrated the cut-analysis v1.1 library and regression fixes. The app still
  references the preserved v1.0 binary; this candidate does not switch the app
  package reference to the v1.1 binary.
- Integrated the selected editor, avatar and empty-chapter workflows, including
  avatar preview/export alignment and row interaction behavior.
- Made legacy avatar-sheet migration one-time and non-overwriting, ignored
  directory entries masquerading as PNG files and localized direct-import
  validation failures with specific user-facing reasons.
- Updated the active avatar-folder contract to `Avatars/Talking` with optional
  same-named `Avatars/Expression` data.

## Evidence status

- The frozen app source before this version-only cut passed the focused changed
  feature lane (`134/134`), `TaptionAvatarPolicy` package tests (`9/9`),
  simulator `build-for-testing`, documentation tests (`7/7`) and localization
  tests (`10/10`), with no failures or skips.
- Documentation validation, localization resource agreement and
  `git diff --check` passed before the version cut.
- The version contract passed and the release-checkpoint selector executed
  `1/1` test with no failures or skips for this candidate.
- The installed candidate source revision is
  `d336526db6bfe519c3ec3f1b7b2232db28903019`.
- That clean candidate produced an Apple
  Development-signed device build and was installed and automatically launched
  on the connected iPad Pro (12.9-inch) (6th generation), iPadOS `26.5.2`.
- Installed-app readback passed for bundle `com.taption.studio`, version
  `00.00.67` and build `68`; generated build provenance names the same
  candidate source commit.
- Automatic launch proves process startup only. Physical interaction checks for
  the changed editor, avatar, VAD and cut-analysis behavior remain unproved
  owner verification gates.
