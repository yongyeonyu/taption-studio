# Physical-device verification

This file owns only source-complete or verification-only physical-device gates
moved from `temp.md`. An unchecked item is not a product failure and does not
become PASS from source tests, a generic build, upload, processing or a static
screenshot alone.

## Admission and evidence rules

- Admit one exact app version, build and embedded source SHA for each cycle.
- Record these evidence classes separately: TestFlight-client visibility;
  installation plus version/build/embedded-SHA readback; launch; current-session
  app log; console log; direct visible touch/render behavior; export/performance;
  and iPad versus iPhone results.
- XCUITest was canceled by the owner. Do not run it without renewed approval.
- After a device failure, do not edit source, bump the version, rebuild or upload
  until the failure is reproduced and classified on the same candidate.
- A missing fixture, locked or disconnected device, unavailable translation
  runtime or owner-only interaction is an unmet precondition, not a product
  verdict.
- `TF8M4Q2K7P` remains in `temp.md` because its HEVC-alpha source issue is not
  closed. Its later physical closeout must reuse the export matrix below.

## Candidate 168 and PV-007

- [ ] `IP9D4M2Q7T`, `RS8P7V2K4M`, `CR9L4Q2K7M`, `CT9M4Q2K7P`,
  `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P` Validate exact candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`, version `00.01.67`, build
  `168`. Archive, signed IPA identity, upload, App Store Connect `VALID`
  processing and Internal-group association are already complete and must not
  be repeated for this gate.

  - TestFlight visibility: record whether build 168 appears in the TestFlight
    client on each target device.
  - Install/readback: install that binary and independently read back bundle ID,
    version, build and full embedded SHA.
  - Launch: record a separate successful or failed app launch result.
  - Logs: capture the current-session app log and console log separately and
    bind both to the installed identity.
  - Direct touch/render: run the PV-007 Clip Edit flow with real media. Verify
    thumbnail swiping from both thumbnail and subtitle areas, immediate and
    stable thumbnails, the moving-state red border only after promotion, clip
    cells directly below playback, the first owned subtitle under each clip,
    reorder/reset/confirm behavior, and the forced Top playback-widget position
    restoring the stored position on exit. Record p50/p95/max/count separately
    for the 240 Hz input and 120 Hz presentation budgets.
  - Device comparison: record 12.9-inch iPad Pro and compact-width iPhone results
    independently. The iPad cycle does not close the iPhone or owner-finger gate.

## Clip Edit NLE project-cache and 240 Hz matrix

- [ ] `CN8L4E2Q7V` Validate the first explicitly admitted candidate containing
  the source-complete Clip Edit projection-cache pipeline. Build `00.01.69
  (170)`, source `0b0f080d107ef38d17fa625a9170dbc3bdddf457`, remains the
  pre-fix iPad baseline: its bound session contained `234` video clips and `505`
  subtitles, with repeated composition work of about `415-864 ms` and one
  player-ready interval near `1.3 s`. It is not post-fix device proof.

  - TestFlight visibility: record the admitted build's client visibility on the
    12.9-inch iPad Pro and compact-width iPhone separately.
  - Install/readback: independently record bundle ID, version, build and full
    embedded source SHA on each device; do not infer installation from upload or
    TestFlight visibility.
  - Launch: record one clean launch on each installed identity as its own gate.
  - Cache artifact: run combined Auto Caption through final Cut Analysis, save
    the project, and prove the manifest plus gzip payload exist under that
    project's managed `.assets/` directory. Reopen the saved project and bind
    `nle_clip_edit_projection_cache_saved`, `hydrated` and `consumed` events to a
    validated project-asset hit; a stale/corrupt asset must log a canonical
    rebuild without damaging FCPXML/SRT.
  - Current-session logs: capture app JSONL and console logs separately. During
    sustained dragging require `nle_clip_edit_input_latency` and
    `nle_clip_edit_presentation_latency` p50/p95/max/count, input p95 and max at
    or below `4.167 ms`, presentation p95 and max at or below the device's
    visible-frame budget, zero timeline/composition rebuilds inside pointer
    callbacks, and no more than one player rebuild after each settled lift.
  - Direct touch/frame truth: on the representative iPad project and a compact
    iPhone project, verify select-to-playhead, continuous middle-to-last and
    last-to-middle-to-last moves, subtitle/waveform materialization on lift,
    reset, cancel, confirm, Undo and save/reopen. For a caption crossing a
    deleted clip, verify exact clip-boundary splitting, deletion of the owned
    piece and frame-exact retained pieces on both sides.
  - Device comparison: report iPad and iPhone cache hit, drag metrics, touch
    behavior, frame results, memory and thermal state independently. Simulator
    and generic-build PASS do not close either physical lane.

  Source/Simulator admission is complete: TaptionCoreEngine Clip Edit tests are
  `12/12` PASS and the full package is `205/205` PASS; hosted Simulator tests are
  `44/44` PASS at
  `ios/Reports/CN8L4E2Q7V-simulator/focused-tests-r6.xcresult`, including
  `300` clips / `1,000` subtitles with input p95/max `0.147/0.167 ms` and
  display-work p95/max `0.186/0.205 ms`; generic iOS build-for-testing is PASS.
  Direct Simulator launch of `com.taption.studio` also succeeded, with settled
  render and console evidence under `ios/Reports/CN8L4E2Q7V-simulator/`. These
  facts admit, but do not replace, the post-fix physical matrix above.

  Partial post-fix iPad admission is complete for `00.01.70 (171)`, source
  `b4ca3004422529290bfe7959cc32843cf2bb41dc`, on the 12.9-inch iPad Pro
  (6th generation), iPadOS `26.6 (23G71)`. The serialized Release build and
  development signature pass; install, independent bundle/version/build
  readback, launch and running PID `20488` pass. The current app session
  `EE73A7B1-8F39-49EA-88B6-91420A36EC64` is captured under
  `handoff/00.01.70-171-20260825T165853Z/`. Automatic project restoration
  emitted one frame-sync failure with an open seek-settle window at
  `2026-08-25T17:12:08.768Z`, recovered to `pass` about `0.4 s` later and
  remained aligned in the later sample. Console capture, post-fix cache
  creation/hydration, owner-finger Clip Edit behavior, sustained drag metrics,
  frame-truth and every compact-iPhone result remain unproved, so this item
  stays open. XCUITest was not run.

## Fixed-build project recovery

- [ ] `AV8I4Q2K7M` Install and read back a candidate containing the completed
  missing-media recovery fix; build 166 proves only the old failure. On iPhone,
  reopen the reported AV1-origin project, recover a uniquely matching readable
  source from its authorized companion folder, verify ambiguous or missing
  matches fail closed, confirm playback and touch behavior, and capture the
  fixed-build runtime log. Keep TestFlight visibility, install/readback, launch,
  log and direct AV1 playback observations separate.

  Source admission proof already recorded in `temp.md` before this move was
  `16/16` focused recovery tests, `39/39` AV1 route/integration tests and a
  generic iOS build-for-testing PASS.

## Auto Caption physical matrix

- [ ] `BA8K4M2Q7W`, `VAD18MID50`, `VAD18DLMID`, `AC18LOGBUG`,
  `AC18POWER0`, `AC18CUTZER` Run one admitted-candidate Auto Caption matrix on
  physical iPad and compact iPhone.

  Current partial evidence for `CN8L4E2Q7V`: on iPad Pro 12.9-inch (6th
  generation), installed `00.01.69 (170)` from source
  `0b0f080d107ef38d17fa625a9170dbc3bdddf457`, the owner observed one combined
  Auto Caption run finish normally. The bound app log at
  `ios/Reports/CN8L4E2Q7V-20260825T150628Z/20260826-000628-CN8L4E2Q7V-ipad170-latest.jsonl`
  records run `3EFE4404-3CD2-4D6A-94D1-2864DF978628`: VAD `ok` in `1,070 ms`,
  Auto Caption `ok` in `227,813 ms` with `59` subtitles and both STT stages
  complete, Cut Analysis `ok` in `172,004 ms`, and terminal status `ok` with
  `3` completed / `0` failed stages. This closes only that one charging-iPad
  app-log/owner-observation lane; there is no bound console log, compact-iPhone
  result or remaining power/VAD/language/restart matrix proof.

  - Power: prove STT2 Cross-validation starts on battery without a battery
    prompt, while standalone, combined and automatic Cut Analysis refuse on
    unplugged/unknown power without creating a job or changing stored precision,
    existing progress or cut boundaries; connect the charger and prove start.
  - VAD: with a real gap, verify the shared boundary, persistence and DL-first
    or canonical integer-frame midpoint provenance.
  - Language/restart: run the 8-second English `Welcome to Taption` fixture with
    Automatic and English first in device Languages, then explicit Korean;
    stop and immediately restart, and prove the last cue never exceeds media end.
  - Logs and results: bind current app/console logs to installed identity and
    record iPad and iPhone outcomes separately.

## Editor and runtime physical matrix

- [ ] `LOG6P4N8Q2`, `LE9K4M2Q7V`, `ST18RIPBLK`, `ST18BOUND0`,
  `CR8M4Q2K7N`, `MV19K2Q7R4`, `CA9R2M7K4Q`, `SE8M3Q7K2R` On one admitted
  physical-iPad candidate with representative media, record install/readback,
  launch, current app/console logs and direct touch/render evidence separately.

  - Reproduce the named clip cut, dissolve, subtitle ripple/duration, black-tail,
    move reversal, Special-button movement, playhead/highlight, chapter/time
    popup, fullscreen seek and original-source fullscreen flows. Require exact
    projected/canonical frames and synchronized visible surfaces.
  - Re-run pinch, scrub, selection, timing edit, text edit, Undo and host
    recreation for the repaired viewport-box, shared-clock/seek-settle and
    mounted-consumer paths. Require zero genuine Contract 15, frame-sync or
    mounted-consumer failures in the bound logs.
  - For the 3840x2160 59.94 fps subtitle fixture, verify equal-delta following-
    subtitle movement, selected-only duration change, backward-crossing
    rejection, same-callback publication, save/reopen, one Undo and zero-valued
    waveform samples throughout the generated black tail.
  - In Clip Edit, verify `middle -> last` and `last -> middle -> last`, then
    confirm/cancel, clip/caption/waveform/Undo/save truth and sustained drag
    performance. Record p50/p95/max/count, peak memory and thermal state.
  - Drag both visible clip-boundary arrows and prove frame-exact live trim with
    one release commit; keep the transition handle a separate action.
  - Verify the subtitle-style footer exports exactly transparent subtitle-only
    MOV and subtitle-plus-video output, including dismissal, save/apply,
    localized status, progress, cancellation, error behavior and final files.

  The repaired retained-timeline, context-equatability and source-contract lane
  was `165/165` PASS before this move; that source result is not device proof.

## Source-frozen TP8 and current-tree render pass

- [ ] `SF8K4M2Q7P`, `SD8K4M2Q7P`, `AD8K4M2Q7P`, `IS8K4M2Q7P`,
  `PR8K4M2Q7P`, `CT8K4M2Q7P`, `VB8K4M2Q7P`, `PO8K4M2Q7P`,
  `SP9G4M2Q7R`, `DV9G4M2Q7T`, `SL9T4M2Q7P`, `AF9T4M2Q7P`,
  `ZF9K4M2Q7P` Run one source-frozen UI pass on a freshly installed and read-
  back candidate, recording iPad and compact-iPhone results separately.

  - Project open: screen-record the first visible subtitle frame and prove it
    already matches the settled saved style without an oversized flash.
  - Factory reset: verify exact Subtitle Style, Auto Caption and Settings values,
    including background width `20`, reset versus My Defaults/existing project,
    highest-quality eligible STT1 selection, repeated fresh runs and model
    selection.
  - Prefix and transition: verify 150% prefix/body spacing across preview,
    fullscreen and both export routes; verify fixed transition-popup geometry,
    semantic colors, new hard-cut defaults and exact video/audio preview/export.
  - System/project controls: verify hardware and widget volume synchronization,
    stale-panel/route changes, Project Browser trailing Edit swipe, title/memo
    save/cancel/reopen and iPhone/iPad card layout.
  - Render/touch audit: compare equal top-rail visual gaps, body-only divider,
    one-step slider endpoint controls, pan-invariant subtitle arrows and
    zoom-invariant subtitle fills during a continuous `100% -> 0% -> 100%`
    pinch. Preserve exact hit targets and record screen evidence.

  TP8 source was frozen at `167e30c28`; its generic iOS build-for-testing,
  localization and JSON checks passed. The current-tree render audit was
  `189/189` PASS in
  `ios/Reports/QE9M4Q2K7P-source-complete-audit-r4.xcresult`. These records
  admit the physical pass but do not replace it.

## Encoded-video export and performance matrix

- [ ] `EN18HOT148`, `TE18ENGIN1`, `GH18ENCOPT`, `ENC7H3M9Q2`,
  `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` On the same admitted physical
  iPad and representative 4K fixture, run each matrix cell once rather than once
  per historical request.

  - Export repeated H.264, HEVC, HDR/10-bit and full-canvas HEVC-alpha outputs;
    bind each artifact to settings, source and installed identity.
  - Verify SDR BT.709, real HLG/PQ HDR, quality envelope, unchanged-audio packet
    passthrough, edited-audio AAC fallback without a cut click, duration,
    aspect/resolution, alpha metadata and transparent/opaque pixel behavior.
  - Record effective VideoToolbox encoder ID and hardware flag, Metal/direct-
    pool path, stage timings including writer backpressure, cancellation, total
    elapsed time, peak RSS and thermal state. Compare the exact fixture with the
    build-143 `551,936 ms` baseline and the build-148 heat report.
  - Force hardware unavailability once and prove the localized notice appears
    before any encode or output-file creation.
  - `TF8M4Q2K7P` may consume this matrix only after its unresolved alpha source
    work is fixed and a new candidate is explicitly admitted.
