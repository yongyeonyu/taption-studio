# Taption 00.01.53 (154)

- Release app version: `00.01.53`
- Document version: `00.01.53-ios`
- App build number: `154`
- Engine source contract: `TaptionCoreEngine 01.20.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Unifies long-press and `<<` / `>>` subtitle movement, clamps movement to the
  first and last ordered subtitle slots, and places the final playhead at the
  moved subtitle start.
- Adds the themed subtitle-move editor state and dark-blue special-button mode,
  including tap-to-confirm and chord-to-confirm exits.
- Keeps repeated clip reordering able to reach the final slot, restores clip
  trim-arrow touch routing, and commits caption/cache remapping once per clip
  drag instead of rebuilding document-sized retained surfaces at 240 Hz.
- Adds the subtitle-style footer export menu for SRT, transparent subtitle-only
  MOV, and subtitle-plus-video output after saving the current style.
- Preserves exact transition-owned subtitle timing when clip order changes.

## Evidence status

- Localization, documentation, dependency-catalog, version and diff checks are
  passing for the build-154 candidate.
- The final focused simulator suite passed `264/264` with zero failures and
  zero skips in `ios/Reports/MV19K2Q7R4-final-r33.xcresult`.
- The 1,000-subtitle / 300-clip reorder proxy avoids canonical subtitle-cache,
  revision and transcript rebuilds at display cadence while updating one
  retained frame-only subtitle host. In an optimized Release simulator test its
  high-zoom p95 is `1.888 ms` and density-LOD p95 is `0.727 ms`, both within
  the `4.167 ms` 240 Hz frame budget
  (`ios/Reports/MV19K2Q7R4-240hz-release-r32.xcresult`, `1/1` passed).
- The internal-only TestFlight delivery for source
  `4c0aeb50bb0c1e0a082f0e42c5e2cf5a9d3353cc` completed with build and import
  status `VALID` and is present on App Store Connect. Delivery UUID:
  `a94de2c2-9ad7-4edd-b929-eee4d7478ec8`.
- Signed iPad installation, bundle/provenance readback and direct physical
  gesture observation remain separate gates.
