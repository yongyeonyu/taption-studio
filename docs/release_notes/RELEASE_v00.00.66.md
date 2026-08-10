# Taption 00.00.66 (67)

- Release app version: `00.00.66`
- Document version: `00.00.66-ios`
- App build number: `67`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Separated subtitle-editor interactions so a text long press enters reorder,
  a text double tap opens row actions, time tags keep their timing controls and
  an outside tap cancels an active reorder before a single release commit.
- Restored Canvas popup controls and actions, marker and memo entry, unified
  chapter popup sizing and footer placement, and richer optional subtitle logs.
- Completed the themed 5 x 5 avatar-expression picker, cue-wide expression
  application and character-pack import-source flow while preserving project
  metadata across save and reopen.
- Updated the reviewed English and Korean localization catalog for the changed
  editor, avatar, chapter, Canvas and settings surfaces.

## Evidence status

- The same app source before this version-only cut passed simulator
  `build-for-testing` and the focused subtitle-editor lane (`39/39`), broader
  changed-feature lane (`217/217`), Canvas UI lane (`4/4`) and
  `TaptionAvatarPolicy` package tests (`9/9`), with no failures or skips.
- Documentation validation, localization validation and `git diff --check`
  passed before the version cut. The version contract and release checkpoint
  are revalidated for this candidate.
- The candidate source revision is the Git commit containing this release note.
- Signed-device build, installation, automatic launch and installed-app
  version/build readback are required before handoff.
- Automatic launch proves process startup only. Physical interaction checks for
  the changed editor and avatar behavior remain explicit owner verification
  gates.
