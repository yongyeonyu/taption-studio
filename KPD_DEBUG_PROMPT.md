# KPD timeline debugging execution prompt

Work directly in `/Users/u_mo_c/Documents/taption`.

## Objective

Diagnose and fix the remaining physical-iPad timeline defects without weakening
Taption's absolute contract:

- During drag, scrub, pinch, trim and playback, video preview, ruler, waveform,
  clip blocks and arrows, subtitle blocks and text, active editor, selection
  and highlight must present one exact project frame before touch release.
- The complete playhead stays fixed at the shared center X.
- Synchronous input work must remain within 4.167 ms. On the 120 Hz reference
  iPad, input-to-visible presentation p95 must remain within 8.333 ms.
- Do not trade missing, blank, stale or release-only UI for a faster metric.
- Keep model commit, visible presentation and decoder completion as separate
  measurements.

Read `AGENTS.md`, then only the current
`docs/planning_queue/ACTION_ITEMS.md` owner checklist, the
`TimelineRenderSurfaceOwner` section of
`docs/project_reference/CODEMAP.md`, and the relevant timeline proof section of
`docs/quality_validation/VALIDATION.md`. Start by recording worktree status,
HEAD, `origin/main`, `AppVersion.current` and the installed iPad version/build.
Preserve unrelated dirty work.

## Authoritative build 653 evidence

Representative physical project:

- `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4.fcpxml`
- 643 subtitles, 2 clips, 101557 project frames
- iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2, 120 Hz

Evidence:

- `ios/Reports/BetaDeviceTest/build653-howto-project-drag-benchmark-20260728-2113`
- `ios/Reports/BetaDeviceTest/build653-post-basic-log-20260728-214155/20260728-214155-ipad-build653-post-basic-latest.jsonl`
- `ios/Reports/BetaDeviceTest/build653-basic-with-media-20260728-2115`

Confirmed facts:

1. Five representative-project drag lanes passed. Request-wall p95 was
   0.49–1.69 ms and next-display p95 was 7.29–7.69 ms. Every lane committed the
   exact release frame immediately and retained-layer mismatch count was zero.
2. The 0% lane nevertheless reported `release_seek_completion_ms=5292.835`,
   four slow boundary samples and 19 raw display intervals over budget. Do not
   delay the already-correct immediate frame/model commit while fixing this
   terminal wait.
3. Playback advanced from project frame 50778 to committed/live frame 51042,
   kept all subtitle text, applied 16 retained subtitle transforms and reported
   zero layer mismatch. The gate still failed because
   `content_translation_acknowledged=false` and
   `calayer_presentation_acknowledged=false`.
4. In the representative session, `timeline_vector_surface_budget` had 9
   records and one failure: 4.3345 ms for 490 visible subtitle nodes.
   `timeline_gpu_waveform_budget` stayed below budget, with 0.1525 ms maximum.
5. The dense stress session is not product acceptance evidence. Its 30-minute
   staged media conflicted with a 12-second launch override and materialized
   1999 rows. First repair that fixture before interpreting its 113/117 vector
   failures.
6. Five physical XCUITests executed and failed, but their logs show stale or
   missing preconditions: terminal playback time, a missing software keyboard,
   edit-mode control mismatch, a stale pinch identifier and a clip-handle hit
   point of `{-1, -1}`. Do not label these as five product failures without
   rerunning corrected probes.

The discarded root `debug.md` and `디버깅1.md` through `디버깅9.md` were
superseded working drafts. Do not recreate or treat them as evidence.

## Ordered work

### 1. Make presentation proof truthful and cheap

- Trace one generation-stamped `TimelinePresentationPacket` through video,
  ruler, waveform, clip, subtitle, editor, selection and highlight surfaces.
- Add sampled transition/failure diagnostics, not per-frame production log
  flooding. Include input frame, presented frame, generation, surface identity,
  offset/scale, presentation acknowledgement and elapsed time.
- Update the playback gate only when the retained CALayer route visibly
  acknowledges the packet. Do not convert a model-state match into visual proof.
- Keep diagnostic overhead inside the 4.167 ms synchronous budget and report it
  independently from render work.

### 2. Resolve the Metal presentation contract before tuning elsewhere

Current `TimelineWaveformGPUScene.swift` sets
`metalLayer.presentsWithTransaction = true` and later calls
`commandBuffer.present(drawable)`. Apple documents that transaction-synchronized
presentation must not schedule presentation through the command buffer:

`https://developer.apple.com/documentation/quartzcore/cametallayer/presentswithtransaction`

- First run a physical representative-project A/B probe with the waveform scene
  enabled and disabled.
- Then choose one internally consistent presentation mode. If transaction
  synchronization remains enabled, follow the documented scheduling sequence;
  if it is disabled, prove the retained waveform still shares the same packet
  and visible frame as every Core Animation surface.
- Acquire a drawable only after all other fallible setup succeeds, and ensure no
  post-acquisition early return can strand it.
- Do not add a main-thread wait to the input hot path unless the physical timing
  proves it remains inside budget.

### 3. Isolate the vector-surface spike

- Reproduce the 4.3345 ms, 490-node representative-project sample separately
  from the inconsistent dense stress lane.
- Measure visible-range lookup, geometry projection, node mutation and
  CATransaction commit as separate phases for subtitle and clip roles.
- Keep the document-prepared start-frame order and binary visible-range lookup.
  Update only visible retained nodes and fixed-size text/arrow children.
- Acceptance is zero `timeline_vector_surface_budget` failures across repeated
  0/50/100% passes in both directions, with exact frame/highlight/text truth.

### 4. Remove the 0% release terminal wait

- Trace why the exact release frame commits immediately while
  `release_seek_completion_ms` waits 5292.835 ms.
- Distinguish terminal-request coalescing, decoder completion, stale completion
  suppression and test-harness waiting.
- Preserve an exact preview request during the gesture. On release, keep the UI
  and model truth immediate and measure decoder settle separately.
- Acceptance is immediate exact commit plus decoder settle below 100 ms without
  blanking or reverting any surface.

### 5. Repair the physical test harness

- Use the actual current playhead identifier `widget.playhead.time_frame`.
- Rewind or choose a nonterminal frame before checking playback advancement.
- Branch on the actual normal/edit-mode control set instead of always requiring
  `button.trackpad.special.next`.
- Establish and prove a visible software keyboard before testing the hide
  action.
- Validate orientation, frame and hittability before dragging the leading clip
  handle; fail as a harness precondition instead of sending `{-1, -1}`.
- Make the dense fixture duration internally consistent before using it for
  performance acceptance.

Rerun the same five parenthesized selectors from the build 653 report and prove
their executed counts from the xcresult. Physical multi-touch, external keyboard
feel and visible screen behavior remain manual owner gates.

## Focused code owners and tests

Primary owners:

- `ios/Taption/UX/Release/TimelineLiveSurfacePresentationPolicy.swift`
- `ios/Taption/UX/Release/TimelineScenePresentation.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/TimelineTrackHostView.swift`
- `ios/Taption/UI/Release/TimelineWaveformGPUScene.swift`
- `ios/Taption/UX/Release/TimelineSegmentSurfacePlan.swift`
- `ios/TaptionUITests/TaptionUITests.swift`

Start with focused tests in:

- `ios/TaptionTests/UX/TimelineRenderSpineTests.swift`
- `ios/TaptionTests/UX/TimelineSegmentSurfacePlanTests.swift`
- `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`

Run the smallest proof for each change, then a generic iOS build. Physical build,
install/readback, automated physical test and observed screen behavior are
separate facts. Put generated logs and reports under `ios/Reports/`; do not add
them to development documents.

## Completion report

Report:

1. root cause distinguished from competing hypotheses;
2. exact files changed and focused test counts;
3. generic build result;
4. installed iPad version/build readback;
5. representative-project request-wall, next-display, vector, waveform and
   decoder metrics;
6. visible frame/text/highlight/playhead proof;
7. remaining manual gates.

Do not move the engine, rewrite the rendering architecture, modify speech
recognition or broaden UI behavior in this task. Do not commit, push or upload
unless the owner explicitly requests it.
