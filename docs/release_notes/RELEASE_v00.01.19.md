# Taption 00.01.19 (120)

- Release app version: `00.01.19`
- Document version: `00.01.19-ios`
- TestFlight build number: `120`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Moves every UI-free touch-widget state transition, classifier, geometry,
  routing, shuttle, detent and control-column decision into the
  `TaptionCoreEngine` library while retaining UIKit, SwiftUI, display-link,
  AVFoundation, haptic, logging and project-mutation work in app adapters.
- Restores the complete one-finger contract: stationary long press enters
  precise search, a completed double tap runs the transport `I` action, and a
  held second tap plus horizontal travel runs signed fast search with speed
  control and one terminal release.
- Preserves split, Home, popup and multi-finger priority, synchronous frame
  publication, popup-disable recovery and the existing ruler and knob UI.
- Expands the public API, binary-consumer and architecture boundary contract for
  the packaged touch-widget runtime state.

## Evidence status

- Frozen pre-cut source base:
  `1c17106fc1e63b0c2102a540440d774477e60c5e`.
- Current-source `TaptionCoreEngine` package tests passed `124/124`; the direct
  non-`@testable` binary consumer typechecked successfully.
- Focused Simulator touch-widget, routing, shuttle, audio, zoom and architecture
  regression passed `354/354` with zero failures or skips.
- Simulator UIKit gesture coverage passed `3/3`: stationary long press entered
  precise search, held-double-tap travel ran fast search, and a completed
  double tap ran the transport `I` action.
- Documentation, version agreement, package import boundary and `git diff`
  checks passed on the pre-cut source.
- The exact candidate revision is this clean version-cut commit and must be
  read back from the signed installed app rather than inferred from this note.
- Release build, signing, install, launch and installed
  bundle/version/build/source-SHA readback must pass for this cycle.
- This cycle is authorized for direct iPad installation and identity readback.
  TestFlight upload and direct owner-finger gesture feel remain unproved.
