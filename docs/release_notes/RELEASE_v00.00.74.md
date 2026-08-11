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
- Candidate source revision is
  `9caa75ddd175e041451f5465e3f58579a6328bb9`. Local `main` and
  `upstream/main` matched that clean revision before the serialized Release
  device build. Embedded provenance reported `main@9caa75ddd175` and the same
  full SHA.
- Release build, iPad install and launch passed. Installed-app readback reported
  `com.taption.studio`, version `00.00.74` and build `75` on iPad Pro
  (12.9-inch, 6th generation), iPadOS 26.5.2. Evidence is retained under
  `handoff/00.00.74-75-20260811T151046Z/`.
- Representative physical drag/playback, VAD/DL boundary and memory-pressure
  behavior remain unproved; installation and readback do not close `PV-001`,
  `PV-002` or `PV-006`.
- Archive, TestFlight/App Store upload and processing are not requested for this
  candidate and remain unproved.
- Public-release blockers in `docs/planning_queue/ACTION_ITEMS.md` remain open.
