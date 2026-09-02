# Taption 00.01.84 (186)

- Release app version: `00.01.84`
- Document version: `00.01.84-ios`
- App build number: `186`
- Engine source contract: `TaptionCoreEngine 01.24.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.2`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Extracts the existing FCPXML asset manifest and project-browser metadata DTOs
  into the Foundation-only `TaptionProjectFormatKit` package while preserving
  the persisted JSON schema, rename behavior and app-owned file transactions.
- Extracts the unchanged pinned libfvad payload, native handle and frame
  decision facade into `TaptionVADRuntime`; audio conversion, frame buffering,
  segment assembly, project state and UI remain app-owned.
- Expands Help > Detailed Version to 31 mechanically reconciled entries and
  records both package boundaries in the component dependency graph.
- Makes the physical VAD proof publish its running state only after the VAD job
  is scheduled and preserves a one-second XCUITest observation window; this is
  confined to the beta-device test environment.

## Evidence status

- `TaptionProjectFormatKit` package tests pass `6 / 6`; the app writer,
  rename/duplicate and package-boundary selection passes `18 / 18`.
- `TaptionVADRuntime` package tests pass `5 / 5`; the real libfvad
  trainer-compile suite passes `6 / 6`; selected VAD and speaker app suites pass
  `55 / 55` (`xcresult`: 76 passed, 1 skipped, 0 failed).
- The final combined Simulator selection passes `82 / 82`; its result-bundle
  summary reports 103 passed, 1 environment skip and 0 failures across the
  release checkpoint, project format, VAD/speaker and continued-analysis proof
  contracts.
- Dependency catalog/graph tests pass `13 / 13`; the generated graph contains
  36 nodes and 55 edges with zero cycles or inventory issues. The vendored
  libfvad payload remains byte-identical at SHA-256
  `00e01b74b025fbbd6f63023df415cae663d0f9f6fdf478e2954fd6c739dbcf24`.
- Clean app-source commit
  `df35efb2ffd6772d6e052383489e7c026e4c7d36` is pushed to `upstream/main`.
  The signed Release embeds that exact provenance, passes strict deep code-sign
  verification and has executable SHA-256
  `d023905bda061c57ed38f938d578a6cdc5282fcee29cf3942e20c4d963644c8e`.
- The same Release app installed on the connected 12.9-inch iPad Pro, read back
  as `com.taption.studio` `00.01.84 (186)` with `builtByDeveloper=true`, and
  launched separately at PID `11880`. Build evidence is
  `ios/Reports/GOAL0902C1/release-build-r1.xcresult`; install, readback and
  launch evidence is under `ios/Reports/GOAL0902C1/ipad-device/`. Installed-app
  metadata does not independently expose the embedded source SHA or executable
  hash.
- Actual owner-finger touch, rendered output, VoiceOver, sustained performance,
  thermal behavior and remaining background-analysis lanes stay separate
  physical-device gates.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
