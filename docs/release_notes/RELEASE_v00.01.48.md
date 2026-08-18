# Taption 00.01.48 (149)

- Release app version: `00.01.48`
- Document version: `00.01.48-ios`
- App build number: `149`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Publishes subtitle-time edits into the visible segment presentation on every
  input change, then commits the submitted timing and Ripple state together on
  Apply so the saved segment matches the preview.
- Keeps a held whole-subtitle move anchored to the finger while edge scrolling
  carries it beyond the original viewport, with fixed edge speed reduced from
  `720 pt/s` to `360 pt/s`.
- Restores `24 pt` horizontal and `18 pt` vertical safe spacing around the
  subtitle-time popup in the popup owner.
- Clears every audited rebuildable waveform, language/help and temporary
  export/import cache from Clear Cache.
- Stores project waveform, source-waveform and VAD assets as atomic gzip data,
  while retaining legacy uncompressed reads and failing closed on corruption.

## Evidence status

- `TaptionCoreEngine` passed 171 tests and `TaptionSubtitlePolicy` passed 28
  tests with no failures.
- The changed-owner iPad simulator run passed 842 tests with 0 failures and 0
  skips, covering timing preview/Apply, whole-subtitle movement, edge scrolling,
  popup layout, Clear Cache and compressed project caches.
- The full serial simulator target did not pass: 6,681 passed, 31 failed and 2
  skipped. All 17 failed cases adjacent to the changed owners reproduced with
  the same case list on unchanged baseline SHA `deb68b6ee505`; they are recorded
  as pre-existing suite debt rather than evidence of a new regression.
- The clean archive and exported IPA retained `00.01.48 (149)` and provenance
  `main@69122fbf45ee` / `69122fbf45ee4d1136c8870ec29c1c9c667ca8ec`.
  The IPA used Apple Distribution signing with `get-task-allow=false` and
  `beta-reports-active=true`; its SHA-256 is
  `7ef45e0fc6469131989468163838975c222502a57295c740de5fc4d6bffe84aa`.
- TestFlight delivery `0c975857-f75e-4cb2-ab11-8c337a8b99d2` completed with
  build and import state `VALID`, audience `INTERNAL_ONLY`, App Store Connect
  presence confirmed and non-exempt encryption disabled.
- Physical-device install, readback and owner-finger behavior remain separate
  unavailable gates queued as `LOG6P4N8Q2` and `ENC7H3M9Q2` in root `temp.md`.
