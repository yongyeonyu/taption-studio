# Cut analysis level contract

## Product meaning

Cut Analysis exposes one cumulative `-10...+10` level. The level controls both
the minimum visual discontinuity that may be accepted and the amount of work
the detector may perform:

- `-10` is the fastest and accepts only the most obvious edits.
- `0` accepts a same-view edit where a person disappears without a continuous
  exit trajectory.
- `+10` is the slowest and accepts the smallest discontinuous motion jump,
  including a sudden face-orientation change, and cross-dissolves.

Increasing the level adds evidence and detection families. It must not weaken,
move or remove a boundary accepted at a lower level. Higher sensitivity must
not be implemented by lowering one global threshold until ordinary motion is
promoted to a cut.

The `-10...+10` scale is the engine's semantic taxonomy. The app exposes only
the product ladder below, a Pareto-selected subset of engine levels.

## Product ladder

Accuracy means the exact boundary frame (tolerance 0): the first source frame
after a hard or jump edit, or the generated midpoint of a dissolve. Lower steps
are faster; higher steps find more true boundaries and also report more
candidates on distractors such as camera shake, exposure flashes and burned-in
caption changes.

| Display step | Engine level | Role |
|---:|---:|---|
| -1 | -8 | Fastest; highest precision |
| 0 | -3 | Default; every boundary the former default (raw `0`) found |
| +1 | +5 | Adds visible jump cuts |
| +2 | +6 | Adds shorter jump cuts |
| +3 | +8 | Adds subtle subject/face jumps |
| +4 | +9 | Most sensitive retained step |

Selection rules for the ladder, applied to the cut-analysis benchmark
(constructed exact-truth media plus labelled real footage):

- a step is retained only when it adds exact-frame true boundaries over every
  cheaper or equal-cost step; equal-recall levels keep only the cheapest, most
  precise one;
- a level whose extra time buys no measurable accuracy is not exposed; `+10`
  is not a product step;
- adjacent steps are cumulative: a higher step keeps every boundary of a lower
  step at the same frame, and its measured time is never lower.

The ladder is `ClipAnalysisSettingsStore.rawLevels`.

Engine levels stay valid API inputs. A stored legacy raw level is mapped to the
nearest product step by sensitivity before analysis.

## Primary boundary evidence

The primary hard/jump-cut signal is a temporal discontinuity in dense optical
flow measured on stable image edges. Magnitude alone is not a cut signal:

- large camera, subject or parallax motion is not a boundary while the edge
  flow remains temporally coherent;
- a small displacement may be a boundary when edge-supported flow across the
  whole frame departs from its established trajectory at the same transition;
- the detector therefore measures the spatial coverage and temporal isolation
  of the flow break, not merely pixel difference or flow-vector length;
- color, histogram, structure, face and semantic evidence may verify or reject
  a flow candidate, but may not override a well-explained continuous flow and
  independently create a hard/jump boundary.

Cross-dissolves remain an interval decision: distributed edge-trajectory loss
and replacement across multiple frames resolves to one midpoint instead of a
series of hard boundaries.

The gradual-transition detector is enabled only at engine `+10`, which the
product ladder does not expose, so the app does not detect cross-dissolves.

## Level ladder

| Level | Minimum newly accepted edit |
|---:|---|
| -10 | Globally different scene, lighting and composition |
| -9 | Different scene with similar mean brightness |
| -8 | Different scene with a similar global color distribution |
| -7 | Similar outdoor environment at a different location |
| -6 | Different mountain or landscape with matched color grading |
| -5 | Same location with a large camera-angle change |
| -4 | Same location with a medium camera-angle change |
| -3 | Same location with a small angle or framing change |
| -2 | Abrupt zoom, crop or reframing edit |
| -1 | Stable background with a large foreground subject removed |
| 0 | Same view with one person removed instantly |
| +1 | Subject position or scale changes instantly |
| +2 | A smaller person or object disappears instantly |
| +3 | Body, hand or posture motion jumps across an edit |
| +4 | Head position or scale jumps across an edit |
| +5 | A visible interval is removed from one continuous take |
| +6 | A shorter interval is removed from continuous motion |
| +7 | A very short jump cut retains nearly the same composition |
| +8 | Gaze, mouth or expression motion jumps |
| +9 | A one-frame-scale pose or motion trajectory breaks |
| +10 | A minute face-orientation jump or a cross-dissolve |

Continuous camera motion, camera shake, autofocus, an exposure flash that
returns to its prior state, a person walking out of frame and a naturally
continuous face turn are not cut boundaries at any level.

## Frame truth

- A hard or jump cut resolves to the first source frame after the edit.
- A dissolve is detected as a transition range and resolves to its exact
  generated midpoint for clip splitting.
- Source FPS and presentation timestamps remain authoritative. VFR input must
  be normalized through existing FINALiER frame-time policy before a project
  mutation is applied.
- Audio may be supporting evidence but cannot be required for visual cut
  detection and cannot move a visually resolved boundary.

## Cumulative correctness gate

The canonical level-ladder fixture contains three boundaries whose minimum
accepted level is each integer from `-10` through `+10`, for 63 total true
boundaries. For selected level `L`, the expected count is
`3 * (L + 11)`:

- `-10`: 3 of 63;
- `0`: 33 of 63;
- `+9`: 60 of 63;
- `+10`: 63 of 63.

Each level must match its exact expected set at the authored source frame, report no
additional boundary and contain the complete result of every lower level.
`+10` requires 63/63 matched boundaries and zero additional boundaries.

The fixture is synthetic correctness evidence, not representative physical
device or long-video performance evidence.

Reference gate. A candidate engine is gated on a fresh encode of the
deterministic level-ladder generator by
`ios/Scripts/evaluate_cut_analysis_level_ladder.py --reference-results`:

- every level is exact and reports zero additional boundaries;
- every boundary the reference results matched at a level is still matched at
  that level (no lost or moved reference boundary);
- the ladder stays cumulative;
- cold timing follows `work_monotonic_all_levels_wall_time_product_pairs_v2`:
  every adjacent engine level is work-monotonic on the counters the lab
  records (Vision request count and decoded frames), and the top level does
  strictly more work than the bottom level; a pair with identical counters is
  recorded as `equal_work` and its wall time is not compared. Median cold wall
  time may not drop by more than the jitter band between consecutive product
  ladder levels (`-8`, `-3`, `+5`, `+6`, `+8`, `+9`), again except for a pair
  recorded as `equal_work`. Missing or repetition-inconsistent counters fail
  the gate;
- a negative control, the same fixture analysed with a deliberately corrupted
  profile, must fail the same gate; otherwise the gate fails.

Levels that do identical work are not distinguishable by wall time, so wall
time is compared only between product ladder levels that do different work.
Adjacent-level and `-10`/`+10` endpoint wall-time checks are diagnostics only.

Precision, recall and F1 are reported per level and as macro averages over the
21 levels. They are derived from the same matched, missed and extra counts that
already drive this gate, so a level satisfies those three conditions exactly
when it matches its expected set with no additional boundary. They are named
conditions, not a new threshold, and they do not relax the gate above: run
consistency remains a separate requirement, so a level whose detection varies
across repetitions still fails even though its scores read `1.0000`.

## Speed contract

Work and measured runtime never decrease from `-10` toward `+10`; levels that
share the same evidence may share the same cost. The implementation must not
insert sleeps, busy work or other artificial delay to shape the curve, and
no cost source may exist that changes no decision. Levels `-10...-2` share one
edge-only prefilter (nomination score at least `0.60`); `-1` and above keep
the linear schedule, so nominations stay nested.

A seal measurement uses cold runs of the same fixture, executable and
otherwise-idle host:

- work never decreases between adjacent levels, and wall time is compared only
  between product ladder levels that do different work (the reference gate
  above); five percent is the allowed measurement-jitter band;
- decode, feature extraction, candidate analysis, verification and total time
  are reported separately;
- shared-cache tuning and cold end-to-end results are never averaged together;
- product-ladder timing claims come from the physical iPad run of the same
  revision; Mac timing on a shared host is ranking evidence only.

Absolute iPad performance, peak memory and thermal behavior require a separate
same-revision physical-device run.

## Library boundary

`TaptionCutAnalysisKit` owns frame features, level profiles, candidate
detection, verification, cancellation and resource policy. It returns an
immutable analysis result and never mutates a FINALiER project, timeline, clip,
undo stack or UI state. The native command-line lab and FINALiER app use the
same library implementation.

The public API and this level meaning may be sealed as an XCFramework only
after the 63-boundary gate, focused package tests and public binary-consumer
check pass. Internal algorithms may improve without changing these observable
semantics.
