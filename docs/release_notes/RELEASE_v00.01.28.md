# Taption 00.01.28 (129)

- Release app version: `00.01.28`
- Document version: `00.01.28-ios`
- TestFlight build number: `129`
- Engine contract: `01.15.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Treats generated silence rows as first-class timeline reorder items: a
  0.4-second body hold moves the silence row directly, while moving a real
  subtitle carries crossed silence rows through the same live insertion model
  without leaving stale subtitle bodies or text behind.
- Preserves leading, trailing and adjacent silence identity, order and exact
  frame duration through reorder, native-project save and reopen; SRT remains a
  real-cue-only derivative with the moved subtitle timing.
- Gives silence rows the standard two boundary controls. Inner-edge edits
  ripple the appropriate timeline side without changing real-subtitle
  durations, adjacent-silence seams redistribute their fixed total, and a
  zero-frame silence deletion restores with one Undo.
- Applies the standard moving chrome and changed-time markers to silence rows,
  commits once on release, restores exactly on cancellation, and clears timing
  markers after a successful project or SRT save.

## Evidence status

- Focused Simulator regression executed `250/250` tests with 0 failures and 0
  skips, covering first-class silence reorder, live replacement, boundary
  ripple, deletion/Undo, save/reopen persistence and the release-version
  checkpoint.
- Static version/build/release-note agreement, documentation validation and
  `git diff --check` passed before candidate admission.
- Candidate source `48871d5231bcf8e649e077964f9a63c58c73e279` was
  committed and pushed to `main`; the freshly fetched tracking ref matched it.
- A clean detached worktree at that exact candidate passed the serialized
  generic-iOS Release build and strict code-signature verification. The built
  app reports bundle `com.taption.studio`, version `00.01.28`, build `129`, and
  embeds provenance SHA `48871d5231bcf8e649e077964f9a63c58c73e279`.
- The exact built app installed and launched on the connected iPad Pro
  12.9-inch (6th generation), iPadOS 26.6. Installed-app readback reports
  `com.taption.studio`, version `00.01.28`, build `129` at the newly installed
  device bundle path.
- Direct owner-finger verification of silence reorder, boundary ripple and
  save/reopen on the iPad remains unproved until observed on the installed
  candidate; install and launch alone do not close these interaction gates.
- TestFlight/App Store upload is not authorized for this cycle.
