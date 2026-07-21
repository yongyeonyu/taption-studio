# Taption 01.03.89 (421)

- Release app version: `01.03.89`
- Document version: `01.03.89-ios`
- App build number: `421`
- Bundle identifier: `com.taption.app`

## Scope

- Perf: first-time waveform extraction (the ~40s cold load on a long clip) is now decoded in parallel across cores. The audio was decoded on a single thread at native sample rate; the cold decode now splits the track into per-core time-range chunks (`AudioWaveformExtractor.readPeaksParallel`) decoded concurrently and merged with element-wise `max()`. Because every peak bucket is PTS-anchored to its absolute timeline position and `max()` is order-independent, the parallel output is identical to the serial pass — no waveform shift or alignment change. Gated by `AISS_WAVEFORM_PARALLEL_DECODE` (default on) for A/B.
- Perf: the timeline-mapped peak hot loop no longer reallocates its per-sample scratch buffers on every peak bucket (hoisted out of the loop, matching the sibling non-timeline path) — removes hundreds of thousands of heap allocations per long-clip decode.
- Carries 01.03.88 (420): NLE clip-trim scrub-overlay fix.

## Verification

- Simulator BUILD SUCCEEDED (iPad Pro 11-inch, Debug); version checkpoint 1/1 PASS.
- Cold-load speedup is device-measured: compare `waveform_loaded elapsed_ms` with parallel on vs `AISS_WAVEFORM_PARALLEL_DECODE=0`. Correctness (waveform looks identical) + the 420 clip-trim finger-test: Dex + owner.
