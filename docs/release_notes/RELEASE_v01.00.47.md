# RELEASE v01.00.47

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_47
Base branch: `main`
Immediately previous release: `v01.00.46`
Release app version: `01.00.47`
Document version: `01.00.47-ios`
App build number: `103`

## Summary

v01.00.47 closes the current STT, model lifecycle, waveform/VAD, touch-proof
preflight, paid-public-release surface, and high-tier final assembly proof
batch. The release keeps public Recognition on the single-model path while
recording connected-iPad evidence for Small/Large persistence, Large background
Recognition behavior, and hidden/internal high-tier STT1+STT2+VAD final assembly.

## Changes

- Restores model install state from complete local model folders and avoids
  repeated downloads for verified Small/Large local caches.
- Keeps Medium runtime download fail-closed until Taption-controlled manifest,
  checksum, byte-count, and connected-iPad post-relaunch proof exist.
- Moves model checksum refresh and waveform/VAD preparation work off the hot UI
  path where possible, and adds proof fields for shared clip-audio cache reuse.
- Shows Auto Caption progress without shifting the bottom menu label layout, and
  keeps download and recognition progress visually separated.
- Preserves video info popup focus behavior and keeps paid-upfront/no-ad public
  release source surfaces audited.
- Adds touch/L-handle XCUITest Automation Mode preflight so host automation
  failures are not misreported as UI behavior failures.
- Adds hidden/internal RNNoise and external-AI review gates without exposing
  those features in the public release surface.
- Implements high-tier final assembly policy
  `stt1_protected_stt2_vad_aligned_patch` and records connected-iPad proof while
  keeping the path hidden/internal pending owner enablement and Large prepare
  latency work.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.47`.
- Python audit/unit suites passed for STT release matrix, Medium enablement,
  future-device readiness, RNNoise release/source gates, first-release gating,
  external-AI policy, paid public release source surface, app support-page
  artifact, device-surface scope, NLE completion audit, device timeline analyzer,
  beta analyzer, changed-feature runner, and Whisper progressive proof analyzer.
- High-tier final assembly connected-iPad analyzer passed:
  `ios/Reports/WhisperProgressiveProof/high-tier-final-assembly-stage-proof-20260702T200300Z/`.
  The proof recorded failures `[]`, final assembly `complete`, STT2 selected
  source ratio `0.84`, VAD alignment error `0.0s`, edit p95 `0.842ms`,
  playback/scrub `measured_ok`, and thermal max `nominal`.
- Medium enablement audit remains intentionally blocked with
  `medium_runtime_download_supported=false` because connected-iPad
  manifest-accepted Medium proof and post-relaunch Small/Medium/Large proof are
  not yet present.
- App Store local source-surface audits pass. Public rendered marketing/support
  URL proof remains blocked by the current Notion not-found/permission page, so
  this release is suitable for internal/TestFlight validation rather than final
  App Store submission until the support URL is published or replaced.
- Connected-iPad touch/L-handle coordinate proof remains blocked before test body
  while host Automation Mode reports disabled. The new preflight records that as
  `host_automation_mode_disabled` instead of behavior failure.
- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.47-103.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.47-103/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `42f7c7d4-e3e6-4e33-9198-ae84c01c25b0`.

## Next Owner

Before public/default high-tier ensemble exposure, reduce the cold Large prepare
cost or make it explicit in a queued UI. Before App Store submission, publish a
renderable Help/Support URL and recapture the browser proof.
