# Taption 00.00.60 (61)

- Release app version: `00.00.60`
- Document version: `00.00.60-ios`
- App build number: `61`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`

## Changes

- Prevented transient inactive-state background expiration from falsely
  cancelling an active Auto Caption run, and preserved truthful failure status.
- Added Auto Caption settings save, per-tab blue progress indicators and safe
  model-download coordination during automatic cache cleanup.
- Kept Canvas aspect, fit and resolution sliders live while editing and applied
  the selected Canvas output settings to burned-subtitle video export.
- Standardized Subtitle, Auto Caption, Settings and Chapter popup viewports,
  and aligned the speaker-filter labels, counts and selection check.
- Added six ordered split themes with a gray global-canvas transition between
  light and dark surfaces.
- Added bounded streaming `.taptionarchive` project transfer files containing
  the original FCPXML and its asset tree, with CRC validation, path and size
  limits, cancellation and background import.
- Compressed diagnostics, reclaimed transient caches at launch and Home while
  preserving projects, recovery data, evidence and downloaded models, and kept
  model storage visible to the user.
- Applied the independent review findings for archive memory safety, archive
  import responsiveness, cache/download races and settings-save error truth.

## Evidence status

- The sealed `TaptionWaveformRuntime.xcframework` source and binary hashes pass
  with contract `01.09.00` and policy source revision
  `be018b8d8bd5242b77727881777b7567e44f9ebd`.
- The final focused simulator batch passed `165/165`; the independent-review
  closure batch passed `26/26`; the release-version and waveform-boundary
  checkpoints passed `2/2`; `TaptionCoreEngine` passed `87/87` package tests.
- The final independent re-review found no remaining actionable P0 or P1
  finding; simulator source evidence remains separate from device interaction.
- Localization, documentation, version-contract and diff checks pass.
- Physical installation, installed-artifact readback and runtime interaction
  are separate device-handoff gates and are not claimed by this source note.
