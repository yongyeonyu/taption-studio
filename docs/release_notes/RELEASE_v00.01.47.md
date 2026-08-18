# Taption 00.01.47 (148)

- Release app version: `00.01.47`
- Document version: `00.01.47-ios`
- App build number: `148`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Chooses the subtitle seam nearest a dissolve edit point so a cue that starts
  on the playhead's right side stays on that side after transition alignment.
- Commits the subtitle-time popup's submitted Ripple state and final frames
  instead of replacing them with a stale live-preview draft.
- Uses one player presentation width for subtitle layout and rasterization so
  enlarged subtitle backgrounds keep their text vertically centered.
- Converts subtitle-move touches into viewport coordinates, keeping the center
  60% stationary and using constant x1.0 edge scrolling only in the outer 20%.

## Evidence status

- Static version, documentation, localization and whitespace validation passed.
- At clean candidate SHA `deb68b6ee505`, `TaptionCoreEngine` passed 171 tests
  and `TaptionSubtitlePolicy` passed 28 tests with no failures.
- At the same clean candidate SHA, the focused iPad simulator run passed 669
  tests with 0 failures and 0 skips, covering transition, subtitle-time,
  player-overlay and timeline-gesture owners.
- The connected-iPad Release build produced `00.01.47 (148)` with provenance
  `main@deb68b6ee505` and full commit
  `deb68b6ee50561538f6bc3b785b96147c288a527`.
- The clean distribution archive and exported IPA retained that exact
  version/build/SHA and used Apple Distribution signing with
  `get-task-allow=false` and `beta-reports-active=true`.
- TestFlight delivery `38e52ed8-948a-4d7c-bf1f-b03982fa8302` completed with
  build, import and processing state `VALID`, audience `INTERNAL_ONLY`,
  App Store Connect presence confirmed and non-exempt encryption disabled.
- The subsequent install did not complete: CoreDevice acquired the device
  tunnel, then reported that the iPad disconnected immediately. No launch or
  installed-app version/SHA readback exists for this candidate. Reconnect and
  unlock the iPad, install this same candidate, then perform readback before
  any physical behavior verdict.
- Owner-finger interaction and encoded-video performance remain separate gates
  after install and readback; their live definitions remain queued as
  `LOG6P4N8Q2` and `ENC7H3M9Q2` in root `temp.md`.
