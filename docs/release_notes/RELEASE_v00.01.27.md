# Taption 00.01.27 (128)

- Release app version: `00.01.27`
- Document version: `00.01.27-ios`
- TestFlight build number: `128`
- Engine contract: `01.15.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Keeps fixed-center subtitle edge auto-scroll advancing at the intended x1
  speed when the visible layout snapshot does not refresh between display-link
  ticks; leaving the 64 pt edge band, release and cancellation still stop it.
- Preserves timeline-derived silence rows during subtitle segment move commit,
  so the released timing matches the visible preview while canonical subtitle
  storage continues to exclude synthetic rows.

## Evidence status

- Candidate source and static version/document agreement passed at
  `f5cdc2bbe5b8e72ec61ee046110dffc425a1a289`.
- Focused Simulator regression executed `3/3` tests with 0 failures and 0
  skips: the version checkpoint, fixed-center subtitle edge auto-scroll and
  synthetic-silence-row move commit.
- Serialized Release build and strict code-signature verification passed. The
  resulting app embeds `main@f5cdc2bbe5b8` and was installed and launched on
  the connected iPad Pro 12.9-inch (6th generation), iPadOS 26.6.
- Installed identity readback passed for `com.taption.studio`, version
  `00.01.27`, build `128` at the newly installed device bundle path.
- Direct owner-finger checks for far-end fixed-speed auto-scroll and
  silence-row placement through release/save/reopen remain unproved; install,
  launch and readback do not close those interaction gates.
- TestFlight/App Store upload is not authorized for this cycle.
