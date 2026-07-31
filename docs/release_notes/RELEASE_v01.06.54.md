# Taption 01.06.54 (686)

- Release app version: `01.06.54`
- Document version: `01.06.54-ios`
- App build number: `686`

This candidate prevents a cancelled AV1 conversion from publishing a late
success result and adds a physical-device gate for styled burned-subtitle
video export.

## AV1 cancellation

- A cancelled AV1 task must still be active at the exact point where its
  asynchronous result is accepted.
- A late completion after cancellation can no longer restore 100% progress,
  load the cancelled HEVC output, repopulate a managed cache entry or leave its
  just-finished temporary output behind.
- The focused policy tests cover both task cancellation and cleared product
  state; physical AV1 cancel cleanup is rerun on this exact candidate.

## Burned subtitle export proof

- The internal physical-device plan uses the production MP4 export and cancel
  functions with a staged real video and paired SRT.
- The device report records HEVC selection, duration/FPS, orientation, audio
  preservation, style inputs, peak RSS, thermal state and cancellation cleanup.
- The recovered output is checked on the Mac for first/middle/last visible
  subtitle pixels and audible audio.

## Required gates

- Pass version, localization, source and public-release audits.
- Pass the focused AV1 cancellation and test-console catalog tests.
- Pass a serialized generic iOS Release build.
- Commit and push the complete candidate before installing that exact commit.
- Install and read back `01.06.54 (686)` on the connected iPad and iPhone.
- Keep current physical behavior, App Store account state and third-party NLE
  application opens classified separately from local build/test evidence.

## Evidence status

- The AV1 cancellation and burned-export catalog regressions passed 5/5 on the
  iPad simulator.
- Candidate 684 physical AV1 route passed 7/7. Candidate 685 blocked its late
  UI/cache publication but proved the decoder could still finish one temporary
  file after cancellation; 686 removes that stale output at the rejection gate.
- Candidate 686 passed the physical iPad AV1 cancellation plan 7/7 with no
  stale output. Its iPad burned-subtitle plan passed 8/8, and the recovered
  HEVC output passed host orientation, duration/FPS, audio and
  first/middle/last caption-pixel analysis. The paired iPhone remains locked,
  so its burned-output run has not started.
- Candidate 684 completed the representative long-project, selective STT2 and
  Apple Speech device lanes. Timeline product source is unchanged in 686; the
  current 686 long-project A/B also passed 11/11 in both seek-priming arms with
  retained reverse count zero. The constant-velocity bench issued zero priming
  requests, so a real decelerating-finger comparison remains open.
- The serialized 686 Release build and archive passed. `01.06.54 (686)` from
  product commit `bf0c1b101` was installed and read back on both the connected
  iPad and iPhone.
- Physical XCUITest attempted both the video vertical-swipe and explicit
  keyboard-hide selectors, but iPad UI automation could not be enabled by the
  runner; zero tests executed and no product verdict was assigned.
- Six clean no-alpha, accepted-size screenshots for each device family and the
  local 686 submission packet are ready. App Store Connect entry remains
  blocked on account login.
- LumaFusion 5.5.1 launched on the iPad but did not import the synthesized
  30-minute/1,000-cue `.lfpackage`; native-package compatibility is not claimed.
