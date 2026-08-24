# Taption 00.01.65 (166)

- Release app version: `00.01.65`
- Document version: `00.01.65-ios`
- App build number: `166`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Loads immutable factory defaults from the bundled JSON contract, preserves
  existing project settings, and seeds new projects from the most recently used
  values while keeping project settings independently persisted.
- Applies the requested subtitle, Auto Caption, interface, audio and system
  factory values; removes the Auto Caption restart choice and selects the
  highest-quality valid installed recognition model with Apple Speech fallback.
- Adds project-card swipe editing for title and memo, synchronizes hardware and
  on-screen volume, stabilizes the clip-transition popup/defaults, and prevents
  provisional subtitle-size flashing while a video player is loading.
- Aligns prefix preview/export styling and spacing, including the localized
  Prefix Style terminology and the requested text-menu order.
- Keeps transition audio availability unresolved until both adjacent media
  probes complete, preventing partial probe results from changing stored audio.
- Improves Clip Reorder with one shared bounded filmstrip position, ordinary
  thumbnail and upper-region scrolling, a fixed 0.5-second lift threshold,
  original-position labels and non-committing Reset behavior.

## Evidence status

- Source implementation commit `0e4aecc37` is frozen beneath this version cut.
- Localization and documentation checks, the focused TaptionCoreEngine lane
  (`9 / 9 / 0 / 0`) and a serialized generic-iOS `build-for-testing` pass for
  that source. Existing physical results from older candidates are not reused.
- Candidate commit `047c8f24e` passed a serialized Release iOS build. The exact
  built app carries local embedded provenance SHA
  `047c8f24e92330c8a03d0060114707ac703c51d9`.
- The same signed app was installed on the connected iPad and iPhone; independent
  bundle readback reports `00.01.65 (166)` on both, separate launch commands
  succeeded, and fresh app JSONL sessions report matching version/build.
- Installed embedded-SHA readback, representative real touch, hardware-volume
  behavior, Files UI, rendered subtitle/prefix parity and physical export remain
  unproved until their matching device evidence is captured.
- Bounded startup console attachment captured process launch/termination only;
  it is not unified `os_log` evidence and does not establish a no-warning gate.
- PV-007 Clip Reorder scrolling, the exact delayed lift, Reset/Confirm mutation
  boundaries, 213-clip responsiveness and compact layout remain physical iPad
  and iPhone gates.
- The future Cut v1.3 corpus is unavailable and no v1.3 runtime is sealed or
  adopted. This candidate continues to ship immutable runtime `1.2.0`.
- The owner authorized this physical candidate cut, commit and device cycle on
  `2026-08-24`; this authorization does not include a TestFlight upload.
  Archive/export/upload acceptance, App Store Connect processing, tester
  visibility, installation and physical behavior remain separate gates.
