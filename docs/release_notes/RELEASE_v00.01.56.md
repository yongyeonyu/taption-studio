# Taption 00.01.56 (157)

- Release app version: `00.01.56`
- Document version: `00.01.56-ios`
- App build number: `157`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Reuses cached clip-reorder thumbnails and stable preview identity so dense
  drag-and-drop updates avoid redundant image work while preserving immediate
  visible order publication.
- Replaces the subtitle-move viewport-percentage trigger with current visible
  subtitle-slot bands: the first two and last two slots own continuous edge
  scrolling, leaving those bands stops immediately, and direction reversal no
  longer depends on latched touch history.
- Keeps subtitle slot-band selection linear with fixed-small retained geometry
  and refreshes it from current viewport coordinates during scrolling.

## Evidence status

- The final changed-owner simulator suite plus version checkpoint passed
  `224/224` with zero failures and zero skips in
  `ios/Reports/RC8M4Q2K7P-final.xcresult`; the zero-execution gate confirmed all
  `224` tests ran.
- `git diff --check`, documentation validation and static version agreement
  passed before commit.
- Signed iPad build, install, launch and installed bundle/provenance readback
  remain candidate-specific gates and will be recorded in the matching
  `handoff/` cycle.
- Physical hand-driven clip and subtitle motion remains a separate observation
  gate; installation alone does not prove gesture smoothness or correctness.
- No TestFlight or App Store upload is authorized by this candidate cut.
