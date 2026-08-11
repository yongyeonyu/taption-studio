# Taption 00.00.74 (75)

- Release app version: `00.00.74`
- Document version: `00.00.74-ios`
- App build number: `75`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Adapts retained timeline-page capacity to memory pressure while keeping the
  ruler, waveform, clips and subtitle surfaces on one immutable generation and
  exact frame interval.
- Makes waveform extraction cancellation, purge rejection, progress delivery
  and persistence ownership deterministic. Cold non-progressive loads retain
  parallel extraction, while memory and disk cache work remains bounded and
  observable.
- Records the packet actually accepted by each live waveform host, including
  multi-window interleaving, delayed installation acknowledgement and host
  teardown, so `placed_stale` reflects installed presentation truth.

## Evidence status

- The reviewed pre-cut source passed the five focused simulator suites 124/124
  with zero failures or skips: waveform loading, adaptive cache allocation,
  retained-page capacity, subtitle materialization windows and waveform GPU
  presentation diagnostics.
- Version agreement and documentation validation passed. The focused release
  checkpoint executed 1/1 with zero failures or skips.
- The candidate source revision is the clean commit containing this release
  note. Its exact SHA must be recorded from build provenance and physical
  readback after the commit is pushed.
- Physical iPad install and version/SHA readback remain pending. Installation
  alone does not close `PV-001`, `PV-002` or `PV-006` physical behavior gates.
- Archive, TestFlight/App Store upload and processing are not requested for this
  candidate and remain unproved.
- Public-release blockers in `docs/planning_queue/ACTION_ITEMS.md` remain open.
