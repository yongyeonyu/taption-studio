# Taption 00.01.85 (187)

- Release app version: `00.01.85`
- Document version: `00.01.85-ios`
- App build number: `187`
- Engine source contract: `TaptionCoreEngine 01.24.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Paces only background-safe Vision work against measured process CPU time,
  targeting a 60% duty cycle with interruptible 50 ms idle slices; foreground
  Cut Analysis behavior and frame results remain unchanged.
- Fails closed with `background_cpu_overcommitted` when unrelated sustained
  process load prevents recovery below the target within ten seconds, without
  misclassifying that condition as user cancellation.

## Evidence status

- The `1.3.3` package suite passes `133 / 133`; builder contract tests pass
  `17 / 17`; both background evaluators pass `5 / 5`.
- Exact-source accuracy preserves all `693 / 693` expected ladder boundaries.
  Canonical cold-seven passes `147 / 147`, with zero misses/extras and endpoint
  runtime ratio `2.477`. Both runs bind package SHA-256
  `a43a806c65d78c63fda3229f56ac2adbfae3454b85dbffa34e8f4a679ea4cf6b`
  and executable SHA-256
  `0422e1e86b2d0328e274ec9150d0a4f09c7cad154a09607533eb3d266eeef47c`.
- The sealed runtime points to source commit
  `6c44ae7c3ca558d43921b701efa49b51231a14fd`; canonical build verification and
  independent `--verify-existing` both pass. The annotated
  `cut-analysis-v1.3.3` tag remains local and is not pushed.
- RuntimeBoundary, Help and release-checkpoint focused Simulator tests pass
  `34 / 34`. Signed Release build and device install/readback/launch remain
  pending and are not inferred from Simulator evidence.
- Actual owner-finger touch, rendered output, VoiceOver, sustained performance,
  thermal behavior and remaining background-analysis lanes stay separate
  physical-device gates.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
