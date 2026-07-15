# RELEASE v01.02.53

Release app version: `01.02.53`
Document version: `01.02.53-ios`
App build number: `285`

## Changes

- Moves installed Whisper model discovery and full-directory SHA-256 hydration off the main-actor editor launch path.
- Applies restored menu state and editor-ready prewarm on the main actor after background verification completes.
- Coalesces repeated launch hydration requests and rejects stale restore snapshots when model storage changes during the scan.
- Keeps synchronous hydration available for deterministic fixture and recognition preflight paths.

## Validation

- `git diff --check`, version validation, strict-concurrency compilation and
  generic Debug/Release builds PASS.
- Focused M5 simulator coverage is `10/10 PASS`: launch-hydration
  coalescing/stale-snapshot rejection, disk restore/version metadata, checksum
  mismatch repair, incomplete-model repair, recognition start and editor-ready
  prewarm gates.
- Connected-iPad install/launch/readback PASS at `01.02.53 (285)`. With the real
  598 MiB Large Multilingual model installed, the editor screen was logged
  `0.125 s` after `app_launched`; full SHA verification and asynchronous menu
  population completed at `0.687 s`, after the screen was already ready.
- Large-model recognition PASS: prewarm stayed UI-responsive, recognition
  started with a prewarm cache hit, and five live subtitles appeared `3.192 s`
  after recognition start and remained editable.
- A physical checksum-mismatch probe detected and repaired the installed Large
  model metadata (`mismatch=1`, `repaired=1`) and restored the canonical SHA.
- The 1,800-second / 1,000-subtitle / 300-clip latency matrix produced all
  `35/35` records at `120Hz`. The launch change introduced no D1 or scrub STEP1
  contract failure, but existing Tier-B frame-health OPEN findings remain and
  real-finger first-gesture proof is not claimed.
- `XCTApplicationLaunchMetric` did not execute because the iPad timed out while
  enabling UI automation mode. The historical `0.806 s` XCTest baseline is
  therefore not directly compared with this build.
- No TestFlight upload is claimed.
