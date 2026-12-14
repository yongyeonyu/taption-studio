# Taption performance benchmark contract

## Contents

- Preconditions and functional gate
- Timing and resource boundaries
- A/B and evidence discipline
- Invalid conclusions

This reference defines how a performance candidate is measured and accepted.
It does not preserve completed run narratives, old build numbers, commit
hashes, winning implementations or failed experiments. Generated run artifacts
belong under `ios/Reports/`; Git preserves removed prose history.

## Preconditions

- Record the exact source SHA, app version/build, device model, OS version,
  display refresh rate and session start time.
- Use the representative long-video saved project selected by the owner. Do
  not substitute synthetic subtitles, missing media or a short generated clip.
- Compare baseline and candidate on the same source project, device, OS,
  display state and measurement route.
- Build, install/readback, focused tests, runtime metrics and visible physical
  behavior are separate proof surfaces.
- A candidate is ineligible for performance acceptance until the relevant
  correctness gate passes.

## Functional gate

For timeline work, every measured input frame must preserve the absolute
interaction contract in the parent `SKILL.md`:

- the complete playhead remains fixed at one center X;
- video, ruler, waveform, clips, subtitle blocks and text, active editor,
  selection and highlights present one exact project frame;
- playback and drag remain live;
- pinch reprojects retained vector surfaces without stretching text or chrome;
- trim previews remain visible until one durable release commit;
- subtitle text, clip borders and cut-delete controls do not disappear.

A faster route that violates any item above is a functional failure and is not
a benchmark result.

## Timing boundaries

Measure these boundaries independently:

1. input callback to synchronous model/frame commit;
2. input to next visible presentation;
3. preview seek request to first matching player frame;
4. release commit to final decoder settle;
5. project-open request to shell, media-ready, first interaction-ready and
   waveform-ready milestones.

Do not hide decoder, accessibility snapshot, media preparation or persistence
cost inside another boundary.

The current targets are:

- synchronous per-input work: `4.167 ms` at the 240 Hz work budget;
- visible presentation: `8.333 ms` on a 120 Hz display;
- release decoder settle: the current gate recorded in
  `docs/quality_validation/VALIDATION.md`.

Report p50, p95, maximum, invocation count, timeouts and raw display-link stalls.
One p95 number never proves full-surface synchronization or zero dropped frames.

## Resource and lifecycle metrics

For each run, correlate timing with:

- CPU and peak RSS;
- thermal state and memory-pressure events;
- cache provenance and reuse/decode counts;
- player-ready and waveform-visible milestones;
- cancellation, project close/switch and app-exit behavior;
- output or model correctness appropriate to the edited feature.

Memory and CPU may be used aggressively for responsiveness, but a result fails
if it violates memory-pressure handling, thermal safety, task expiration or data
integrity.

## A/B discipline

- Run baseline and candidate from exact recorded revisions.
- Keep feature flags explicit and stable. If both arms run in one cycle, record
  which launch belongs to each arm.
- Warm and cold runs must be labeled; do not average them together.
- Repeat direction-sensitive lanes in both directions and at early, middle and
  late project positions.
- Treat missing fields, zero executed tests, runner bootstrap failures and
  interrupted build-lock output as inconclusive harness evidence.
- Compare regressions with a same-revision baseline, not a remembered standing
  failure count.

## Evidence

Store generated artifacts under one run directory in `ios/Reports/`:

- machine-readable run summary;
- raw runtime log;
- same-run xcresult when tests are involved;
- install and device-version readback when app code changed;
- screenshots or a screen recording for visible behavior;
- fixture identity and relevant flag values.

## Invalid conclusions

- A build does not prove runtime performance.
- Simulator timing does not prove physical touch or codec behavior.
- App-internal state does not prove that the screen moved.
- A static screenshot does not prove motion.
- Accessibility lookup time is not app render time.
- Missing media or synthetic subtitles do not exercise the representative
  editor path.
- A faster release-only update is not an optimization.

## Maintenance

Update this reference only when the benchmark method or acceptance contract
changes. New measurements and generated proof go to `ios/Reports/`, not here.
