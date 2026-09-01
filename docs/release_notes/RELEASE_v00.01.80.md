# Taption 00.01.80 (182)

- Release app version: `00.01.80`
- Document version: `00.01.80-ios`
- App build number: `182`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`

## Changes

- Adopts the sealed `TaptionCutAnalysisRuntime 1.3.0` XCFramework built from
  annotated source tag `cut-analysis-v1.3.0`.
- Uses the admitted full-cache Cut Analysis recovery route without the unused
  gradual-transition diagnostic scan while preserving all app-consumed fields.
- Updates dependency and Help version readback to report the active 1.3 runtime.

## Evidence status

- The v1.3 admission chain passed sealed-corpus readback, external-load-free
  cold-seven `147 / 147`, exact source/runtime parity and exact app-recovery
  parity on `5,759 + 478` transitions across all 15 consumed fields.
- The active XCFramework passes canonical `--verify-existing`; post-adoption
  focused XCTest is `33 / 33` PASS and matching builder/evaluator suites are
  `97 / 97` PASS.
- Candidate `00.01.80 (182)` version agreement passes and the three focused
  candidate suites are `34 / 34` PASS.
- Candidate source commit
  `32d8dc901b42aabf0d6449921a63833704a94796` produced a signed Release app
  whose embedded provenance names that exact commit and whose executable
  SHA-256 is
  `502d1e7e422d1e470633e65ac8677ffd87772f8890b32a652dabc41196abba1f`.
- The same signed Release app passed `devicectl` install, installed-app
  bundle/version/build readback and launch on the connected iPad Pro (12.9-inch)
  (6th generation) and iPhone 14 Pro. Device metadata does not independently
  expose the installed source commit or executable hash, so those remain build
  provenance plus exact-install-input evidence rather than device-side SHA
  readback.
- Owner-finger, actual touch/render, keyboard, VoiceOver, thermal and
  output-pixel gates remain separate and unproved.
- TestFlight upload, processing and Internal-group visibility are not part of
  this physical-device request and remain unproved for this candidate.
