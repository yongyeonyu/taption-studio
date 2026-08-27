# Cut-analysis v1.3 performance, memory and accuracy program

Current status (2026-08-27): sealed `TaptionCutAnalysisRuntime 1.2.0` remains
the v1.2 full-diagnostics-off-main baseline. The v1.3 long Cut tail is blocked
on corpus admission; private ignored evidence at
`ios/Reports/CO9P4M2Q7X-corpus` contains `60 / 60` unique samples (`48` tune,
`12` holdout). Independent A3 review currently retains `55` candidates: `7`
frame-accurate hard-cut proposals and `48` items requiring adjudication.
Independent B3 review retains `38` coarse candidates, all requiring
adjudication. Mechanical SHA/FPS/timebase matching confirms that A3 and B3
reviewed the same media, but B3 authored no exact boundary frame. The two lanes
therefore share `0` exact proposals; only A3 frame `12873` at `214.550 s` for
record `7f936757d803` falls inside its B3 coarse interval, which is not an exact
agreement. Twelve additional ambiguous A3 items overlap B3 coarse intervals and
can be grouped for review. Partial adjacent-frame owner adjudication is now
recorded; remaining candidate adjudication and corpus sealing stay open; see
`ios/Reports/CO9P4M2Q7X-corpus/AD8M4Q2K7P-independent-cross-review.md`.
Owner-free integrity validation is complete in
`ios/Reports/CO9P4M2Q7X-corpus/AR9M4Q2K7P-mechanical-validation-20260827.md`:
manifest/inventory/A3/B3/B4 identities and splits agree, all redaction-ledger
artifact hashes match and no private paths appear in the redacted ledgers. Its
then-current admission readback was `0` exact labels with `sealed = false`;
the partial owner admission below supersedes only that count. This remains a
mechanical-integrity PASS, not a corpus or accuracy seal.
Owner-free focused validation is also complete in
`ios/Reports/CO9P4M2Q7X-corpus/CO9P4M2Q7X-focused-validation-20260827.md`:
`TaptionCutAnalysisKit` is `115 / 115` PASS, the ladder build/evaluation scripts
are `22 / 22` and `30 / 30` PASS, and the two focused app suites are `35 / 35`
PASS with no XCUITest execution. Current aggregate app telemetry is covered,
but low-level reader/Vision/scratch metrics cannot be read from the immutable
sealed binary and the app may not switch to the newer source-package route
before owner adjudication and exact source-versus-runtime parity. These are
current-contract PASS facts, not a v1.3 accuracy or performance seal.
The first owner decision is isolated in
`ios/Reports/CO9P4M2Q7X-corpus/AR9M4Q2K7P-owner-exact-proposals-20260827.md`
and its adjacent-frame visual sheet: two independent visual readbacks classify
all seven A3 exact proposals as hard-cut approval candidates, including one
holdout truth row that must not guide tuning. B4's 20 proposed hard/gradual rows
were independently rechecked in `AR9M4Q2K7P-owner-b4-review-20260827.md`; the
result is `4` hard, `1` gradual, `11` no-transition and `4` ambiguous,
materially contradicting B4's automatic `9 / 11` proposal split. Nothing was
admitted at that review checkpoint. A subsequent PTS audit in
`AR9M4Q2K7P-b4-pts-correction-20260827.md` rejects B4's average-FPS frame
conversion for irregular-rate sources: three visually retained hard cuts map to
exact decoded first-new frames `2015`, `2015` and `1953`, while the retained
gradual range maps from the authored `2118...2121` to `2082...2085`. Every B4
admission must use the corrected per-source PTS mapping; no global frame offset
is valid. Grouping twelve overlapping A3 windows into six media-level decisions
produced an initial lower bound of `81` decision groups (`72` tune, `9`
holdout), but the complete B4 coarse-interval diagnostic in
`AR9M4Q2K7P-b4-full-interval-scene-scan-20260827.md` shows that this is not a
complete exact-frame queue: 18 retained intervals completed, nine emitted
scene peaks above the diagnostic threshold, and 14 of the 19 peaks scoring at
least `0.5` fall outside every A3 candidate window. A single B3 interval may
therefore contain multiple transitions. The initial exact container-PTS review
of 19 high-score peaks retained by the per-source top-five export is complete in
`AR9M4Q2K7P-exact-high-peak-review-20260827.md`: exact CFR frame mapping and
four-frame strips classify `13` as exact hard-cut candidates (one already in
A3), `4` as hard-cut events whose first-new frame is one frame earlier, and `2`
as no scene transition. Three independent reviewers covered disjoint sets; no
label was admitted at that review checkpoint. The owner first approved the
original decision groups `1`, `2` and `3`, then approved the bounded exact
mid-peak, omitted-high correction and exact lower-peak packets. The canonical
owner ledger and `AR9M4Q2K7P-owner-admission-20260827.md` now admit `77`
decisions: `59` hard cuts, `1` gradual transition and `17` no-transition
decisions. This yields `60` exact transition labels (`57` tune, `3` holdout)
across `73` tune and `4` holdout decisions; holdout truth remains isolated
from tuning.
`AR9M4Q2K7P-exact-mid-peak-review-20260827.md` contributes `16` exact hard
cuts (`15` tune, `1` holdout), including frame `5189` after a blind tie-break
and expanded-strip confirmation.
`AR9M4Q2K7P-omitted-high-peak-correction-20260827.md` contributes `6` exact
tune hard cuts plus `1` layout-only
no-transition decision. `AR9M4Q2K7P-exact-lower-peak-review-20260827.md`
contributes `11` exact tune hard cuts and `3` no-transition decisions. The
five candidate-specific ambiguous events and remaining sub-`0.3`, zero-peak
and coarse intervals stay pending. The corpus remains `sealed = false`, so
this partial admission does not authorize a v1.3 runtime seal, source adoption,
TestFlight upload or device delivery.
No v1.3 seal/tag exists, so keep this item unchecked. The owner separately
authorized internal TestFlight delivery
of clean app candidate `00.01.67 (168)` under `TF9R4M2K8P`; that distribution
does not seal v1.3 or convert these quality gates to PASS.

Owner clarification (2026-08-26): local analysis of the 60 private corpus
videos is approved. Two independent Luna labelers may produce separate frame
truth candidates, with every disagreement reserved for owner adjudication.
The sealed 1.2.0 artifact remains immutable; only a fully admitted result may
become the new canonical 1.3.0 runtime.

- [ ] `CO9P4M2Q7X`, `AR9M4Q2K7P` Optimize and strengthen the canonical Cut Analysis library
  without modifying or rebuilding the sealed `TaptionCutAnalysisRuntime 1.2.0`
  artifact. This item owns a future source candidate, benchmark and adoption
  program; it does not duplicate the attached-fixture subtitle/cut proof
  `VC9M4Q2K7P`, the exact red-to-green frame-90 correction `CF9R1M2Q7P`, or the
  remaining v1.2 distribution closeout in `CR9V4M2Q7W`. Treat those three and
  the completed 76,074-frame v1.2 physical baseline as protected inputs and
  execute this item only after their current evidence has been reconciled.

  **Measured starting point and cause analysis**

  1. Freeze the existing controlled 4K fixture and v1.2 report as the first
     differential baseline. Its 96-second source currently passes all 21
     levels with seven cold repetitions, including `+10 = 63/63`, zero extras
     and exact frames. On the Mac reference lane, total p50/p95 is
     `29.824/30.053 s` at `-10`, `51.463/51.759 s` at `0`, and
     `66.974/67.364 s` at `+10`; the corresponding real-time factors are
     `0.310`, `0.536` and `0.697`. Process RSS high-water is approximately
     `400-401 MiB`. These are relative Mac measurements, not physical-iPad
     claims.
  2. More than 99% of the lower-level run time is currently decode and feature
     preparation, not candidate selection or boundary refinement. At `+10`,
     gradual-transition evaluation is separately visible at about `1.722 s`
     p50. Optimize the measured decode/feature and gradual owners first; do not
     spend the first iteration rewriting the already sub-millisecond
     lower-level candidate phase.
  3. The sealed-runtime app route currently calls `prepare(source:)` without a
     level, which creates the all-level feature plan, and only later calls
     `analyze(prepared:level:)` with the selected level. It then always calls
     `transitionDiagnostics(prepared:)`; that method runs
     `GradualTransitionDetector` even though app recovery consumes hard,
     structural, local, persistent and flow diagnostics rather than the
     gradual score. This may be preserving the current zero/partial-candidate
     recovery behavior, so classify it as a verified cost and an unproven
     intent: no selected-level shortcut is admissible until recovery decisions
     and final boundaries match v1.2 on the protected corpus.
  4. `CutAnalysisFeatureCache` decodes uncompressed 8-bit NV12 and performs
     several scalar lattice passes per frame. It repeatedly derives oriented
     sample coordinates and bin indexes and stores multiple small arrays per
     `CutFrameFeature`. `DenseEdgeFlowAnalyzer` additionally scales luma to a
     fixed surface, creates normalized/Sobel/tile scratch arrays, and performs
     serial Vision optical-flow requests. `GradualTransitionDetector` evaluates
     every start against spans `6...36` with repeated detail-vector work. These
     are optimization candidates, not permission to change their numerical
     meaning together.
  5. Keep Vision serialization. Apple describes optical flow as
     resource-intensive and permits only one request at a time; speed work must
     reduce requests, reuse memory or improve nomination rather than submit
     concurrent requests. Reuse a preallocated `vImageScale_Planar8` temporary
     buffer for repeated video scaling as recommended by Apple. References:
     [VNGenerateOpticalFlowRequest](https://developer.apple.com/documentation/vision/vngenerateopticalflowrequest?changes=l__6_8),
     [TrackOpticalFlowRequest](https://developer.apple.com/documentation/vision/trackopticalflowrequest),
     [vImageScale_Planar8](https://developer.apple.com/documentation/accelerate/vimagescale_planar8%28_%3A_%3A_%3A_%3A%29?language=objc), and
     [AVAssetReaderTrackOutput](https://developer.apple.com/documentation/avfoundation/avassetreadertrackoutput).

  **Non-negotiable behavior contract**

  1. Preserve supplied-FPS/PTS frame truth, hard-cut first-new-frame semantics,
     gradual interval/midpoint semantics, deterministic output, chronological
     awaited callbacks, cancellation, level `-10...+10` cumulative
     monotonicity and exact saved split frames. Never introduce a global
     `-1 frame` adjustment.
  2. Keep the current public API source-compatible unless a measured accuracy
     requirement makes a public change unavoidable. App-only preparation,
     diagnostics and telemetry may use one narrow existing-owner SPI; do not
     add a coordinator, generic pipeline wrapper or third-party runtime
     dependency.
  3. Change one numerical stage at a time. Every performance patch first runs
     in an exact-parity mode; every intentional detector-output change is an
     accuracy candidate with its own labeled-corpus admission report and may
     not be disguised as an optimization.
  **Phase 0 - instrument the actual bottleneck**

  1. Use the same source SHA, library SHA, profile SHA and release optimization.
     Run one unreported warm-up followed by exactly seven balanced cold
     repetitions per selected level on the existing Mac reference lane.
  2. Add narrow tuning telemetry at the existing analyzer/cache owners for:
     reader wait and decode, canonical extraction, verification/detail
     lattices, orientation/scale, Sobel and cheap-edge work, Vision request
     count and elapsed time, independent nominations versus forced context,
     metric construction, gradual seeds/full windows/accepted intervals,
     callback time, scratch bytes, cache bytes, peak RSS/physical footprint,
     time to first published boundary and total wall time. Keep shipping logs
     aggregate-only and exclude frames, image data and project-identifying
     paths.
  3. Profile the same run with Time Profiler, Allocations and Points of Interest
     before choosing a rewrite. Record the top symbols and allocation sites in
     `ios/Reports/`; a proposed hot loop that is not visible in either elapsed
     time or allocation evidence is removed from the first implementation.

  **Phase 1 - remove avoidable app-route work without changing detections**

  1. Expose the analyzer's existing level-qualified preparation path through a
     narrow SPI used by the app, rather than creating a second analyzer or
     copying feature logic. Add an option for transition diagnostics to omit
     gradual scores when the consumer does not read them. The lab's current
     all-level preparation and full diagnostics remain available for tuning.
  2. Before switching the app, compare the level-qualified cache with the
     all-level cache for every level and every transition metric actually used
     by `VideoClipAnalysisZeroCandidateRecoveryPolicy`. If a low-level cache
     lacks required flow/topology/trajectory evidence, implement a two-stage
     route in the library owner: selected-level analysis first, then only the
     minimum recovery evidence for unexplained/empty regions. Do not silently
     lower recovery recall to obtain a speed result.
  3. Return or expose the result and app-consumed diagnostics from the same
     prepared cache. Remove the unconditional second gradual scan. Preserve
     progress ordering, progressive boundary publication, cancellation and the
     one final timeline/save transaction.
  4. Admission target on the frozen app benchmark, measured against v1.2 on the
     same machine: at least `45%` p50 wall-time reduction at `-10`, `20%` at
     `0`, and `2%` at `+10`, with identical boundaries and recovery decisions.
     These percentages are targets derived from the current level-specific
     timings, not PASS claims. Reject the route if p95 worsens by more than 5%,
     peak memory rises by more than 5%, or any protected result changes.

  **Phase 2 - reduce per-frame CPU and allocation cost**

  1. Precompute exact oriented Y/UV sample offsets, spatial/detail bin indexes
     and active tile ranges once per track dimensions, pixel format and
     transform. Preserve the current rounding order and assert bit-for-bit
     feature equality before deleting the scalar coordinate calculations.
  2. Give `DenseEdgeFlowAnalyzer` one bounded reusable workspace for vImage
     scale/rotate, normalized luma, Sobel X/Y, tile statistics and median
     selection. Query and retain the required vImage temporary-buffer size;
     remove per-frame kernel construction, `zip/map` products and scratch-array
     churn only where Instruments confirms them.
  3. Replace per-frame tiny heap arrays with a contiguous slab or
     structure-of-arrays layout owned by `CutAnalysisFeatureCache`, while
     retaining checked frame indexes and the current `120,000`-frame resource
     limit. Measure cache bytes and peak footprint before changing that limit.
  4. A shared normalized analysis surface may feed canonical, verification and
     detail sampling only if an A/B test proves identical sampled values,
     metrics and boundaries across orientation, HDR/SDR, 8/10-bit source,
     resolution and codec fixtures. Otherwise preserve their independent
     surfaces and optimize their exact loops instead.
  5. Admit each patch only when its changed phase improves p50 by at least 15%
     or removes at least 15% of measured allocations, with exact output parity,
     p95 no worse than 5% and no memory regression. Land or revert each owner
     independently so a fast but inaccurate
     rewrite cannot mask the responsible change.

  **Phase 3 - optimize gradual transitions and optical flow**

  1. For gradual transitions, add a cheap O(N) scalar/prefix-sum prefilter,
     merge overlapping seed windows, and run the existing full detail-vector
     validation only on the surviving clusters. Reuse bounded `Float` scratch
     and Accelerate/vDSP operations for dot products and squared distances only
     after numerical-tolerance tests. Preserve every protected interval and
     exact midpoint; target at least 50% p50 reduction in the currently isolated
     gradual phase with zero event-recall loss.
  2. Do not parallelize Vision. In a tuning-only lane, compare the deployed
     request revision and accuracy with every newer revision or stateful
     `TrackOpticalFlowRequest` actually supported by the app's deployment
     target. Record request count, request time, memory, thermal behavior and
     detector deltas; retain revision 1/low accuracy if a replacement is not
     strictly better under the admission contract.
  3. Evaluate a recall-proven cascade: run cheap photometric/edge evidence for
     all frame pairs, union independently nominated windows with fixed pre/post
     trajectory context and gradual-support windows, then issue one serial
     optical-flow request at a time. The current `+10` every-pair policy is a
     contract change, not a free optimization; reduce it only after the held-out
     corpus proves equal or better recall and the API contract is revised.
  4. Test candidate-only escalation to medium/high flow accuracy or a larger
     verification surface for ambiguous windows. Keep the cheap path for clear
     positives and clear motion negatives. Report speed and accuracy separately
     so a slower high-accuracy verifier is accepted only when it repairs a
     named error class.

  **Accuracy corpus, metrics and algorithm plan**

  1. Keep the controlled 63-boundary ladder as a protected regression fixture,
     not as general accuracy proof. Build a licensed/internal labeled corpus
     partitioned by original source/project, never by extracted clip, with
     separate tuning and untouched holdout sets. Cover hard/match cuts; low
     texture; animation, screen capture and games; pan/tilt/zoom/rotation,
     whip, shake, drone and parallax motion; exposure, flash, strobe, white
     balance, noise and compression changes; dissolves, fades, dip-to-black/
     white and wipes; overlays/subtitles/badges; portrait, landscape and
     letterbox; CFR/VFR plus duplicate or missing PTS; `23.976/24/25/29.97/30/
     50/59.94/60/120/240 fps`; H.264, HEVC and ProRes; SDR, HLG and PQ; 8/10-bit;
     1080p and 4K.
  2. Require two independent frame-level annotations and adjudication. Label a
     hard cut at the first frame of the new shot; label a gradual transition's
     start, end and midpoint; retain an uncertainty mask instead of forcing
     ambiguous frames into tuning truth. Record source license/provenance and
     keep the holdout invisible to threshold tuning.
  3. Report hard-cut precision, recall and F1; exact-frame rate and signed
     `-1/0/+1` error distribution; gradual event precision/recall, interval IoU
     and midpoint error; false positives per hour by error class; and level
     cumulative/monotonic violations. Include sample counts and Wilson
     confidence intervals, not percentages without denominators.
  4. Provisional candidate admission targets, to be frozen after corpus size is
     approved: protected ladder `63/63`, zero extras and exact frames at all
     expected levels; clean held-out hard-cut precision/recall and exact-frame
     rate each at least `0.99`; gradual event precision/recall at least `0.95`,
     midpoint p95 at most one source frame and median interval IoU at least
     `0.80`; zero false positives on designated continuous-motion/flash negative
     controls. Do not tune a threshold to pass a small holdout or exclude a
     failed category from the aggregate.
  5. Convert trajectory, gradual-window and motion magnitudes from implicit
     fixed-frame assumptions to profile-owned time/FPS-normalized values,
     quantized through the supplied rational FPS. First preserve current
     `59.94/60 fps` values exactly, then validate every listed rate. This is the
     primary correction for current `6...36`-frame gradual windows and
     pixels-per-frame flow thresholds that may behave differently by FPS.
  6. Add a candidate-only high-resolution verifier around the refinement window
     to distinguish the first truly changed frame from decode/flow lag. Use
     luma, chroma and edge evidence plus stable surrounding context; return the
     verified source frame directly and protect `CF9R1M2Q7P` frames `89/90/91`.
     Never repair one fixture with a global offset.
  7. Evaluate multi-scale motion-compensated residuals on the existing analysis
     pyramid to recover low-texture/match cuts while rejecting continuous camera
     motion. For HDR/10-bit sources, record pixel format, range, transfer and
     primaries and A/B a 10-bit-aware feature path; do not request an unsupported
     scaled high-bit-depth reader format merely to avoid a conversion.
  8. Only after the labeled corpus exists, evaluate a deterministic calibrated
     fusion of the current explainable diagnostics. Training is offline,
     coefficients are frozen in the signed profile, detector provenance remains
     inspectable, and shipping has no model/third-party dependency. Integrate
     app zero/partial-candidate recovery into the library only after frame-level
     differential parity, then retire the second app detector in a separate
     adoption patch so ownership cannot drift again.

  **`AR9M4Q2K7P` multi-angle algorithm review**

  1. Freeze the unmodified v1.2 source, profile, package tests, native CLI,
     sealed runtime hashes and app adapter as the review baseline. Put generated
     traces and reports under `ios/Reports/cut-analysis-review-<source-sha>/`;
     do not turn review output into a second product contract or edit the sealed
     v1.2 artifact. Review source package, binary consumer and app composition as
     three separate surfaces.
  2. Build one decision trace per analyzed transition: decoded frame/PTS and
     rational FPS; active profile/level; canonical, verification and detail
     feature values; independent nomination reasons; flow/gradual evidence;
     threshold comparisons; refinement window and selected frame; suppression,
     deduplication and minimum-spacing decisions; final boundary kind, score and
     minimum level. The trace is evaluation-only, excludes pixels and source
     paths, and must not slow or enlarge the shipping diagnostics path.
  3. Review temporal correctness independently from visual accuracy. Prove that
     every public boundary is chronological, unique, within `(0, frameCount)`,
     points to the first frame of the new shot, and maps to time through the
     supplied rational FPS/PTS contract without a hidden rounded-FPS or global
     offset. Audit CFR, VFR, reordered, repeated, missing and non-zero-start PTS,
     short assets and the first/last legal boundary.
  4. Review decode and image-domain correctness across supported pixel formats,
     video/full range, color matrix, transfer function and primaries; 8/10-bit
     SDR/HLG/PQ; clean aperture, pixel aspect ratio, rotation/mirroring,
     portrait/landscape and letterbox. Verify that luma/chroma conversion,
     scaling and oriented sampling address the intended source pixels and that
     aliasing or clipping cannot masquerade as a transition.
  5. Review every feature mathematically: units and expected ranges, finite-value
     handling, empty/constant tile behavior, integer overflow, Float/Double
     conversion, normalization denominator, histogram/bin boundaries, Sobel and
     motion-vector sign, comparison direction, equality/tie behavior and score
     clamping. For small hand-computable lattices, compare production output
     with an independent high-precision reference calculation.
  6. Review nomination and classification as a staged decision system. For hard,
     structural, local-change, face/subject, motion and gradual routes, map each
     acceptance and rejection gate to a named error class and prove that one
     route cannot bypass mandatory persistence or motion rejection. Inspect
     intersections as well as individual detectors: flash plus pan, overlay plus
     zoom, dissolve plus camera motion, low texture plus exposure change and
     repeated frames around a true cut.
  7. Review refinement, deduplication and sensitivity together. Establish the
     exact search window, left/right score attribution, tie-break and first-new-
     frame rule; prove adjacent cuts, overlapping gradual/hard candidates and
     minimum-spacing clusters resolve deterministically. Across `-10...+10`,
     verify the profile-defined set-inclusion direction and that a boundary's
     `minimumLevel` agrees with the first level that admits it.
  8. Review concurrency and resource behavior as correctness, not only speed.
     Inspect cancellation checks around decode, Vision, gradual loops, callbacks
     and app recovery; ordered awaited publication; progress units and terminal
     events; task expiration; cache/scratch ownership; integer size calculations
     and the 120,000-frame cap. Include the v1.1 76,074-frame failure so
     no diagnostics phase may allocate another whole-source representation.
  9. Review the app seam independently. Compare level-qualified versus all-level
     preparation, library results versus zero/partial-candidate recovery,
     progressive callback boundaries versus the final result, and displayed
     splits versus saved/reopened project frames. Cancellation, stale media,
     background expiration and failure must each leave exactly one declared
     timeline transaction outcome and one terminal status.
  10. Review public API, profile and distribution integrity: Codable field
      compatibility, invalid/unknown profile values, NaN/Infinity rejection,
      resource-policy bounds, source/profile/binary checksums, Swift interface
      parity, Mach-O versions, package lock and CLI/app output parity. Confirm
      that evaluation traces reveal no media content, filenames or project
      identifiers and that corpus licenses permit the recorded use.
  11. Record each finding as `invariant confirmed`, `test gap`, `observability
      gap`, `accuracy defect`, `performance/resource defect`, `app-integration
      defect` or `contract question`, with severity, exact source owner,
      reproducer, competing hypotheses and the cheapest distinguishing test.
      A reviewer must reproduce every blocker/major finding independently before
      it can authorize a code change; style preferences and speculative rewrites
      do not enter the implementation allowlist.

  **`AR9M4Q2K7P` validation oracles and experiment design**

  1. Use four non-interchangeable oracle lanes: analytic synthetic fixtures with
     construction-known frames; independently double-annotated real media with
     adjudication; v1.2 differential output for no-behavior-change optimization;
     and an independent scalar/reference implementation for feature math. A
     third-party or alternate detector may be a diagnostic comparator but is
     never ground truth.
  2. Freeze corpus and split manifests, source hashes, expected-frame schema,
     uncertainty masks, profile hash and scoring script before tuning. Partition
     by original recording/project and near-duplicate family so frames from one
     scene cannot leak across tune and holdout. Run an untouched final holdout
     once per candidate; a failed holdout causes a new candidate and a recorded
     rationale rather than continued tuning on that holdout.
  3. Add direct property tests below the decoder by generating feature sequences
     around thresholds. Assert finite bounded scores, chronological unique
     output, legal frames, deterministic tie resolution, level set inclusion,
     stable `minimumLevel`, dedup/minimum-spacing behavior, exact gradual
     midpoint rules and invariance to chunk boundaries. Random seeds are fixed
     and printed; every discovered counterexample becomes a minimized fixture.
  4. Define metamorphic expectations before running them. Exact-output cases
     include container remux, audio removal/replacement, metadata-preserving
     timebase rewrites and repeated same-build runs. Frame-equivalent cases pair
     physical rotation with inverse orientation metadata and lossless pixel
     round trips. Robustness cases cover supported resolution/codec/bit-depth,
     bounded global color/exposure changes and non-clipping noise/compression;
     report event and frame deltas rather than silently relaxing to a tolerance.
     Concatenation and time-offset fixtures must translate expected boundaries
     by the exact rational-frame offset without cross-boundary contamination.
  5. Add positive/negative paired controls differing in one factor: true cut
     versus flash, new scene versus large pan, match cut versus continuing
     motion, dissolve versus exposure ramp, overlay appearance versus scene
     replacement and repeated frame versus new content. Use these pairs to
     attribute errors to a gate instead of compensating with a global threshold.
  6. Run decoder/profile/API fuzz and fault injection with bounded deterministic
     inputs: malformed or extreme profile values, truncated sample buffers,
     missing video track, reader start/decode failure, unsupported dimensions,
     empty/one-frame media, non-monotonic PTS, cancellation at each stage,
     background expiration and simulated memory pressure. Require typed failure,
     no crash/hang, no partial result reported as complete and one terminal event.
  7. Verify test sensitivity with non-landed mutation checks that deliberately
     introduce a `+1` refinement error, invert one threshold, break level
     inclusion, disable deduplication, remove a cancellation check and restore
     the v1.1 whole-source allocation. Each mutant must be killed by a named
     focused test; delete the mutations and their artifacts after the run.
  8. Compare candidates with paired per-source statistics. Report denominators,
     per-category precision/recall/F1 and exact-frame error, false positives per
     hour, gradual IoU/midpoint error, bootstrap confidence intervals and the
     count/list of regressions and repairs. Use a paired significance or
     confidence analysis for aggregate movement, but never let aggregate gain
     hide a protected-fixture or safety regression.
  9. For performance, use the already specified unreported warm-up and seven
     balanced cold runs on the same source/device/OS/power/thermal state. Record
     phase p50/p95/max, time to first boundary, total time, Vision request count,
     cache/scratch bytes, peak physical footprint, energy/thermal state,
     cancellation latency and output hash. Compare only identical revision and
     effective-flag lanes; quarantine throttled, interrupted or mismatched runs
     instead of deleting them from the report.

  **`AR9M4Q2K7P` layered execution and acceptance**

  1. Gate in order: static review and independent math oracle; package unit,
     property, metamorphic, fuzz and mutation-sensitivity tests; native CLI
     golden/differential corpus; source-versus-sealed-runtime binary parity; app
     recovery/progressive split/save-reopen integration; long-media memory,
     cancellation and soak; then serialized app regression. A later surface
     cannot repair or stand in for an earlier failure.
  2. For each exact selector or script, record command, SHA/dirty state, profile
     and fixture hashes, requested/effective flags, start/end time, exit code and
     total/passed/failed/skipped from the same result artifact. Zero executed
     tests, missing media, stale runtime, unavailable hardware path or a
     requested/effective mismatch is `no evidence`, not PASS.
  3. A parity optimization is admissible only with identical protected
     boundaries, kinds, minimum levels, recovery decisions and terminal state,
     no new corpus regressions, killed required mutants, bounded memory and the
     phase-specific performance target above. An intentional accuracy change
     additionally needs the predeclared holdout thresholds, a reviewed list of
     every added/removed/moved boundary and updated profile provenance.
  4. Release review cannot close while any blocker/major finding is unresolved,
     any frame-truth or level-monotonic invariant fails, the current long-source
     failure reproduces, source/runtime/app output differs, or an evidence lane
     lacks identity. Produce one final matrix linking every review finding to
     its test, artifact, result and owner; only then may the existing v1.3 seal
     and rollback plan proceed.

  **Long-media and streaming follow-up**

  1. Do not combine streaming with the first speed patches. After Phases 1-3
     pass, prototype an internal bounded-lookahead reducer that finalizes a
     boundary only after the detector's maximum future context is available.
     Preserve chronological awaited callbacks, cancellation, duplicate/missing
     PTS behavior and exact batch results.
  2. Compare batch and streaming outputs on every corpus item and long-duration
     stress source before changing the public `120,000`-frame cap. Measure peak
     cache bytes, time to first boundary, total wall time and memory pressure;
     raise/remove the cap only when the streaming lane is output-identical and
     remains within the declared resource bounds.

  **Validation, modification owners and release plan**

  1. Initial implementation allowlist is limited to the closest owners:
     `TaptionCutAnalyzer.swift`, `CutAnalysisFeatureCache.swift`,
     `DenseEdgeFlowAnalyzer.swift`, `GradualTransitionDetector.swift`,
     `CutBoundaryDetector.swift`, the profile/models only when required, their
     package tests and evaluation scripts, and
     `ContentViewModel+ManualMediaAnalysis.swift` plus its focused app tests for
     adoption. Any codec, persistence, timeline or UI owner outside this list
     requires a new scoped approval before editing.
  2. Run package tests, runtime boundary/consumer tests, the 21-level seven-run
     ladder, the labeled holdout and negative corpus, metamorphic
     transcode/resolution/orientation/HDR/FPS checks, cancellation at every
     stage, memory-pressure and long-source tests, app recovery/progressive-split
     tests, and the full app regression. Serialize every Xcode action through
     `ios/Scripts/build_lock.sh`.
  3. Keep `cut-analysis-v1.2.0` and its artifact immutable. A passing source
     becomes candidate `1.3.0`, Mach-O compatibility version `1.0.0`, with a
     new annotated `cut-analysis-v1.3.0` tag, source/profile/binary/evidence
     locks and updated API contract. Rollback is the app's exact package
     reference to the sealed v1.2 artifact.
  4. If later authorized, use at most three scoped commits: source plus
     candidate seal after package gates; app adoption plus the then-approved
     app version/build after app gates; documentation closeout after all
     admitted gates. Do not stage, commit, push, tag, upload TestFlight or
     delete this queue item merely because the plan was documented.

# Clean main and TestFlight delivery

- [ ] `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R` Finish candidate admission,
  leave `main` clean, push only the admitted batch and upload the matching
  archive to TestFlight. Keep source/build, archive/upload, App Store Connect
  processing/visibility, device install/readback, launch/log and touch proof as
  separate gates.

  The HEVC-with-alpha property-boundary implementation and focused source
  coverage are included in clean candidate SHA
  `b6a9494898137c0e4d31d19b608518004dd62e15`.
  `TF8M4Q2K7P-video-output-kit-r3.log` is 13 / 13 PASS and
  `TF8M4Q2K7P-alpha-source-focused-r1.xcresult` is 98 / 98 PASS. Physical iPhone
  evidence under `TF8M4Q2K7P-iphone-alpha-r3` exercises the real subtitle-only
  renderer at 3840 x 2160 and 59.94 fps: 480 frames, MOV / `hvc1`, a legacy
  3 / 3 alpha-probe report, 11 / 11 workflow assertions, cancellation cleanup,
  312.5 MB peak RSS and fair-to-fair thermal state. The app log reports
  `VideoToolbox.hardware`, positive hardware use and an HEVC-with-alpha encoder
  ID. Detailed classification is in
  `ios/Reports/TF8M4Q2K7P-current-evidence-readback.md`.

  The r3 alpha-probe result is not admissible: that Debug harness accepted a
  completed file and sparsely inspected one decoded sample per probe. The
  replacement runner now fails closed on timeout, requires a non-empty decoded
  video artifact, exact source geometry, CoreMedia alpha-channel and
  premultiplied-alpha metadata, three decoded samples at each of three cue
  positions, transparent and visible pixels, no reader error and clean
  cancellation. The arm64 Simulator Debug app compile is PASS,
  `TF8M4Q2K7P-runner-focused-r1.xcresult` is 58 / 58 PASS, and the beta-device
  analyzer/validation-infra suite is 160 / 160 PASS. A new physical hardware
  run against the eventual clean candidate remains required.

  Exact-candidate package validation is PASS: `TaptionCoreEngine 206 / 206`,
  `TaptionVideoOutputKit 13 / 13`, `TaptionSubtitlePolicy 31 / 31`,
  `TaptionThemeKit 25 / 25`, `TaptionAvatarPolicy 9 / 9`,
  `TaptionBottomMenuKit 9 / 9`, `TaptionSpeechPolicy 10 / 10` and
  `TaptionCutAnalysisKit 115 / 115`. Version, dependency, release-note and
  documentation validators also pass for `00.01.71 (172)`. The full app unit
  run executed `6633` tests: `6630` passed. The iPhone-only orientation and
  snapshot failures reran `6 / 6` PASS on their iPad destination, but
  `TimelineCacheTimingSpliceTests.coldThousandCaptionBuildFitsOneFrameOnProMotionDevice`
  remains an exact-candidate performance failure. A stable five-iteration
  Simulator rerun measured p95 `5.646...6.065 ms` against the `4.167 ms`
  budget. The exact-SHA physical iPad Debug lane then reproduced the failure
  over `24` forced cold builds: p50 `6.372 ms`, p95 `6.851 ms`, max
  `7.410 ms`, with nominal thermal state. Stage p95 is `1.256 ms` for the
  displayed frame index, `2.534 ms` for the timeline frame index and
  `1.003 ms` for cache assembly. Evidence is under
  `ios/Reports/BetaDeviceTest/RC8Q4N2V7P-ipad-1000-cold-b6a949489/`.

  Do not upload this candidate or weaken the budget. The performance result
  expands the owner beyond the already approved splice patch. Before source
  edits, approve the minimal allowlist
  `ios/Taption/UI/Release/ContentViewModel.swift`,
  `ios/Taption/Core/Engine/Frame/FrameClockSync.swift`, and the focused
  `ios/TaptionTests/UI/TimelineCacheTimingSpliceTests.swift` plus
  `TimelineCacheTimingEditRebuildPinTests.swift`. Add
  `TimelineSnapshot.swift` only if stage profiling proves presentation segment
  requantization must change. Generic Release build, signed archive and the new
  HEVC-alpha hardware proof remain separate pending gates after this blocker.

  The previous physical behavior belongs to the r3 Debug binary and does not
  admit a release candidate. Failed candidate `00.01.71 (172)` is bound to app
  source SHA `b6a9494898137c0e4d31d19b608518004dd62e15`; later
  documentation-only commits do not change that binary identity. No archive or
  TestFlight upload exists. After the performance fix is approved, cut a new
  version/build and archive only its exact clean SHA, then connect the processed
  build to the internal beta group, verify tester visibility, install/read back
  on iPad and keep physical gates in `test.md`.

# Clean-room Taption Agent Editing Command Layer review

- [ ] `PIRE827B02` Evaluate a staged, clean-room command layer through which
  Taption UI, keyboard actions, internal automation and a future agent can call
  the existing edit owners without mutating `ContentViewModel` state or model
  arrays directly. This entry is queue-only: it does not authorize
  implementation, expansion of the active batch, a branch, commit, push or an
  external integration.

  **Source and license boundary.** The product reference is
  <https://github.com/pireel/pireel> at reviewed commit
  `55da90073b7c74bd53bcb94235bf358b71d916e1`. Its core
  editor/engine/frames/kit/UI repository is AGPL-3.0-only. Do not copy,
  translate, vendor, import, depend on or derive Taption source, types, schemas,
  prompts, tests or assets from that repository. Only general product behavior
  observed publicly may inform an independently authored Taption design. Keep
  an independent-design/provenance record, and require legal review plus
  separate owner approval before any direct AGPL adoption or server coupling.

  **Cause analysis.** Taption already owns frame-exact canonical timeline
  state, stable-ID editing, immutable snapshot/render plans, canonical
  Transcript plus derived caption tracks, one-release Undo/save transactions
  and preview/export parity. It does not yet define a separate typed
  command/proposal/receipt/revision boundary for AI or external automation.
  Direct mutation through `ContentViewModel` or internal arrays would bypass
  stale-state rejection, atomic application, bounded execution, honest change
  reporting and the existing Undo/save owners.

  **Clean-room staged solution and priority.** Treat the stages below as gated
  work, not one implementation batch:

  1. P0: define the feature's state, coordinator, runtime and persistence
     ownership in `FEATURE_BOUNDARIES.md` and register the owner/test map in
     `CODEMAP.md`. Define UI-free typed command, read-only snapshot,
     generation/document revision, dry-run proposal and change-receipt
     contracts before adding executable behavior.
  2. P1: expose a generation/revision-stamped read-only state snapshot and a
     zero-mutation dry-run that returns affected, created, removed and shifted
     stable IDs, exact frame ranges, no-op state and explicit rejection reason.
  3. P2: apply an accepted proposal only through the existing edit bridges as
     one bounded atomic transaction, one Undo entry and one save transaction.
     Reject stale, locked or unsupported work fail-closed with no partial
     mutation.
  4. P3: at the same resulting document revision, locally render or capture
     selected frames and a short sequence for visual verification without
     changing canonical project state.
  5. P4: consider MCP, App Intents or a Mac companion transport only after a
     separate owner approval. Do not begin with a Pireel-style HTTP or browser
     bridge inside the iOS app.

  Bound every proposal by operation count, vectorized batch size, repeated
  inspection of the same frame, elapsed time, memory, thermal state and
  cancellation. Media, subtitle and voice data remain local by default; no
  external provider or transport may receive them without explicit consent.

  **Expected future owner/allowlist.** P0 is documentation-only and is limited
  to `docs/project_reference/FEATURE_BOUNDARIES.md` and
  `docs/project_reference/CODEMAP.md`. After a separate implementation
  approval, the allowlist must name one new UI-free command-contract owner in
  `ios/Packages/TaptionCoreEngine/`, one app coordinator/runtime adapter under
  `ios/Taption/Core/Engine/`, and only the existing operation-specific edit
  bridges required by the first supported commands. `ContentViewModel` may
  compose those owners but must not own their state machine, cache, job
  lifecycle or persistence. Proposal and receipt state is transient by
  default; any persisted audit or transport is a separate owner expansion.
  Existing frame models, stable-ID NLE, render/export snapshots,
  `TranscriptSnapshotStore`, derived caption tracks, Undo/save and
  preview/export parity remain canonical and must be reused through adapters,
  not replaced or duplicated. P4 transport files are explicitly outside this
  initial allowlist.

  **Focused tests and evidence gates.** Add pure contract tests for exact-frame
  command validation, snapshot generation/revision identity, stale-revision
  zero mutation, locked/unsupported atomic rejection, deterministic dry-run,
  dry-run/apply receipt equality, stable-ID and frame-range receipts, no-op and
  failure reasons, operation/batch/repetition budgets, cancellation, memory and
  thermal termination. App integration tests must prove one Undo restores the
  complete proposal, one save transaction, save/reopen/export parity, and
  local visual proof bound to the resulting revision. Add repository and built
  artifact checks proving zero Pireel/AGPL source, artifact, import or
  dependency, plus privacy tests proving zero media/subtitle/voice upload
  without consent. Keep source, Simulator, physical-device and transport
  evidence as separate gates; move any future physical-only gate to `test.md`
  only when that implementation is separately approved.

  **Explicit exclusions.** No implementation in the current batch; no new
  timeline, stable-ID, Transcript, render, export, Undo or save domain; no
  direct internal-array mutation; no persisted agent state by default; no
  Pireel code/schema/prompt/test/asset reuse; no AGPL dependency or server
  coupling; no in-app HTTP/browser bridge; no MCP, App Intents, Mac companion
  or remote-provider transport; and no upload without explicit consent and
  separate approval.
