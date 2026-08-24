# Taption 00.01.64 (165)

- Release app version: `00.01.64`
- Document version: `00.01.64-ios`
- App build number: `165`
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

## Evidence status

- Source implementation commit `167e30c28` is frozen beneath this version cut.
- A serialized generic-iOS `build-for-testing` completed successfully without
  launching a simulator or executing tests, as explicitly requested by the
  owner. Localization generation, JSON validation and diff checks pass.
- No simulator test result is claimed for this candidate. Existing physical
  test totals from older candidates are not reused.
- Install/readback, launch, real touch, hardware-volume behavior, Files UI,
  rendered subtitle/prefix parity and physical export remain unproved until the
  owner tests this build and uploads fresh device logs.
- The future Cut v1.3 corpus is unavailable and no v1.3 runtime is sealed or
  adopted. This candidate continues to ship immutable runtime `1.2.0`.
- The owner explicitly authorized direct `main` push and TestFlight upload on
  `2026-08-24`. Archive/export/upload acceptance, App Store Connect processing,
  tester visibility, installation and physical behavior are separate gates.
