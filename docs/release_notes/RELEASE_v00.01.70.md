# Taption 00.01.70 (171)

- Release app version: `00.01.70`
- Document version: `00.01.70-ios`
- App build number: `171`
- Engine source contract: `TaptionCoreEngine 01.22.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Adds an immutable frame-only Clip Edit projection cache that precomputes
  stable clip slots and source-local subtitle pieces, so the pointer and display
  paths publish only the newest stable-ID order instead of repeatedly
  materializing the full edit document.
- Stores the rebuildable cache as a bounded, checksum-verified project asset
  under the managed `.assets` directory. Cut Analysis prepares it once after
  the final edit batch, canonical save publishes it atomically, and project open
  validates and hydrates it or rebuilds from authoritative FCPXML/SRT data.
- Defers subtitle and VAD materialization until a clip lift settles, keeps the
  240 Hz input path free of canonical timeline, composition, Undo and save work,
  and limits the player rebuild to the settled edit boundary.
- Preserves exact frame/FPS, subtitle split/delete, Reset, Cancel, Confirm, Undo
  and save/reopen semantics. Existing projects remain authoritative and open
  without the optional cache asset.

## Evidence status

- TaptionCoreEngine passes `205 / 205`; the focused hosted Simulator lane passes
  `44 / 44` at
  `ios/Reports/CN8L4E2Q7V-simulator/focused-tests-r6.xcresult`.
- The `300` clip / `1,000` subtitle production-path proxy records input
  p95/max `0.147 / 0.167 ms` and display-work p95/max
  `0.186 / 0.205 ms`, within the `4.167 ms` input budget.
- Generic iOS build-for-testing and direct Simulator install/launch/render pass
  for the source-complete implementation. These do not prove a physical-device
  install or touch behavior.
- Version/document agreement and documentation validation pass. The serialized
  Release build and development signature pass for exact candidate
  `b4ca3004422529290bfe7959cc32843cf2bb41dc`; the 12.9-inch iPad install,
  independent `com.taption.studio` / `00.01.70` / `171` readback, launch and
  running-process readback also pass. The current-session app log is bound at
  `handoff/00.01.70-171-20260825T165853Z/20260826-021231-MH8Q4N2V7P-ipad171-latest.jsonl`.
- During automatic project restoration that app session emitted one
  `timeline_drag_surface_frame_sync` failure while its seek-settle window was
  still open, then recovered to `pass` about `0.4 s` later and remained aligned
  at the later sample. This is classified as a transient launch diagnostic, not
  direct Clip Edit touch proof; no source change or rebuilt candidate follows
  from it without same-candidate reproduction.
- Physical Clip Edit cache creation/hydration, sustained owner-finger drag,
  frame-truth, memory and thermal proof remain open on iPad and iPhone until
  directly observed. XCUITest remains canceled and must not be run without
  renewed owner approval.
- Cut Analysis v1.3 remains corpus-gated at `60` unique samples; labels,
  adjudication and its seal/tag remain incomplete. The shipping runtime stays
  at `1.2.0`.
