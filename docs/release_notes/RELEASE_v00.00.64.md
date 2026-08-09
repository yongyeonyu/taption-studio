# Taption 00.00.64 (65)

- Release app version: `00.00.64`
- Document version: `00.00.64-ios`
- App build number: `65`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Stabilized the merged avatar and emoticon system around immutable Image Sheet
  versions, bounded decoded-sheet and export caches, deterministic 25-tile
  talking previews and transparent-PNG-safe normalization.
- Made project saves stage avatar assets, hash-bind required cue metadata and
  roll back canonical files on synchronous failure. Slow FCPXML reopen now
  restores speaker-line and cue-avatar performance metadata.
- Preserved speaker and avatar metadata during one-frame overlap correction and
  restored SRT color-tag ownership to the existing project editor setting.
- Corrected Talking sheet generation, protected approved owner-cat assets and
  aligned Help, quick-picker and trackpad accessibility behavior with the
  Talking-only/optional-Expression contract.

## Evidence status

- `TaptionAvatarPolicy` package: `9/9` passed in two suites.
- Avatar generation and normalization script regressions: `3/3` passed.
- Serialized arm64 iPad simulator build-for-testing completed successfully.
- Focused avatar, project persistence, reopen, export, subtitle timing, style
  and accessibility result: `237/237` passed, `0` failed, `0` skipped.
- The release-version checkpoint executed and passed `1/1` for
  `00.00.64 (65)`.
- Localization catalog generation/check passed after adding authored English
  and Korean project-save recovery messages.
- Physical-device build, install, automatic launch and installed-app readback
  passed on the wired iPad Pro (12.9-inch) (6th generation), iPadOS `26.5.2`,
  for source commit `f69b5e62489e130fbc669b55f3d3b4ed3b03058c`.
- Installed bundle `com.taption.studio` reports version `00.00.64`, build `65`;
  bundled provenance reports the same source commit and the embedded waveform
  runtime reports `01.09.00`.
- Manual avatar import, picker, project reopen and burned-video inspection on a
  physical iPad remain explicit verification gates; simulator tests are not a
  substitute for those observations. Automatic launch proves process startup,
  not those manual interactions.
