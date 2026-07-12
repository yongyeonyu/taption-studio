# Current candidate proof — Taption 01.01.65 (197)

- Snapshot date: `2026-07-12`
- Canonical branch: `main`
- Connected/validated iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Installed app metadata: `01.01.65 (197)`
- Release note: `docs/release_notes/RELEASE_v01.01.65.md`
- This file is completed evidence, not a live action queue.

## Build and current release surface

- version validation PASS.
- generic Taption build PASS; generic `Taption Tests` build-for-testing PASS.
- current public-iPad screenshot XCUITest `1/1` PASS.
- Six public surfaces—editor, project browser, subtitle text/background style,
  Settings and Help—were visually inspected as `2732x2048` PNGs under
  `docs/handoff/screenshots/app_store_submission_v01.01.65/`.
- The local App Store packet passes text/copy/screenshot presence and dimensions.
  This does not prove App Store Connect entry or approval.

## Retained connected-device behavior

- full validation: assertions `25/25`, failures 0, screenshots 7, duplicate
  evidence 0, paired SRT loaded.
- multiclip validation: clip `<<`/`>>` navigation PASS with visual snapshot;
  workflow failures 0.
- selected real-touch XCUITest: cut-boundary drag/add plus project video
  load/playhead `2/2` PASS.
- multitouch pinch XCUITest PASS; two-or-more-touch rows 5, keyboard hide 0.
- deterministic two-finger slice replay PASS with request, mode, visual, drag
  summary and model commit. It is not manual same-direction finger proof.
- Auto Caption preparation progress was visible and monotonic
  `22% -> 24% -> 28%`; physical XCUITest PASS.
- managed storage reclaim measured approximately `18.1GiB -> 0.58GiB` while
  retaining the selected Whisper model.
- production saved-project browser row/open XCUITest PASS. Real PhotoKit-backed
  reopen on build 195 measured row touch/shell/first paint/open/player ready at
  `28/35/278/441ms` with a playable video.
- clip-strip leading-trim edge auto-scroll policy/state/clock tests `50/50` and
  on-device integration replay `1/1` PASS; ghost/model commit both applied 210
  frames.
- internal STT2 surface XCUITest `1/1` PASS; public/default exposure remains
  fail-closed.
- iPhone 14 Pro File, portrait cursor/keyboard navigation and landscape popup
  routes passed `1/1` each, with policy suites `3/3`, `40/40`, `52/52`.

## Performance and export

- dense 320-subtitle paired proof: frame drops `0/0`, display 120Hz, seven cache
  ratios non-regressing, main-hop allocations/tick 0, CPU p95
  `100.1% -> 98.9%`.
- subtitle-only VFR export: `1.789s`, duration delta `0.0007s`, maximum cue error
  `3.333ms`, `3597 -> 4` frames.
- burned export: `24.118s`, duration delta `0.0007s`; full decode, visual and
  Photos save PASS. QuickTime and AVFoundation accepted both outputs.
- five iPad launches: mean `0.827s`, median `0.806s`, range `0.804–0.902s`.
- 4K AV1 -> HEVC cold/warm: `13.104/13.087s`, peak RSS `507.0/509.3MB`.
- large HEVC cold/warm playback peak RSS `400.6/400.6MB`.
- 4K AV1 cancellation peak RSS `476.9MB`, temp files after cancel 0; thermal
  state nominal in all AV1 runs.
- real global-canvas scrub, five measured iterations: frame-rate mean
  `47.73fps`, hitch-ratio mean `6.80ms/s`, duration mean `2.208s`; six app-log
  intervals including warm-up were paired.
- optional re-analysis gates pass at mean `>=45fps` and `<=10ms/s`.
- production pinch scale threshold `2.0% -> 0.5%` retained all non-scale guards;
  first preview improved `186.23ms -> 40.55ms`, first-move-to-lock
  `158.78ms -> 10.45ms`.

## Automation and optimization integration

- KPD Appendix A/B commits `a1698a497` and `af682e397` are ancestors of main.
- Their disposition is recorded in
  `docs/validation_evidence/kpd_optimize_appendix_audit_20260712.md`.
- full simulator XCUITest automation resolves exact destination ID/name/OS,
  builds once, installs before named `photos`/`microphone` grants, and uses
  `test-without-building`.
- focused automation integration tests `29/29` PASS and generic iOS build PASS.
- active release snapshot audit tests `5/5` PASS; current Xcode/source/docs and
  next-install contract pass `18/18` checks.
- `swift-snapshot-testing`, SwiftMonkey, speculative export concurrency and the
  subtitle editor `List` prototype were not promoted; first-party visual gates,
  deterministic input paths and measured production behavior remain the
  accepted routes.

## Proof boundaries

- build/install success, runtime behavior, XCUITest input, physical finger
  input, visual/tactile judgment and account/release state are distinct.
- runner failure is not a product failure.
- deterministic replay is not a manual physical-touch substitute.
- current remaining gates live only in
  `docs/planning_queue/ACTION_ITEMS.md`.
