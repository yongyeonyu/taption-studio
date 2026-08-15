# Taption 00.01.29 (130)

- Release app version: `00.01.29`
- Document version: `00.01.29-ios`
- App build number: `130`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Treats real subtitles and generated silence as the same first-class reorder
  rows. A hold can enter movement from the body or either boundary arrow,
  including the playhead-highlighted row, and returning to the source range
  releases as an exact no-op.
- Keeps silence identity and exact duration, including zero-frame silence,
  while moving across leading, trailing or adjacent silence. Silence uses the
  same playhead outline role as a real subtitle while retaining its silence
  fill.
- Publishes subtitle-split outside-tap dismissal synchronously on first contact
  through a duplicate-safe, timer-free policy so the input callback remains
  inside the 240 Hz interaction budget.
- Exposes the current touch-widget routing/state policies and subtitle segment
  selection, trim, reorder, split, merge, overwrite, delete, silence,
  highlight and cancellation calculations through `TaptionCoreEngine
  01.16.00`; UIKit/SwiftUI, document, Undo, save, haptic and player effects
  remain in app adapters.

## Evidence status

- `TaptionCoreEngine` Debug and Release suites executed `138/138` tests with
  zero failures. Release subtitle reorder p95 was `0.601 ms` against the
  `4.167 ms` 240 Hz budget.
- Focused Simulator validation executed `175/175` tests with zero failures.
  Final scoped Simulator regression executed `577/577` tests with zero
  failures, including body/arrow/silence reorder, source-range no-op,
  trim/merge execution paths, split dismissal, version checkpoint,
  architecture and import boundaries.
- Serialized Release build, Git publication and connected-iPad
  installation/readback remain separate candidate evidence lanes and are
  reported from the final committed source.
- Direct owner-finger verification of the installed interaction remains a
  separate physical-observation gate; install and launch alone do not prove
  gesture feel.
- TestFlight/App Store upload is not authorized for this cycle.
