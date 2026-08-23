# Taption 00.01.57 (158)

- Release app version: `00.01.57`
- Document version: `00.01.57-ios`
- App build number: `158`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Recovers a real cut-analysis run only when the sealed detector produces no
  candidates, while preserving its normal thresholds and explicit success,
  no-cut and failure status.
- Applies learned LoRA and DL subtitle timing independently only for an eligible
  language artifact; unsupported languages retain Whisper word timestamps, VAD
  boundaries, canonical-frame midpoint splitting and exact-cut priority.
- Adds operation-owner leases so stopping Auto Caption clears only its own
  progress and late callbacks cannot revive it.
- Keeps Photos-backed projects reopenable without an invalid FCPXML media
  reference and provides retry, home-without-save and cancel choices after a
  failed save.
- Pairs subtitle-style Save and Export controls and exposes only transparent
  subtitle MOV and full video-with-subtitles output in the project popup style.
- Aligns Auto Caption and Settings headers and tabs with Subtitle Style and
  strengthens device export evidence for codec, audio, alpha, cancellation and
  unavailable hardware.

## Evidence status

- Static validation, focused simulator tests and signed-device readback are
  candidate gates for this release.
- Physical hand-driven cut, caption, save and timeline interaction checks remain
  separate from build and installation proof.
- No TestFlight or App Store upload is authorized by this candidate cut.
