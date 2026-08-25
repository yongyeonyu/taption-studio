# iPhone project missing-video recovery

- [ ] `AV8I4Q2K7M` Fix the blank iPhone player when reopening the reported
  AV1-origin project without changing clip reorder or completed editor behavior.
  Build `00.01.65 (166)` device evidence and a direct project-container readback
  prove the immediate failure is not an AV1 decode error: the validated FCPXML
  timeline opens, but all three runtime assets are missing
  (`media_exists=false`, `no_runtime_media`, `has_player=false`). The project
  bundle contains no video, and its clip sources are stale absolute URLs for an
  old Files-provider AppGroup and old app Documents containers. Persistent file
  and folder bookmarks for those original grants still exist, but project-open
  recovery only relocates stale app-Documents paths and never searches the
  already-authorized companion folders by the exact media filename. Recover a
  missing file source from those held folder grants only when the normalized
  filename resolves to one unique readable file; fail closed for zero or
  ambiguous matches, rewrite every same-source clip coherently, and let the
  existing runtime registry persist the healed source. Add focused unique,
  Unicode-normalized, ambiguous and missing-source tests. Keep source/build,
  install/readback, app launch, runtime logs, physical AV1 playback/touch and
  TestFlight status as separate evidence. Allowlist:
  `ios/Taption/UI/Release/ContentViewModel+NLELocalSourceRecovery.swift`,
  `ios/TaptionTests/UI/ProjectBrowserAutomationFixtureTests.swift`, `temp.md`,
  and generated `ios/Reports/AV8I4Q2K7M-*` evidence only.
  Source proof: focused project-source recovery tests `16/16` PASS, existing AV1
  route and bundled AV1-to-HEVC integration tests `39/39` PASS, and generic iOS
  `build-for-testing` PASS. Install/readback: only the unchanged `00.01.65 (166)`
  failure candidate is installed, not this fix. App launch: old build only.
  Runtime logs: old build proves `missing_runtime_asset`; no fixed-build log yet.
  Physical touch/playback: pending. TestFlight: not uploaded or verified.

# Compressed temporary-storage migration

- [ ] `TC9M4Q2K7P` Inventory every app-owned temporary-storage class on the
  current simulator and physical iPad before changing formats: workspace and
  export staging, decoded/render intermediates, audio/CAF and speech artifacts,
  waveform caches, thumbnails, analysis/model download fragments, logs and
  recoverable autosave generations. Attribute logical/allocated bytes, file
  count, lifetime, access pattern and orphan retention to the exact owner so the
  large-footprint cause is measured rather than assumed. Make every newly stored
  temporary artifact compressed at rest: treat already compressed media/model
  containers as compressed instead of wastefully nesting them, and use a
  versioned lossless streaming codec for compressible raw/structured artifacts.
  Preserve exact video frames, FPS, color/alpha, audio samples/timestamps,
  subtitle frames, project recovery data, file protection and backup-exclusion
  semantics. Centralize shared codec/header/checksum and atomic replacement
  behavior in the closest existing temporary-storage owner instead of adding
  per-feature wrappers. Compression/decompression, checksum and migration work
  must stay off the main actor, gesture, playback and export submission hot
  paths; keep bounded hot windows for random-access consumers and measure that
  240Hz editing and export throughput do not regress. Migrate every existing
  eligible file with a journaled, resumable, power/space-aware transaction:
  write a sibling compressed candidate, fsync and checksum/decode-verify it,
  atomically publish it, and only then remove the old file. Preserve originals
  on cancellation, crash, corruption, insufficient space or unsupported format,
  skip files currently in use, and support backward-compatible lazy reads plus
  retry/cleanup on the next safe launch. Add per-storage-class round-trip,
  legacy migration, interruption/resume, corruption rollback, low-space,
  cancellation, concurrent reader, memory/thermal and measured before/after disk
  regressions; report savings by owner and repeat the full inventory after
  migration before deleting any legacy format support. `CS9D4M2Q7P` adds the
  explicit Clear Cache correctness gate from the physical iPad screenshot and
  container audit. At `2026-08-23T10:26:30Z`, build `00.01.58 (159)` logged a
  safe clear with zero errors but removed `0` bytes and left
  `4,981,375,384` logical bytes across `470` files; the recursive container
  listing attributes that exact remainder to
  `Library/Caches/com.taption.studio/com.apple.e5rt.e5bundlecache`. Installed
  Whisper models remain a separate preserved `1.27 GB` category. The proven
  cause is that Settings includes the Core ML E5RT cache in its logical-byte
  total, while `TaptionManagedCacheWorkspace.clear` deliberately ignores
  `includesE5RT` and `WhisperKitRecognitionRuntime.clearCachedModel` only drops
  in-memory references, so the button cannot remove the bytes it advertises.
  Also stop presenting summed logical file sizes as physical device usage:
  expose logical and allocated/reclaimable totals from the existing inventory
  without double-counting clones or compressed files. Implement an idle-safe,
  first-party-supported E5RT reclaim transaction after every recognition/model
  handle is released; if immediate reclaim is unsafe, persist a user-requested
  cold-launch purge before any Core ML load and report the deferred state
  honestly. Preserve downloaded models, projects and active work. Accept only
  when Clear Cache reports the exact removed and remaining logical/allocated
  bytes, the E5RT root is absent or explicitly deferred, a rescan agrees with
  the filesystem, and iPadOS Documents & Data is re-observed separately after
  its accounting refresh.

# Attached fixture subtitle-sync and cut-boundary regression

- [ ] `VC9M4Q2K7P` Use the exact fixture
  `/Users/u_mo_c/Downloads/taption_test_sample_자막입힘.MP4` (current size
  `214,359` bytes) to reproduce two regressions on the currently connected
  physical iPad before changing source: Auto Caption cues do not match the
  spoken audio or the burned-in reference subtitles, and the red-to-green scene
  transition is not emitted as a cut boundary. Record the fixture checksum and
  decoded canonical frame/FPS truth, installed app version/build/SHA, exact UI
  actions, requested/effective speech language and learned-policy eligibility,
  then pull the matching app-container JSONL and console logs. For subtitle
  timing, correlate Whisper word/segment timestamps, VAD speech intervals,
  prepublish/final cue frames, 50:50 silence splitting and exact-cut priority;
  do not compensate with a global offset or re-enable unsupported-language
  LoRA/DL. For the cut miss, trace decoded red/green frame features, candidate
  scores, thresholds, candidate suppression/deduplication and final publication;
  do not globally relax detection thresholds. Establish competing hypotheses
  from the device evidence, fix only the proven speech/cut owners, and add this
  exact fixture as focused frame-gold regressions before repeating both flows on
  the same iPad. Deduplicate execution with `EN8V5Q2K7P` while
  retaining this fixture-specific acceptance evidence. `CF9R1M2Q7P` narrows
  the red-to-green failure: decoded source truth changes on frame `90`
  (`3.000000 s`), while the physical-iPad sealed-v1.1 run missed the primary
  candidate and its `zero_nomination_recovery` published frame `91`
  (`3.033333 s`). Distinguish right-hand-frame score attribution from a
  recovery/refinement frame-domain `+1` conversion; do not apply a global
  one-frame subtraction because the second boundary is already exact at frame
  `180`. Normalize only the proven recovery owner to the first changed source
  frame, add adjacent-frame `89/90/91` gold assertions, and require the iPad
  clip split plus persisted cut boundary to read back as frame `90`.

# Canonical cut-analysis runtime package and version

- [ ] `CR9V4M2Q7W` In Help > Detailed Version, replace the two rows
  `TaptionCutAnalysisRuntime 1.0.0` and
  `TaptionCutAnalysisRuntimeV1_1 1.1.0` with exactly one canonical
  `TaptionCutAnalysisRuntime` row carrying the next real runtime version. The
  duplicate is generated rather than authored Help copy:
  `build_dependency_version_catalog.py` inventories both frozen package roots,
  emits both entries into `DependencyVersions.json`, and
  `HelpVersionCatalog` renders every catalog entry. The app project currently
  links only the `V1_1` package, while boundary tests and the API contract
  intentionally preserve the old v1.0/v1.1 split. Consolidate the active
  package name, manifest and Xcode reference under
  `Packages/TaptionCutAnalysisRuntime`; remove the version suffix from every
  current builder/verifier/catalog/test/CODEMAP owner and expose one stable Help
  identity. Preserve the immutable v1.0 and v1.1 seals in Git history instead
  of keeping two shipping package rows or overwriting either sealed artifact.
  Do not relabel the existing v1.1 binary as a newer version: after the queued
  cut-boundary correction and its required accuracy/timing gates are complete,
  build and seal the canonical next runtime as `1.2.0` with a distinct
  `cut-analysis-v1.2.0` tag, updated source/profile/binary/evidence locks,
  Mach-O current version `1.2.0` and compatibility version `1.0.0`. Regenerate
  the catalog so Help shows exactly one canonical row at `1.2.0`, and update
  the focused Help, binary-consumer, package-boundary and seal verification
  tests. At the final physical-device candidate cut, also advance the app patch
  and build once from their then-live owners under `VERSIONING.md`; do not bump
  the app speculatively while this queued batch is still changing. Keep source,
  runtime seal, app version/build, install/readback and physical Cut Analysis
  behavior as separate evidence, and deduplicate execution with
  `CF9R1M2Q7P` rather than sealing before that frame fix.

# English library and package groups in Detailed Version

- [ ] `HV9L4P2Q7E` In Help > Detailed Version, display every library and
  package name in English regardless of the selected app language, and split
  the dependency block into two visibly distinct sections in this exact order:
  `Libraries` first, then `Packages`. The current generated catalog has only
  `id`, `name` and `version`, emits local/Swift packages before native
  libraries, and `HelpVersionCatalog.localizedTitle` replaces selected English
  dependency names with Korean titles. That combination causes mixed-language
  rows, prevents the view from grouping by an explicit type and produces the
  reverse of the requested dependency order.

  Give each generated dependency an explicit `library` or `package` kind at
  its source owner instead of inferring presentation type from an ID prefix in
  SwiftUI. Classify standalone native/binary runtime dependencies such as
  `TaptionWaveformRuntime`, dav1d, libwebm, libvpx, Opus, WebRTC APM and libfvad
  as libraries; classify every repository package manifest and every resolved
  Swift Package dependency as a package, including packages that wrap a binary
  target. Use the catalog's canonical English display name for every row and
  do not pass dependency names through the app-language translation lookup.
  Source the `Libraries` and `Packages` headings through
  `Language/screens/help.json`, with the same English text authored for Korean
  and every shipping locale, rather than hard-coding them in Swift. Keep the
  app/build/commit/source and LoRA/DL rows, dependency versions, copyable value
  behavior and unavailable-catalog handling unchanged. Within each section,
  sort case-insensitively by canonical English name so generated order remains
  deterministic, and render every catalog entry exactly once.

  Coordinate the catalog edit with `CR9V4M2Q7W` when both touch the canonical
  Cut Analysis row, without duplicating or renaming that runtime. Add generator
  schema/type validation, complete category coverage, stable library-before-
  package ordering, per-section alphabetical order, no-duplicate/version
  preservation and Help rendering/accessibility tests. In particular, assert
  that a Korean UI still shows both headings and all dependency names in
  English while unrelated Detailed Version labels retain their normal app
  localization; classify source/tests and the rendered physical-device result
  as separate evidence.

# Cut-analysis v1.3 performance, memory and accuracy program

Current status (2026-08-25): sealed `TaptionCutAnalysisRuntime 1.2.0` remains
the v1.2 full-diagnostics-off-main baseline. The v1.3 long Cut tail is blocked
on corpus admission and physical gates; private ignored evidence at
`ios/Reports/CO9P4M2Q7X-corpus` contains `60 / 60` unique samples (`48` tune,
`12` holdout), but labels have not begun and no seal/tag exists. Keep this
item unchecked. The owner separately authorized internal TestFlight delivery
of clean app candidate `00.01.67 (168)` under `TF9R4M2K8P`; that distribution
does not seal v1.3 or convert these quality gates to PASS.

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
  4. Source/build, runtime seal, app adoption, install/readback, launch/logs,
     actual touch behavior and TestFlight remain separate gates. A future
     implementation approval does not itself authorize a TestFlight upload.

  **Phase 0 - instrument the actual bottleneck**

  1. Use the same source SHA, library SHA, profile SHA, release optimization,
     device power state and thermal state. Run one unreported warm-up followed
     by exactly seven balanced cold repetitions per selected level. Keep the
     existing Mac ladder as relative evidence and add a separate physical-iPad
     lane; never merge their numbers.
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
     p95 no worse than 5%, no memory regression and no worse physical thermal
     state. Land or revert each owner independently so a fast but inaccurate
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
     and the 120,000-frame cap. Include the physical v1.1 76,074-frame failure so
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
     cancellation and soak; serialized app regression; then physical iPad
     behavior. A later surface cannot repair or stand in for an earlier failure.
  2. For each exact selector or script, record command, SHA/dirty state, profile
     and fixture hashes, requested/effective flags, start/end time, exit code and
     total/passed/failed/skipped from the same result artifact. Zero executed
     tests, missing media, stale runtime, unavailable hardware path or a
     requested/effective mismatch is `no evidence`, not PASS.
  3. The physical matrix uses representative short, controlled-ladder, Audi
     4K/59.94 and 76,074-frame long sources. At low/nominal/high sensitivity,
     verify visible progress, Stop, background/foreground recovery, exact
     detected and persisted frames, save/reopen, peak footprint, thermal state
     and absence of relaunch. Keep installation/readback, automation logs,
     console/MetricKit capture and owner-touch observation as separate records.
  4. A parity optimization is admissible only with identical protected
     boundaries, kinds, minimum levels, recovery decisions and terminal state,
     no new corpus regressions, killed required mutants, bounded memory and the
     phase-specific performance target above. An intentional accuracy change
     additionally needs the predeclared holdout thresholds, a reviewed list of
     every added/removed/moved boundary and updated profile provenance.
  5. Release review cannot close while any blocker/major finding is unresolved,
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
     physically stable.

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
  3. On physical iPad, use the same accessible Audi 4K/59.94 source plus a long
     source and run low/nominal/high sensitivity in balanced seven-cold-run
     order. Record elapsed phases, exact detected and persisted split frames,
     peak footprint, thermal/energy state, cancellation, progress and actual
     screen/touch behavior. A Mac benchmark or installed bundle readback cannot
     satisfy this gate.
  4. Keep `cut-analysis-v1.2.0` and its artifact immutable. A passing source
     becomes candidate `1.3.0`, Mach-O compatibility version `1.0.0`, with a
     new annotated `cut-analysis-v1.3.0` tag, source/profile/binary/evidence
     locks and updated API contract. Rollback is the app's exact package
     reference to the sealed v1.2 artifact.
  5. If later authorized, use at most three scoped commits: source plus
     candidate seal after package gates; app adoption plus the then-approved
     app version/build after app gates; documentation closeout after physical
     PASS. Do not stage, commit, push, tag, upload TestFlight or delete this
     queue item merely because the plan was documented.

# Auto Caption popup control cleanup

- [ ] `CS9B4M2Q7Y`, `SL9U4M2Q7Z` Apply two scoped control removals across the
  existing merged Auto Caption popup without
  changing recognition, cut-analysis or speaker-learning behavior:
  1. In the Cut Analysis tab, delete the bottom-right `Run Subtitle Auto Snap`
     button entirely. `cutFooter` currently mounts an explicit secondary
     `button.clip_analysis.subtitle_auto_snap_now` and forwards
     `onRunSubtitleAutoSnap` through the popup/canvas/content seams even though
     the existing `Subtitle Auto Snap` toggle already owns automatic alignment
     behavior. Remove the visible control and its now-orphaned callback and
     localized string plumbing, then leave the primary Cut Analysis start
     button alone at the common trailing edge. Preserve the toggle, persisted
     value, cut/gap alignment transaction and all automatic-run semantics.
  2. In the Speaker Recognition tab's Speaker Learning row, identify the
     reported meaningless circle against the physical frame/accessibility tree
     before deletion. Current source has exactly one trailing sibling after the
     On/Off toggle: the secondary `Forget` (`초기화`) action
     `button.settings.speaker_learning.reset`; its presence prevents
     `TaptionStandardToggleSwitch` from owning the rightmost alignment. If this
     is the reported circle, remove it from the row and move the existing toggle
     to the common trailing edge. Preserve the learning toggle ID,
     enabled/disabled dependency on Speaker Recognition, persistence, learned
     profile data and recognition behavior. Source search also shows that this
     is currently the only app wiring for irreversible learned-voice deletion,
     so retain the underlying reset capability and do not silently relocate or
     permanently retire user deletion; confirm that product decision before the
     batch ships if no approved deletion surface remains.
  Update the focused merged-menu and layout expectations to assert absence of
  both retired controls, exact shared trailing-edge alignment and unchanged
  start/toggle actions. Regenerate and check localization after removing any
  truly orphaned catalog keys. Classify source/tests and physical iPad/iPhone
  touch/layout observation as separate evidence.

# Language-gated Whisper and VAD timing

- [ ] `EN8V5Q2K7P` English subtitle total duration is now bounded correctly but
  individual cue timing is substantially misaligned. Keep learned LoRA and DL
  independently fail-closed: apply each only when a valid, release-eligible
  artifact exists for the resolved language, and skip it completely otherwise.
  For unsupported languages such as English, derive cue timing from Whisper
  word/segment timestamps plus VAD speech boundaries without learned duration or
  DL timing mutation. Preserve exact-cut final priority and the existing 50:50
  midpoint split between adjacent subtitle boundaries when the shared silence
  interval is eligible. Add English real-fixture timing parity and language
  matrix regressions for Korean learned artifacts, unsupported languages,
  Whisper/VAD boundary selection, 50:50 midpoint, exact-cut priority, save/reopen
  and SRT/FCPXML frame parity. `LG9F4M2Q7P` generalizes the fallback beyond
  English: for every resolved language, evaluate LoRA and DL artifact
  availability independently; when neither has a valid release-eligible
  artifact, generate subtitles with the same base-model/default timing path
  used by the current English fallback instead of rejecting the language or
  applying another language's learned policy. The cause boundary is capability
  gating that is phrased or implemented as an English special case rather than
  artifact availability. Replace any such language special case with one
  language-to-capability decision, preserve the user's selected base STT model
  and settings, and record requested/effective language plus independent
  `no_learned_profile` outcomes. Cover no-artifact languages, LoRA-only,
  DL-only, both-artifact, corrupt/ineligible-artifact and Automatic-language
  resolution without changing Korean learned behavior.

# Auto Caption stop clears global progress

- [ ] `AC8P4Q2K7M` After Auto Caption starts, pressing Stop must synchronously
  cancel the active caption job and remove its global progress bar, progress
  value and status presentation before the stop callback returns. Do not hide
  progress owned by another active operation, and prevent late worker or
  cancellation callbacks from restoring the stopped Auto Caption progress.
  Preserve cancellation cleanup and any already committed subtitle result, then
  add focused start-stop, late-callback, repeated-stop and cross-operation
  progress-ownership regressions.

# Unified Auto Caption, VAD and Cut Analysis start buttons

- [ ] `AB9M4Q2K7P` + `AC9P4M2Q7X` In Auto Caption > Auto Caption, make the lower-trailing
  `자동 자막 시작` action use the same rendered and interaction contract as
  `VAD 시작` and `컷 분석 시작`. First compare the three current call sites and
  identify the exact drift in component ownership, semantic fill/foreground,
  border/corner treatment, height, padding, hit target, disabled/loading state
  and trailing placement; then route all three through the proven shared button
  owner without changing their actions, progress or availability gates. Source
  inspection now identifies the extra right-side space: only the Auto Caption
  action adds `.frame(maxWidth: 220)` after the shared button, creating a
  transparent wrapper that stops its visible edge before the common trailing
  edge. Remove that wrapper while retaining the shared popup inset and minimum
  hit target. The
  current Korean catalog incorrectly renders `컷분석 시작`; correct its authored
  source in `Language/screens/video_analysis.json` to `컷 분석 시작` and
  regenerate the localization outputs instead of editing generated strings or
  hard-coding Swift. Add iPad, compact, Dynamic Type, enabled/disabled/loading,
  localization and three-button visual-contract regressions.

# Unified subtitle-style, Auto Caption and Settings menu layout

- [ ] `UI8S4Q2K7M` + `SG9M4Q2K7P` Make the title baseline, title-to-tab vertical
  gap and first tab-row position identical across Subtitle Style, Auto Caption
  and Settings. The latest observed defect is that Subtitle Style's `자막 스타일`
  title has a different gap above its tab menu than the other two screens, so
  first capture and compare the rendered frames and trace the exact divergent
  owner among the outer stack spacing, title padding, tab-strip padding and any
  conditional description placeholder. Use one existing semantic layout value
  or shared owner for the proven gap; do not hide the mismatch with per-screen
  negative offsets. Remove the explanatory text below `자동 자막` as previously
  requested, preserve existing menu actions and theme behavior, and add iPad,
  compact, Dynamic Type and title-to-first-tab geometry regressions.

# Borderless standard popup tab menu

- [ ] `PM9K4Q2V7X` Use the Auto Caption popup's top tab menu as the single
  standard menu style for Auto Caption, Settings and Subtitle Style, with no
  outline surrounding the complete tab group. Current source already routes
  all three through `CompactPopupSegmentedControl`; the visible enclosing line
  is produced centrally by its final rounded-rectangle
  `subtleControlStroke` overlay. Remove that group-level stroke from the shared
  component rather than masking it independently in each popup, so the three
  menus remain identical by construction.

  Preserve the shared subtle menu background, selected-tab fill and text
  treatment, corner radius, spacing, minimum hit targets, premium badges, Auto
  Caption per-tab progress bars, accessibility identifiers and tab actions.
  Do not remove the selected state, popup-panel outer chrome or borders that
  belong to controls and cards inside a tab. Keep the separate title/tab
  geometry work in `UI8S4Q2K7M` + `SG9M4Q2K7P` intact and execute these visual
  items together where they touch the same popup surfaces.

  Update focused shared-popup/source tests to prove all three popups consume
  the same borderless control and that no per-screen replacement stroke is
  added. Add rendered iPad/compact, light/dark/white-mode and Dynamic Type
  comparisons for selected/unselected states, premium badge and Auto Caption
  progress. Run the localization catalog check even though no new shipping
  copy is expected, and classify physical touch/layout observation separately
  from source and test evidence.

# Borderless Auto Caption tab content

- [ ] `SB8T4M2Q9V` Remove the visible outline from every STT model row and its
  Download/Update, Cancel and Delete action buttons in `Auto Caption > Auto
  Caption`. Current `STTManagedModelRow` draws one rounded-rectangle stroke
  around the complete row and another stroke around each action button, so the
  model list reads as nested bordered buttons. Remove those strokes at the
  shared owner rather than masking them in the popup. Preserve row background,
  selected fill, STT1/STT2 badge, download-progress fill, destructive color,
  disabled/busy opacity, rounded shape, hit targets and every model lifecycle
  action; the retained fill and badge must continue to make selection explicit
  without a selected-row border. Because Speaker Recognition reuses the same
  model-row component for engine selection, verify that shared border removal
  also matches `PB8T4M2Q9V` and does not affect any unrelated component.

- [ ] `PB8T4M2Q9V` Remove the outer card/menu strokes inside the VAD, Cut
  Analysis and Speaker Recognition tabs. Current `presetRow`, shared
  `settingToggleRow`, `precisionRow`, speaker-count/learning rows and the shared
  engine rows add a one-point palette border after their background and rounded
  clipping. Delete only these listed tab-content outlines while preserving the
  fills, corner radii, spacing, toggles, numeric values, +/- controls, progress,
  enablement, start actions and runtime settings. This follow-up supersedes
  `PM9K4Q2V7X` only where that earlier item protected borders inside these three
  tabs; the popup's outer chrome, top segmented-menu selected fill, semantic
  STT slot badge, progress indicators and other tabs remain unchanged.

  Execute both items in the shared row/card owners so STT, VAD, Cut Analysis
  and Speaker Recognition cannot drift. Add source and rendered assertions for
  absence of the specified outlines and unchanged selected/disabled/download/
  progress states across dark, light/white, compact iPhone and iPad layouts;
  classify physical appearance and touch behavior separately from source/tests.

# Unified Text, Border and Shadow subtitle-style menu

- [ ] `SS9T4M2Q8A` Fold the current top-level Effect tab into the Text tab so
  the Subtitle Style popup exposes one Text menu with an inner segmented order
  of exactly `Text | Border | Shadow`. Current structure splits
  `textControls` into top-level `.text`, while top-level `.effect` mounts a
  second `SubtitleStyleEffectTab` containing only `.border` and `.shadow`;
  this duplicates navigation ownership for three settings that all style the
  subtitle glyph. Remove Effect from the top-level tab strip and make Text the
  single owner of one inner selection state: Text shows the existing font,
  size, alignment, spacing, position, bold and color controls; Border and
  Shadow reuse their current control trees without changing bindings, ranges,
  enablement or preview behavior. Keep Background, Speaker and every export/
  footer action in their current relative positions, default to the inner Text
  section, and preserve draft/apply/cancel, preset, project reopen, preview and
  burned/subtitle-only export parity. Reuse the existing localized Text,
  Border and Shadow titles, remove the Effect title only if it becomes truly
  orphaned, and update Help screenshot forcing so legacy `effect` capture
  requests resolve deterministically to the unified Text menu instead of
  failing. Add exact top-level/inner order, state retention while switching
  tabs, compact/iPad, Dynamic Type, localization, accessibility and
  preview/export parity regressions; classify the physical menu flow separately
  from source/test evidence.

# User-imported fonts in subtitle preview and output

- [ ] `CF9G4M2Q8B` Complete and prove the existing `Text > Font > Add` flow so
  tapping Add presents the system document browser, accepts a user-selected
  `.ttf` or `.otf`, immediately selects it, renders subtitle preview with its
  real PostScript face, and uses the same face in burned and subtitle-only
  video output. The owner's duplicate physical failure report `FI9K4M2Q7V`
  confirms the Add button is visible but the browser itself does not appear.
  Current source does set `isCustomFontImporterPresented = true`, but mounts the
  font importer as the second of two separate `.fileImporter` presentation
  modifiers on the same outer subtitle-style popup, after the avatar importer;
  current tests exercise the store and assert source text only, so they cannot
  prove which presenter owns the real tap. Treat competing presentation hosts,
  popup recreation/state loss and scene presenter availability as hypotheses:
  on the physical failing device first record the button callback, importer
  binding transition and attempted presentation, then use one explicit
  popup-owned import route (shared typed importer state or a narrow system
  document-picker presenter) if that distinguishes the collision. Do not add a
  third presentation wrapper or keep source-only tests as proof of the fix.

  The owner's format-specific follow-up `FT8T3K9Q2M` reports that `.otf`
  import succeeds while `.ttf` import fails. Current source already resolves
  `.ttf` to `public.truetype-ttf-font`, admits `ttf` in the store extension
  allowlist and has a Geneva `.ttf` store test, so changing the extension list
  alone is not a supported diagnosis. Reproduce with the exact failing file, a
  redistribution-safe known-good static TrueType fixture and an OpenType
  control, then distinguish document-picker return, security-scoped byte read,
  `CGFont` decode/name extraction, destination copy and CoreText registration
  using the surfaced stage plus CoreText domain/code. Fix only the measured
  failing seam; never report success or persist/select the face after a failed
  decode or registration. Add real-file `.ttf`/`.otf`, uppercase-extension,
  duplicate PostScript-name and relaunch-registration coverage, and keep
  variable/collection font support outside the promise unless the selected
  failing file proves that format is required and iOS CoreText supports it.

  The storage requirement `FC8T4M2Q9V` makes every successful import an
  app-owned copy: read the selected provider URL only during import, copy the
  font atomically into `Application Support/Taption/Fonts`, and register and
  relaunch exclusively from that internal copy without retaining a dependency
  on the original URL or security-scoped bookmark. After success, deleting,
  moving or renaming the user's source file must not affect preview, project
  reopen or either video-output path. Extend focused coverage to delete the
  external source immediately after import, reset the in-process cache and
  prove registration plus rendering from the internal file; failed copies must
  leave neither a manifest entry nor a partial internal font.

  The library-management follow-up `FD8T4M2Q9V` requires a trailing trash icon
  on each user-imported font row so that face can be removed from the app;
  built-in and System rows must never expose deletion. The current row is one
  full-width selection button and the store has no explicit delete operation,
  so add a distinct minimum-hit-target delete control without making its tap
  select the font, remove both its manifest entry and app-owned font file as
  one consistent store operation, then refresh the list immediately. If the
  deleted face is selected by the open main or speaker-prefix draft, switch
  that reference to the catalog default before the input callback returns so
  preview and later save cannot retain a hidden selection; other persisted
  references must use the existing honest unavailable/fallback path. Provide
  localized accessibility and failure text, keep the row open on failure, and
  never claim deletion while either the manifest or owned file remains in an
  inconsistent visible state. Add imported-versus-built-in icon visibility,
  delete-without-selecting, active-selection fallback, internal-file removal,
  relaunch absence, failure rollback and VoiceOver coverage.

  The overflow follow-up `FL8T4M2Q9V` requires the font picker to keep every
  built-in and imported face available and become vertically scrollable when
  the rows exceed the popup viewport. Current source already wraps its lazy
  rows in `ScrollView(.vertical)`, so treat this as a rendered interaction gate
  rather than adding a second scroller: populate enough faces to overflow on
  compact iPhone and iPad layouts, prove drag scrolling reaches and selects the
  final row, and prove scrolling alone changes neither selection nor draft.
  Keep the imported-font trash control reachable without stealing the scroll
  gesture, and preserve the fixed popup/footer geometry and VoiceOver traversal.

  The follow-up request `FP9K4M2Q7V` also requires every successfully imported
  face to appear immediately in the font list and after relaunch, and requires
  each font name to be drawn with that font itself: `Apple SD Gothic Neo` in
  Apple SD Gothic Neo, every built-in family in its own face, and each imported
  display name in its exact registered PostScript face. The current main and
  speaker-prefix selectors use SwiftUI `Menu` string actions plus a parent
  `.system` font, so all rows and the closed selected label render in the same
  system typeface even though the underlying catalog already appends imported
  faces. Replace only the font selector presentation with one shared,
  theme-backed scrollable font-list popup whose row labels are real `Text`
  views using `SubtitleStyleFontCatalog.presentationFontName`; a system `Menu`
  action-title list cannot be accepted unless rendered evidence proves it
  preserves a distinct font per row. Render `System` with the actual system
  font, use the exact non-synthesized imported face for its row, show the closed
  selector label in the selected face, and keep a plain localized accessibility
  label/value independent of visual glyph support. Selection must not change
  merely from opening/scrolling the list. Missing or failed registrations must
  show the existing honest unavailable/error state instead of silently
  previewing a fallback as if it were the named font. Add built-in/imported/
  relaunch/order/deduplication, per-row face identity, selected-label, missing
  glyph/registration failure, scrolling, compact layout and VoiceOver tests;
  require physical iPhone/iPad proof that every visibly different test face is
  both listed and rendered distinctly. Integrate the main and prefix selectors
  through the closest shared font-row presentation owner without changing any
  other subtitle-style menu.

  This is not a net-new subsystem: current source already mounts
  `fileImporter`, copies a security-scoped URL into
  `Application Support/Taption/Fonts`, registers it with
  `CTFontManagerRegisterFontsForURL(..., .process, ...)`, persists
  `library.json`, and resolves the stored PostScript name in the video renderer.
  The unproven gaps are end-to-end reachability, relaunch registration before
  every preview/export consumer, honest failure behavior when a face is missing
  or invalid, and pixel/metrics parity between preview and output. The Add guard
  is also fed by `isPremiumActive || speakerSettings.isUnlocked`, coupling font
  access to an unrelated speaker feature even though `customFontImport` itself
  is enabled; route visibility and activation from that feature's own access
  state without introducing a new paywall. GitHub source review confirms the
  native URL + process-registration approach in
  [SwiftMacTypes](https://github.com/MaddTheSane/SwiftMacTypes/blob/master/CoreTextAdditions/CTFontManagerAdditions.swift),
  the document-picker security-scope/copy boundary in
  [skip-kit](https://github.com/skiptools/skip-kit), and launch-time custom-font
  registration practice in MIT-licensed
  [FontKit](https://github.com/danielsaidi/FontKit); use these as references only
  and add no third-party dependency because Taption already owns the required
  native implementation. Keep imported font binaries app-local and do not
  silently embed or redistribute them in project/FCPXML/Luma assets; SRT cannot
  carry a font, while external project formats may only name the face and
  therefore require it on the receiving system. Localize every success,
  invalid-file, missing-name and registration error instead of surfacing the
  current hard-coded English store descriptions. Add a provenance-recorded,
  redistribution-safe font fixture and focused import/deduplication, relaunch,
  save/reopen, missing-file fallback, preview glyph/metrics, burned-video and
  subtitle-only-video parity tests. Execute its Text-menu wiring together with
  `SS9T4M2Q8A` to avoid duplicate edits, while keeping project font embedding or
  cross-device font transfer outside this request unless separately approved;
  classify source/test, install/readback and physical picker/preview/export
  observation as separate evidence.

# Remove duplicate avatar-pack import entry

- [ ] `AP8T4M2Q9V` Remove the direct `Import Character Pack` / `캐릭터 팩
  가져오기` button from `Subtitle Style > Speaker > Avatar`. The same action
  already exists inside `More Avatars`, so the top-level button duplicates one
  importer and crowds the avatar row. Keep `More Avatars` and its nested import
  button, selected-speaker routing, Files/Photos source chooser, imported-pack
  library and all import behavior unchanged. Do not delete the localized import
  title because the retained nested action still consumes it. Update focused
  source/layout/accessibility coverage to prove the speaker row exposes only
  `More Avatars` while the nested library still exposes and completes character
  pack import on compact iPhone and iPad.

# Avatar reference-template save browser

- [ ] `AT9G4M2Q8E` Fix `Subtitle Style > Speaker > More Avatars > Download
  Template` so one tap always presents the system Files destination browser and
  saving creates the 1800 × 1800 PNG at the chosen location. Physical behavior
  currently reports no visible response. Source already generates
  `SpeakerAvatarReferenceTemplate.pngData()`, replaces a non-optional
  `SpeakerAvatarReferenceTemplateDocument`, sets
  `isAvatarReferenceTemplateExporterPresented = true`, and mounts
  `.fileExporter` on the outer `SubtitleStylePopupView`; existing tests prove
  only that these declarations exist and that independently generated template
  pixels are valid, not that the nested More Avatars tap reaches a live system
  presenter. Reproduce first and distinguish: button gesture interception,
  PNG generation returning nil, document replacement plus presentation in one
  SwiftUI update being dropped, and the inner avatar overlay requesting an
  exporter owned by an inactive outer presentation layer. Use the cheapest
  temporary measurements for action receipt, generated byte count/hash,
  exporter flag transition, active overlay identity and Files picker appearance,
  then remove the measurements after the cause is isolated. Keep one stable,
  visible presentation owner for the prepared non-empty document and issue the
  presentation only after that owner has received the payload; do not add a
  second save implementation or write directly to an assumed folder. Preserve
  the selected speaker, More Avatars overlay and subtitle-style draft across
  save or cancel, treat user cancellation as a quiet no-op, and retain the
  localized generation/export error path for real failures. Add action-to-picker
  state tests plus a real UI flow that taps
  `button.subtitle_style.speaker_avatar.download_template` and observes the
  system document picker, then verify the saved file's default name, PNG type,
  byte equality/hash, 1800 × 1800 dimensions, alpha and guide geometry. Keep
  source/test, installation/readback, picker appearance and physical file
  existence/readback as separate evidence; do not use TestFlight without
  separate approval.

# Policy-driven subtitle-style sliders

- [ ] `SL9G4M2Q8C`, `PS9G4M2Q8D` Replace every Subtitle Style stepper instance for Line
  Spacing, Text Height, Border Width, Shadow X, Shadow Y, Background Opacity,
  Background Corner, Background Margin, Background Height and manual Background
  Width with the existing slider presentation, including every remaining
  `Speaker > Prefix > Style` `-`/`+` row. That nested style currently still
  uses `stepperRow` for Border Width, Shadow X/Y, Background Opacity,
  Background Corner and Background Margin; convert all six to sliders, while
  retaining its Font Size row because that row is already a slider.
  The current main controls use `stepperRow` with UI-local ranges (`0...50`,
  `-720...720`, `0...20`, `-20...20`, `0...100`, `0...80` and `0...320`)
  while normalization and prefix-style models separately repeat their own
  bounds; this prevents automatic min/max propagation and permits UI/algorithm
  drift. The prefix controls' min/max must be exactly the corresponding main
  Subtitle Style min/max by referencing the same descriptors, not parallel
  `SubtitlePrefixStyle.supported*Range` constants. Establish one typed
  range-and-step descriptor per style property at
  the owning settings/render policy, and make Slider bounds, endpoint text,
  binding clamping, normalization, accessibility values and export input all
  consume the same resolved descriptor. Resolve geometry-sensitive bounds from
  the canonical subtitle reference/output geometry rather than device-specific
  persisted values, so iPad/iPhone layout may resize the track without changing
  a project's saved style or cross-device output. Preserve the current discrete
  granularity unless the owning algorithm requires another value: Line Spacing,
  Border Width, Shadow X/Y and Background Corner currently step by 1; Text
  Height by 5; Background Opacity by 5; Background Margin by 2; Background
  Height/Width by 10. Keep Background Width's existing Manual/Fit behavior and
  show its slider only in Manual mode. Reuse Subtitle Style's shared
  `sliderRow` instead of globally converting unrelated steppers, and give its
  min/max labels the same one-step tap, bound-disable and synchronous-publication
  contract queued in `SL9T4M2Q7P` without duplicating the interaction policy.
  Preserve live preview, draft/apply/cancel, preset/save/reopen, disabled
  background/shadow states and preview/burned/subtitle-only export parity. Add
  focused descriptor single-source, lower/upper bound, step, rapid drag/tap,
  prefix override, manual/fit, iPad/iPhone/Dynamic Type, accessibility and
  preview/export geometry regressions; classify physical slider gestures
  separately from source/test and install/readback evidence.

# Direct subtitle-preview option toggles

- [ ] `PV9G4M2Q8F`, `PV9A4Q2K7M` Replace the two popup `Menu` controls in `Subtitle Style >
  Speaker` preview with direct one-tap toggle buttons and add Background Fit as
  a third direct toggle in the preview's top-leading control group. Render the
  live state exactly as `Icon Alignment: On/Off`, `SRT Color Tags: On/Off` and
  `Background Fit: Auto/Manual`; only the value word `On` or `Auto` uses the
  theme's semantic red, while the title, punctuation and `Off` or `Manual` use
  the normal preview-control text color. A tap must toggle the corresponding
  draft state synchronously and update both its visible value and live preview
  before the input callback returns, without opening a popup, menu or
  confirmation. Preserve the Subtitle Style transaction: Save persists the
  current draft and Cancel restores the opening state rather than letting one
  preview toggle bypass the popup's existing commit owner. Icon Alignment maps
  directly between `.off` and `.longestLine`; SRT Color Tags must continue to
  update `draft.usesSpeakerColorTags` and `draftSubtitleSaveFormat` together.
  Move the current Background tab's Fit/Manual selector out of that tab and
  remove only that duplicate selector. For behavior parity, map `Auto` to the
  existing content-fit behavior currently displayed as `Fit` (stored under the
  misleading `.manual` case) and `Manual` to the existing fixed-percentage
  behavior currently displayed as `Manual` (stored under `.fit`); do not swap
  their algorithms, presets, saved raw values or export meaning while changing
  the presentation. Keep the background enable toggle and conditional
  width/preset controls in the Background section. Replace the current menu
  helper and `menu.*` accessibility identities with a shared direct-toggle
  button that exposes localized label, current value, toggle trait and hint,
  preserves a 44-point hit target, uses no literal red, and lays out all three
  controls at the preview's upper-left without covering the subtitle at compact
  width or Dynamic Type. Author the new state-form Korean copy (`켜짐`, `꺼짐`,
  `배경 맞춤`, `자동`, `수동`) from the English source in
  `Language/screens/subtitle_style.json` and regenerate outputs; do not hard-code
  it in Swift. Add exact order, no-menu presentation, one-tap state transition,
  red-value-only, disabled-speaker, background-off, Save/Cancel, preset/reopen,
  compact/iPad/RTL/Dynamic Type, accessibility and preview/export parity tests,
  then verify physical tap/state feedback separately from source/test and
  install/readback evidence.

  `PV9A4Q2K7M` tightens the three-button geometry requested for the Speaker
  preview. The current row gives every child an independent flexible width,
  while each button combines a 30-point visible frame with a separate minimum
  touch height; therefore one owner does not currently guarantee identical
  visible width, visible height, hit frame or edge alignment. Lay out Icon
  Alignment, SRT Color Tags and Background Fit in that exact order as one
  non-wrapping row whose three buttons have the same visible width and height,
  the same hit-frame height of at least the shared minimum touch target, and
  equal gaps. Derive each width from the preview's usable width after its
  existing content insets and two shared gaps instead of stacking competing
  child `maxWidth` rules, and use a single button height rather than split
  visible/minimum-height geometry. Fix the group origin to the preview frame's
  physical top-left corner: localization may retain its normal text direction,
  but RTL must not move the group to the right, recenter it or reverse the
  requested control order. Keep each label on one line with the existing
  scaling behavior; do not wrap, stack, scroll or cover the subtitle on compact
  preview sizes. Preserve all toggle actions, semantic colors, disabled states,
  Save/Cancel ownership and preview/export behavior. Add focused assertions for
  equal button bounds and hit frames, equal inter-button gaps, exact physical
  top-left origin and stable order across iPad/iPhone, compact width, Dynamic
  Type and RTL, plus separate physical-device evidence for the rendered layout.

# Clip Edit and transition-property special-button icons

- [ ] `CI9G4M2Q8G` Keep SF Symbol `slider.horizontal.3` for Edit Selected Clip
  Transition in the trackpad special area's bottom row. It communicates the
  transition editor's effect, duration and audio properties more clearly than
  the former `rectangle.split.2x1` pane glyph and resolves in the installed
  Xcode 26.6 symbol catalog. The earlier `rectangle.2.swap` request for the
  first button is superseded by `CI8T5M2Q7N` because that mode is now Clip Edit,
  not reorder-only. Preserve button position, glyph weight, theme colors,
  enabled/disabled opacity, 44-point hit region, accessibility identity/label,
  diagnostics action and callback. Update focused symbol assertions and verify
  the transition action independently on iPhone and iPad.

- [ ] `CI8T5M2Q7N` Replace the first trackpad special-row button's current
  `rectangle.2.swap` icon with a compact Clip Edit glyph: a film-strip base with
  a small pencil badge at its lower-right. The localized title already says
  `Clip Edit / 클립 편집`, while the swap arrows still communicate movement
  only and omit the mode's selection, staged deletion and other editing
  actions. Compose the existing `film` and `pencil` SF Symbols inside one fixed
  icon frame so the meaning is explicit without introducing an external asset;
  do not use scissors, which already mean clip slicing, or a trash-only glyph,
  which would reduce the mode to deletion.

  Change presentation only: retain `button.trackpad.clip_reorder.begin`, the
  localized Clip Edit accessibility label, internal `clip_reorder_begin`
  diagnostic/action names, enabled/disabled rules, callback, button cell, hit
  target, color and baseline rendered size. Do not apply the separate 10%
  enlargement from `SI8T4M2Q9V` to this control. Add focused icon-composition,
  clipping, disabled-state and non-confusion assertions across every theme,
  compact iPhone and iPad, then verify the glyph and entry action separately
  from Clip Edit behavior.

# Unified editor top-rail control spacing

- [ ] `SP9G4M2Q7R` Make every red-line-indicated horizontal gap in the supplied
  frame visually identical: speaker-filter pill to Search, Search to subtitle
  Close, subtitle Close to the center split divider, the divider to Canvas,
  and Canvas to Adjust. The current rail composes independent owners:
  `subtitleEditorTopActions` uses `HStack(spacing: 4)` while Search and Close
  reserve 44-point layout frames around smaller circular chrome, and the video
  leading group uses `HStack(spacing: 2)` plus separate 8/10-point leading
  padding. Those hit-frame insets and unrelated stack values produce unequal
  visible-edge gaps even when the controls remain centered. Resolve one shared
  semantic outer-gap metric from rendered control bounds, including equal
  clearance on both sides of the split divider, without changing each
  control's internal icon/text spacing, width, action, state or alignment.
  Preserve every 44-point minimum touch target by allowing hit regions to
  extend independently of visual layout, and prevent overlapping hit targets
  from changing tap ownership. Add regular/compact, iPad/iPhone, localization,
  enabled/disabled Adjust and visual-bound/hit-bound geometry regressions, then
  compare a physical screenshot against the supplied frame separately from
  source/test evidence.

# Clip the subtitle/video divider to the upper content frames

- [ ] `DV9G4M2Q7T` Remove every visible vertical divider pixel from the circled
  top reserved/header area. The subtitle/video divider must begin exactly at
  the top edge of the subtitle-editor and video content frames below the shared
  menu chrome, and end exactly at the bottom edge of that paired upper-panel
  frame; it must not extend into the header above or the timeline below. The
  current `EditorPanelBoundaryLayer` already intends to offset its divider by
  `topReservedHeight + topMenuBarHeight`, so the supplied physical frame points
  to a competing pixel owner or coordinate mismatch rather than proving that
  rectangle alone is wrong. Distinguish the divider rectangle from the exposed
  `splitHandleReservedWidth` channel, adjacent panel background seams and the
  menu rail's negative reserved-height offset before editing. Establish one
  clipped boundary owner using the actual rendered subtitle/video body
  intersection, and fill the header channel with the same uninterrupted top-
  rail background instead of a divider color. Preserve the split width,
  subtitle scrollbar, panel resize L-handle geometry/hit target and all menu
  controls. Add nonzero reserved-height, resized-panel, regular/compact,
  light/dark and exact start/end-pixel regressions, then verify the absence of
  the circled line and the retained body-only divider on a physical iPad
  separately from source/test evidence.

# Subtitle time-format row placement

- [ ] `ST9L4M2Q7P` In Settings > Display, move the existing Subtitle Time
  Format row directly below the Time/Frame Widget row and make its segmented
  control width identical to the row above. The current layout places
  `subtitleTimeFormatRow` in `displaySubtitleSection` while
  `timeFrameWidgetToggle` is in `displayAppearanceSection`, and their explicit
  maximum control widths have drifted to `210` and `260` respectively. Keep
  the existing options, localization, persistence and time/frame rendering
  behavior unchanged; establish one shared width contract for these two rows
  and add focused ordering and equal-width layout regressions for iPad,
  compact width and Dynamic Type.

# Trackpad sensitivity multiplier-only display

- [ ] `TS9M4Q2K7P`, `TS9W4Q2K7A` In Settings > Controls, keep the existing persisted
  `-32...+32` sensitivity step domain and its piecewise mapping unchanged, but
  present only the effective multiplier. Replace the slider endpoint labels
  `-32` and `+32` with `x0.01` and `x10.00`, and replace the adjacent combined
  text such as `+8.0 / 2.00x` with the multiplier alone using the same prefix
  format, for example `x2.00` (`x1.00` at the default). The current cause is
  presentation leakage: `trackpadHorizontalSensitivityRow` binds its endpoint
  labels directly to the internal step range, while
  `trackpadHorizontalSensitivityDisplayValue` concatenates the raw signed step
  with a suffix-form multiplier. Change only these presentation adapters and
  matching accessibility value; do not alter persistence, slider granularity,
  multiplier checkpoints, trackpad direction, gesture behavior or 240Hz input
  work. Reuse the current localized title/detail keys because no new prose is
  introduced, and add endpoint, default, intermediate, iPad/compact and
  accessibility formatting regressions.

  `TS9W4Q2K7A` additionally aligns the Trackpad Horizontal Sensitivity slider
  and its current-value badge with the other slider rows in the Controls tab.
  The shared `sliderValueRow` currently gives every slider only
  `maxWidth: 140`, while callers independently request value-badge widths of
  50, 54, 58 or, for Trackpad Horizontal Sensitivity alone, 125 points. The
  oversized 125-point badge changes the flexible row allocation and shifts the
  trackpad slider's leading/trailing edges away from the vertical columns made
  by adjacent sliders.

  Establish one Controls-tab column metric for the slider width and one for the
  current-value badge, using the existing adjacent-row geometry that can fit
  the longest multiplier `x10.00`; apply those same exact widths to Magnet
  Snapping Strength, Trackpad Horizontal Sensitivity, Trackpad Detail Search
  Rate, Fast Search Maximum Rate and Zoom Window Duration. Do not solve the
  alignment with row-specific padding, offsets or spacer changes. Keep the
  min/max one-step buttons, labels, card bounds, value formatting, persistence,
  gesture sensitivity and accessibility behavior unchanged. Add geometry tests
  asserting identical slider and badge minX/maxX across all five vertically
  stacked rows at regular and compact widths and Dynamic Type sizes, plus a
  physical Settings-screen check separate from source/test evidence.

# Slider endpoint one-step controls

- [ ] `SL9T4M2Q7P` Make every min/max label owned by the shared Settings
  `sliderValueRow` an interactive one-step control without changing its rendered
  text or layout: tapping the left/min label decreases the bound value by one
  slider-defined `step`, and tapping the right/max label increases it by one
  `step`. “One point” means one discrete step already supplied by each row
  (`1`, `0.5`, `0.1` or `0.05` as applicable), not an unconditional numeric
  `1.0`; clamp synchronously to the row's closed range, disable the matching
  direction at its bound, and route the mutation through the existing binding
  so normalization and persistence stay single-owned. The current cause is
  that both endpoint labels are inert `Text` views even though the common row
  already owns the range and step. Convert them to plain-style hit targets with
  unchanged geometry, adequate touch area and localized accessibility
  decrement/increment semantics. Do not make a label jump directly to its
  endpoint and do not alter slider drag behavior. Cover every current shared
  row, lower/upper clamping, rapid/repeated taps, disabled rows, iPad/compact
  layout, Dynamic Type and VoiceOver; verify each tap publishes the displayed
  value before the callback returns.

# Restore the red duration zoom button

- [ ] `ZR9M4Q2K7P` Supersede and cancel the earlier rounded-triangle request
  `TW9R4M2Q7P`. Restore the duration zoom preset button (shown as `8s`) to its
  prior red-accent text-button appearance: remove the inner rounded-triangle
  outline and vertically recenter the duration text inside the unchanged outer
  button. Current source opts both `VideoTimelinePanels` and
  `TimelineLandscapeEditingFrameControls` into `showsRoundedTriangle: true`,
  while `SegmentTextToolButton` conditionally draws `SegmentRoundedTriangle`
  and offsets its text downward. Remove those opt-ins and delete the triangle
  parameter/shape only when the source search proves no remaining consumer;
  do not add a replacement glyph or alter the adjacent percentage-fit button.
  Apply the same restored presentation to iPad, compact/phone and landscape
  surfaces while preserving button dimensions, hit target, red
  `timelineFitDurationAccent`, duration value, action, accessibility identity
  and all zoom/frame behavior. From this request onward, product discussion and
  user-visible Help call this control the `red zoom button` / `빨강색 줌 버튼`.
  Update `Language/screens/settings.json` through the localization pipeline so
  the English/Korean duration-setting detail no longer says triangle; do not
  mass-rename stable internal `triangleZoomScale`, test-probe or telemetry
  identifiers because their mathematical/event meaning is unchanged. Update
  the focused visual/help expectations to require centered duration text with
  no inner triangle across supported values, themes and layouts, then confirm
  the real red button and touch action separately on the physical device.

# Stable subtitle-arrow visibility during red-zoom pan

- [ ] `AF9T4M2Q7P` The supplied 1.837-second screen recording is physical
  visual evidence that subtitle-segment boundary arrows flash while the
  timeline is dragged horizontally at the red zoom preset; it does not
  by itself identify which render owner toggles them. Reproduce with the same
  project and distinguish (a) width-threshold recomputation, (b) visible-window
  node admission/culling and (c) SwiftUI/retained-vector ownership handoff.
  During an offset-only pan, resolve each segment's arrow state once from its
  full, frame-domain segment geometry and keep that state deterministic across
  every input frame: selected segments remain on under the existing exterior
  placement rule, while unselected segments remain on or off according to the
  existing width/neighbor contract until zoom, document geometry or selection
  actually changes. Feed the same resolved state to visible pixels and hit
  targets so no arrow disappears, duplicates or changes interactivity during
  left/right drag. Preserve exact pan, playhead, subtitle, selection and trim
  behavior. Add offset-invariance, viewport-edge admission, owner-parity and
  duration-preset threshold regressions, then verify a continuous physical drag at
  120 Hz separately from source/test evidence.

# Hide source-position arrows during subtitle-segment adjustment

- [ ] `SA8T5M2Q7N` While a subtitle segment or one of its boundaries is being
  adjusted, do not render or hit-test duplicate boundary arrows at that
  segment's pre-gesture position. The current presentation has retained-vector,
  SwiftUI fallback and active-handle owners, and the product contract still
  permits an original-position boundary ghost; without one explicit transient
  arrow-ownership rule, canonical arrows can remain at the source geometry
  while the live block or boundary has already moved.

  During a whole-segment move, show both arrows only on the live moving
  segment. During a single-edge trim, show the dragged arrow only at its live
  boundary; the opposite arrow may remain because its unchanged boundary is
  still the current position, but no second copy may remain at the dragged
  edge's original frame. Apply the same rule to attached/shared seams,
  exterior-arrow placement, edit mode, normal mode, retained-vector rendering,
  SwiftUI fallback and dense-LOD presentation. Move the interactive hit target
  with the visible arrow so the old location has neither pixels nor an
  invisible drag target. Preserve the existing original-position body ghost
  and red dashed guide unless separately requested; this change removes only
  stale arrows. Cancel and interruption restore the canonical arrows in the
  same callback, while release keeps only the committed-position arrows with
  no one-frame flash.

  Update `SUBTITLE_SEGMENT_UX_SCENARIO.md` so its top-level chrome contract
  names live-position arrows only. Add focused start/end trim, whole move,
  attached seam, snap, return-to-source, cancel/release, retained/fallback,
  dense/regular zoom, edit/normal mode, pixel-owner and hit-routing tests plus
  simulator motion proof. Keep exact frame, selection, diamond, guide, ghost,
  Undo and save behavior unchanged; integrate with `AF9T4M2Q7P` without
  restoring pan-time arrow flicker, and do not run XCUITest.

# Distinct front and rear playhead-knob colors

- [ ] `PH9C4M2Q7U` Give the larger outer/rear selection bean highlighted in the
  supplied frame a visibly different color from the front `빨콩` in every
  theme and on both light and dark surfaces. The renderer currently fills both
  the front grip and `showsRestingSelectionBean` with the same
  `searchModeAccent`, even though `TaptionThemeKit` and `EditorChromePalette`
  already expose separate `playheadFrontKnob` and `playheadRearKnob` semantic
  roles. Route the front grip and its outer/rear bean through their respective
  existing roles, preserving the established search-mode/interaction-state
  meaning while guaranteeing that the two simultaneously visible fills never
  resolve to the same or visually indistinguishable color. Apply the rear role
  to its shadow/stroke treatment as needed so the outer silhouette remains
  legible instead of reading as a thicker red knob. Do not change either
  shape, size, shared center X, z-order, opacity lifecycle, slice/delete state,
  touch target or gesture behavior. Add all-theme light/dark role-distinction,
  normal/fast/precise shape-state and overlap rendering regressions, then
  verify the two colors in a physical iPad frame separately from source/test
  evidence.

# Project and File bottom-menu icon remap

- [ ] `MI9P4D2Q7R` In the shared bottom-menu icon catalog, change Project
  (`.openProject`, currently `rectangle.stack.badge.play`) to the outline folder
  icon and change File (`.openFiles`, currently `folder`) to the outline
  document/paper icon shown by the requested semantic mapping. The current
  catalog assigns the folder metaphor to File and a media-stack metaphor to
  Project, so the two visible meanings do not match the supplied frame and
  owner request. Change only `BottomMenuIconCatalog` descriptors and their
  presentation expectations; preserve action order, labels, accessibility IDs,
  selection/progress styling, routes and popup behavior. Apply the same mapping
  to iPad and iPhone through the existing shared catalog and verify default,
  selected, disabled, light/dark and compact rendering.

# Equal optical spacing for the iPad bottom menu

- [ ] `BM9G4M2Q7S` Make every circled gap in the supplied iPad frame visually
  identical: the leading screen edge to Home, every adjacent icon inside the
  left group, every adjacent icon inside the right group, and Help to the
  trailing screen edge. Keep the intentional large flexible gap between the
  left and right groups unchanged. The current `PadBottomMenuBarView` gives
  both groups `HStack(spacing: 14)` and the band 24-point horizontal padding,
  while `BottomMenuTextLabel` reserves a 44-point minimum layout width around
  SF Symbols whose actual drawn widths differ. Equal slot spacing therefore
  does not produce equal visible icon-edge gaps, and the outer gaps use another
  value. Resolve one shared optical-gap metric from the rendered glyph bounds
  and use it for every marked internal and outer interval. Preserve icon size,
  vertical alignment, order, actions, selected underline, progress/state
  rendering and the full 44-point minimum hit target; keep hit regions
  deterministic and non-overlapping even when their visible glyph frames are
  independently spaced. Scope the layout change to the iPad full bottom menu;
  do not alter the iPhone tab bar or the large center separation. Add exact
  glyph-bound, outer-inset, light/dark, selected/disabled and hit-ownership
  regressions, then compare a physical iPad screenshot against the supplied
  frame separately from source/test evidence.

# Voice input without a touch-widget popup

- [ ] `VD9T4M2Q7P` + `VP9H4M2Q7P` Pressing the bottom Voice icon must not show
  `VoiceInputSpeechPanelView` or any replacement popup/menu on the touchpad;
  the complete touchpad remains available for its existing drag navigation.
  The current direct-Voice route creates a speech session and
  `voiceSurfaceState.showsSpeechPanel` then mounts that panel as a full-area
  overlay on `trackpadMainArea`, which both violates the new presentation
  request and can intercept the underlying `TimelineTrackpadView` gesture.
  Remove this touch-widget popup presentation while preserving Voice mode,
  recording/session state, the existing special control column, exact frame
  navigation and all single/double/two-finger trackpad gestures. Do not invent
  or relocate a replacement panel. Before implementation, prove that the
  existing non-popup controls/lifecycle still provide every required
  start/stop/accept/cancel action; if accepting recognized content would become
  unreachable, ask the owner before changing that workflow. Cover every speech
  session phase, Voice re-tap exit, left/right control-column placement,
  iPad/iPhone and compact/landscape layouts, then verify the absence of the
  popup and actual physical drag separately from source/test and install
  evidence.

# Selected-subtitle Voice replacement lifecycle

- [ ] `VS9R4M2Q7P` Build on the popup-free Voice surface above so pressing
  Voice with a real selected subtitle starts recognition for that exact UUID.
  This is live dictation: the app listens while the owner speaks and displays
  each recognized partial immediately, not a record-first/transcribe-later
  workflow.
  The current session keeps `currentSubtitleText` and the live transcript as
  separate panel values, waits in review for explicit confirmation and has no
  one-second speech-inactivity endpoint; cancellation also only tears down the
  recognizer because the canonical subtitle has not been treated as a
  rollback-capable draft. Once the recognizer actually reaches `.listening`,
  clear only the selected subtitle's text as transient visible state and keep
  its exact start/end frames, duration, UUID, order, style and speaker data.
  Publish recognized partial text into that same selected block on every
  callback without writing the document, Undo or save state. End recognition
  after exactly 1.0 second of continuous verified voice inactivity, measured
  from entry into listening for initial silence and reset by each accepted
  speech update, then automatically commit the latest non-empty transcript
  once and exit Voice mode without a popup. A second Voice-icon tap during
  permission, listening or finalization cancels immediately, rejects late
  callbacks, restores the exact pre-session text and timing, and creates no
  document, Undo or save mutation; recognition failure/interruption follows
  the same rollback rule. Keep playback, selected-subtitle boundary-arrow
  length adjustment and attached/detached diamond adjustment enabled during
  Voice mode. Those geometry edits must continue through their existing
  frame-exact gesture paths, and the eventual text commit must retain the
  then-current adjusted frame range rather than restoring session-start
  geometry. Cover initial silence, silence reset after speech, repeated and
  late partials, empty results, cancel in every active phase, failure,
  interruption, stable target UUID, playback plus trim/diamond concurrency and
  one-commit semantics. Verify physical Voice start, automatic stop, re-tap
  cancel and concurrent controls separately from source/test, install and
  bundle-readback evidence.

# Save failure blocks Home navigation

- [ ] `PS8L4Q2K7M` Read the newest local physical-iPad app-container and iCloud
  logs for candidate `00.01.56 (157)` and reproduce the reported flow where a
  project save fails and the editor does not return Home. Correlate the save
  request/result, error presentation, dirty-project decision, navigation intent,
  modal/overlay ownership and callback ordering. Preserve the failed project and
  expose the save error, but ensure the explicit Home action reaches its defined
  failure policy instead of remaining stuck in the editor. Add focused save
  failure, retry, discard/cancel if applicable, repeated Home, callback-visibility
  and project-data preservation regressions, then repeat the physical flow and
  read back the resulting logs.

# Build 148 video-export thermal regression

- [ ] `EN18HOT148` The matching iCloud log proves build `148`, version
  `00.01.47`, SHA `deb68b6ee505`, and a `2,423,990 ms` 3840x2160 HEVC export
  using `com.apple.videotoolbox.videoencoder.hevc` with hardware enabled.
  Named stages total only about `780,847 ms`; roughly `1,643,143 ms` was
  unclassified writer-readiness waiting while pixel conversion alone consumed
  `121,941 ms`. The current renderer now records `writer_backpressure` around
  that wait. Repeat the same fixture/settings on physical iPad and classify
  elapsed time, peak memory and thermal behavior; simulator timing cannot close
  the reported heat regression.

# Encoded-video optimization physical gate

- [ ] `TE18ENGIN1` The Studio export path now adopts the first-party Taption
  Encoder performance boundary from private repository
  `yongyeonyu/taption-encoder` at
  `1fab2e446ce2d0f6a19774bc8c4568fe9226925a`: bounded asynchronous frame
  submission, source-frame-count scheduling and cooperative writer
  backpressure. Studio retains strict hardware confirmation, cancellation,
  color/HDR/alpha, audio, layered composition and project/frame ownership. The
  repository has no root license file, so provenance is recorded as same-owner
  first-party reuse. Build `151` passed a 640x360 physical-iPad HEVC export with
  the effective Apple hardware encoder, audio/duration/cancellation parity,
  nominal thermal state and all new stage keys. Its `831.5 MB` peak RSS and
  `8,937 ms` render time are not comparable to the missing 4K fixture. Require
  same-fixture physical-iPad parity, elapsed time, peak-memory and thermal
  evidence before accepting the migration.

- [ ] `GH18ENCOPT` The current GitHub revision/license audit and the narrow
  first-party VideoToolbox change are recorded under
  `.agents/skills/taption-validate-change/references/`. After an approved iPad
  install, run repeated same-fixture H.264, HEVC, HDR/10-bit and alpha exports;
  accept the optimization only if total or named-stage time improves without
  higher peak memory, thermal regression or pixel/color/alpha mismatch.

# Auto Caption power physical gate

- [ ] `BA8K4M2Q7W` Replace the current shared recognition/run power rule with
  stage-specific policy. `STT2 Cross-validation` has no battery or charger
  gate: do not show a battery prompt, disable its control, downgrade it or
  reject execution from `UIDevice.batteryState`, battery level or external
  power. Remove the current iPad `charging/full` requirement from both the menu
  availability reason and `WhisperRecognitionSTT2ExecutionPolicy`; keep its
  independent device-tier, memory and thermal safety gates. Battery state may
  remain an observational diagnostic only when the run already records a
  resource snapshot, and must not affect the STT2 decision or result.

  `Cut Analysis`/cut-boundary analysis must instead perform the power preflight
  before creating its scan task and may start only when the device reports
  `.charging` or `.full` (the existing `externalPower` route). `.unplugged`,
  `.unknown` and unknown future states are fail-closed: show localized guidance
  to connect a charger, create no cut-analysis job, do not clear existing cut
  boundaries or progress, and offer no Continue-on-Battery path. Apply the same
  gate to standalone Cut Analysis, the Cut Analysis stage inside the combined
  Auto Caption menu and automatic cut-boundary analysis invoked alongside
  STT1/STT2. In a combined run, recognition stages remain allowed; record Cut
  Analysis as not started with the explicit `external_power_required` reason
  instead of cancelling or misreporting the recognition result. Device-test
  automation may inject an explicit power snapshot, but production code must
  read the live route at the start boundary and recheck before a deferred scan
  begins.

  The existing `AutoCaptionPowerRunPolicy` currently allows recognition on
  battery after confirmation and merely clamps positive cut precision to zero,
  while the STT2 policy independently requires external power. That is the
  inverse of this contract. Split the decisions at their existing stage owners
  rather than adding a second global coordinator: STT2 selection/execution owns
  only STT2 resource eligibility, and `startVideoClipAnalysisDetection` owns
  the cut-analysis external-power authorization consumed by all callers. Add
  policy and UI tests for charging/full, unplugged, unknown, combined-stage
  continuation, zero-job refusal, unchanged boundaries/settings and removal of
  the STT2 power reason. Physically verify STT2 Cross-validation starts on
  battery without a power prompt, while every Cut Analysis entry refuses on
  battery/unknown and starts only after the charger is connected.

  Source and automated verification are complete for this contract: STT2 no
  longer consumes battery or charger state, every production Cut Analysis
  entry rechecks live external power before task creation, refusal preserves
  existing progress/boundaries, and combined recognition records
  `external_power_required` without cancelling recognition. Policy, direct
  owner, combined-run and UI regressions pass. Keep this item open only for the
  named physical battery/charger interaction gate.

- [ ] `VAD18MID50` and `VAD18DLMID` source work is complete: the completed STT1
  preview and final publication now use a verified DL boundary inside the two
  VAD lines first, otherwise their canonical integer-frame midpoint (`50:50`).
  Generic learned duration/CPS timing and exact-cut snapping remain final-only,
  and 78 focused/regression simulator tests pass. After an approved install,
  verify the shared boundary, persistence and DL/midpoint provenance on a real
  physical-iPad VAD gap.
- [ ] `AC18LOGBUG` The current source now routes an explicit speech-language
  setting as a hard pin and Automatic from the iPad primary language, rebuilds
  an unreadable shared CAF on an immediate restart, and clamps generated cues
  to the media window. Focused and timing regression tests pass. After an
  approved install, verify the 8-second English `Welcome to Taption` fixture in
  Automatic with English first in iPad Languages, an explicit Korean override,
  stop/immediate restart, and a final cue that never exceeds the media end.
- [ ] `AC18POWER0` and `AC18CUTZER` are superseded by `BA8K4M2Q7W` before their
  pending physical gate: do not admit the earlier Continue-on-Battery or
  precision-clamp behavior. Re-run their focused coverage against the new
  no-battery-gate STT2 contract and external-power-only Cut Analysis contract,
  while keeping stored precision and existing cut boundaries unchanged on a
  refused start.

# Remaining physical-device interaction gate

- [ ] `LOG6P4N8Q2` Build `151` is installed and independently read back on the
  iPad. Its automated model fixture passed boundary resize and whole-segment
  move, while the overall fixture remains a harness failure in unrelated
  legacy L-handle and gap-index checks. Physically reproduce dissolve-aware clip
  cut, hard-cut-only split, new-boundary dissolve creation, equal-delta subtitle
  ripple, duration-only single-segment edits, black-tail silence, same-gesture
  move reversal, Special-button hold movement, post-move playhead/highlight
  alignment, move-then-dissolve-then-`I`, chapter popup geometry, centered time
  popup, fullscreen seek and original-source fullscreen. Read the current app
  container afterward and verify projected/canonical cut frames, transition
  input source/topology revision, subtitle timing commit, retained-presentation
  revision and drag-direction events separately from build/install evidence.
  Candidate-162 physical input logs keep the performance portion open: of `25`
  pinch budget summaries, `21` passed and `4` failed the `4.167 ms` target;
  worst GPU transform and geometry-surface times were `16.914 ms` and
  `9.338 ms`. One of `22` vector-surface summaries also failed at `9.329 ms`,
  and `4` of `169` trackpad drag summaries exceeded `4.167 ms` at p95, with a
  worst p95 of `7.651 ms`. Surface/frame synchronization still reported pass,
  so classify this as intermittent physical presentation-budget failure rather
  than desynchronization and do not close the 240 Hz gate.

# Build 166 iCloud subtitle-edit diagnostics

- [ ] `LE9K4M2Q7V` Diagnose and fix the genuine subtitle-edit contract failures
  in the newest iCloud package
  `TaptionLogs-20260824-222622.txt.gz`. It was generated at 22:26 KST and is the
  newest available package near the owner's reported 22:28 upload; no separate
  22:28 package exists in the current iCloud log folder. The package is physical
  iPadOS 26.6 evidence for
  `00.01.65 (166)` at `047c8f24e923`; its MetricKit section is empty, so it
  proves no crash or hang, and the app JSONL cannot prove SwiftUI/runtime-console
  warnings. Current HEAD has no changes to the implicated owners relative to
  that logged source, so these findings still apply to the current code.

  Separate real failures from defensive or inconclusive diagnostics instead of
  treating every non-`ok` word as a product error. The session contains `71`
  `global_canvas_frame_sync/contract_15_violation` rows after a pinch, always
  with an exact playhead but an exact `56`-frame viewport-box delta. Source
  confirms the narrow-box path (`clampedWidth <= 2 × lineWidth`) stops insetting
  the stroke yet reports its one-point painted outset as frame geometry; at
  `76,074` total frames and a `1,366 pt` canvas, that one point is the measured
  56-frame error. Keep the viewport box visible but make its painted endpoints
  round-trip to the published start/end frames at every width, including the
  2-4 pt transition and minimum-width clamp; never compensate by relaxing
  Contract 15 or shifting the exact playhead.

  The same session contains `27` `timeline_drag_surface_frame_sync/fail` rows.
  Most show the subtitle frame track on a different render-clock instance from
  the clip/waveform lanes and a nonzero translation span even when every lane
  reports the same frame; one paused sample also compares a fresh video-preview
  request one frame ahead of all retained lanes. Preserve the zero-offset and
  paused zero-frame tolerances. Route all compared retained lanes through one
  generation-qualified frame/geometry publication and close a seek-settle
  window only after its preview and retained surfaces acknowledge the same
  requested frame; do not hide the failures by rounding, widening tolerance or
  excluding a genuinely fresh lane. Merge the single `6.066 ms` vector-budget
  miss with the existing `LOG6P4N8Q2` performance gate rather than creating a
  duplicate performance fix.

  There are also `43` committed-presentation `consumer_rejected` rows from
  `subtitle-r8` through `subtitle-r50`: two consumers were registered but only
  one applied each revision, and the failure disappeared only after the
  transcript/timeline hosts were torn down and re-registered. The current
  summary omits the rejecting consumer and reason, so first add that bounded
  evidence directly to the existing receipt/log path and reproduce the same
  edit sequence. Distinguish an inactive or unconfigured transcript host from
  a retained timeline host rejecting a stale revision or missing frame input,
  then fix the proven registration/lifecycle owner. Do not count an inactive
  surface as mounted, silently ignore a real mounted-surface rejection or defer
  canonical publication beyond the input callback.

  Source diagnosis and repair are complete for this mounted-consumer failure.
  Voice/timing preview rows used a presentation fingerprint such as `7,000,023`,
  while committed packets used the monotonic document revision `8`; the retained
  timeline host compared both values in one ordering domain and therefore
  rejected every otherwise-new packet through revision `50`. The presentation
  identity and canonical document revision now travel separately through the
  timeline context and retained host. Current same-document previews remain
  admissible, pre-commit preview snapshots and older packets remain stale, and
  a committed packet publishes synchronously. The focused retained-timeline,
  context-equatability and source-contract run passed `165/165`, including the
  exact transient-preview -> revision-8 commit -> stale-preview rejection
  sequence. This source/test proof is separate from a new installed build,
  device readback, app JSONL, console log and real touch/render reproduction.

  Correct false error classifications without deleting useful guards. The
  `23` `subtitle_editor_scroll_driver_foreign_attach_rejected` rows are the
  sticky-driver protection working as designed; the `6` mode-store rejections
  are fail-closed normal-mode session updates; and the `236`
  `scroll_state_write_after_handoff/unproven_no_phase_coverage` rows explicitly
  report `in_view_update=false` and `view_update_phase=none`, so they are not
  proof of a SwiftUI-state mutation during view update. Keep their measurements
  but classify successful protection/no-op and unproven coverage separately
  from product errors. The `8` `overlapping_hosts_detected` rows are also a
  lifecycle-probe false positive in this capture: each replacement had only one
  window-resident host, while the logger flags any coexisting window even when
  the host being evaluated is not yet attached or is already detached. Require
  both the evaluated host and a coexisting host to be window-resident before
  emitting an overlap failure; preserve exclusive-role handoff and immediate
  old-host deactivation.

  Add package geometry tests for exact 0/1/2/3/4 pt viewport widths and long
  frame domains, shared-clock/offset and seek-acknowledgement tests, per-consumer
  rejection-reason and register/unregister/replacement-host tests, and log
  severity tests for the defensive cases. Then reproduce pinch, scrub,
  selection, timing edit, text edit, Undo and host recreation on the same iPad
  project. Report source/tests, installed version/SHA, app JSONL, console log
  and physical visible/touch behavior as separate evidence, and require zero
  genuine Contract 15, frame-sync and mounted-consumer failures before closing.

- [ ] `FS9X4M2Q7P` The attached physical-iPad fullscreen screenshot shows the
  circular `x` dismiss control outside and below the rounded seek-control bar.
  Move that existing dismiss button into the same bottom `HStack` as the play
  button and frame-exact seek slider, after the slider, and center it vertically
  within the bar. The current cause is split layout ownership: the play button
  and slider own one rounded bottom container, while the dismiss button is a
  separate full-screen `.bottomTrailing` overlay with independent safe-area
  padding. Remove only that independent placement; preserve the current xmark,
  circular visual, localized accessibility label, minimum touch target,
  dismissal callback, player frame/play-state restoration and seek behavior.
  Keep the bar horizontally inset within every safe area and prevent the button
  from covering the slider track or shrinking its usable range below the
  existing compact contract. Add iPad landscape/portrait, iPhone compact,
  safe-area, Dynamic Type, RTL, hit-target and play/seek/dismiss geometry tests,
  then reuse the existing fullscreen-seek physical gate instead of creating a
  duplicate device flow.

# Encoded-video physical-device performance gate

- [ ] `ENC7H3M9Q2`, `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` After the current
  parallel source work is frozen into one clean candidate, export the same
  representative 4K fixture as H.264 and HEVC on iPad, then export a selected
  full-canvas HEVC-alpha subtitle track. Confirm SDR remains BT.709 rather than
  being promoted by the literal `SDR`, real HLG/PQ remains HDR, the contributing
  clip quality envelope is retained, eligible unchanged audio is packet
  passthrough with matching PTS/layout/sample rate, and edited audio is explicitly
  classified AAC fallback with no cut click. Confirm the effective VideoToolbox
  encoder ID and hardware flag, Metal compositor, direct compression-pool render,
  overlapping audio pump, stage timings, cancellation, duration, alpha,
  aspect/resolution, peak memory and thermal parity. Force the
  hardware-unavailable route once and confirm the localized notice is shown and
  no encode or output file starts. Compare elapsed time against the build 143
  baseline of `551,936 ms`; build `151` still has only the smaller 640x360 proof.

# Subtitle translation and black-tail physical gate

- [ ] `ST18RIPBLK`, `ST18BOUND0` On the next clean physical-iPad candidate,
  reproduce the attached 3840x2160 59.94fps project. Confirm equal canonical
  start/end deltas shift the selected and every following subtitle without
  changing durations or gaps, a duration change affects only the selected row,
  and a backward anchor crossing the previous row is rejected. Verify subtitle
  rows, blocks, player/playhead, overlap validation and total frames publish in
  the same callback; save/reopen and one Undo retain the exact result. Every
  waveform sample after the real source-audio end must remain explicit zero in
  the generated black tail at every zoom level.

# Finger-follow subtitle drag-and-drop

- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P`, `MS9G4M2Q7V`,
  `MS9F4Q2K7P`, `SM8T5M2Q7N`
  Use the exact
  recording `/Users/u_mo_c/Downloads/ScreenRecording_08-23-2026
  15-43-02_1.MP4` (current size `16,632,454` bytes) and the newest matching
  iCloud Taption log to reproduce the abnormal subtitle-segment move on the
  connected iPad. Record the fixture checksum, recording timestamps, installed
  version/build/SHA, exact entry route and gesture, then correlate input samples,
  coordinate spaces, grab offset, visible-slot cache generation, preview/order
  revisions, edge auto-scroll and terminal commit. Distinguish the current
  fixed-center legacy behavior, stale geometry/cache, gesture translation drift
  and delayed retained-presentation publication before editing the proven owner.
  Long-press and `<<` / `>>` chord must continue to enter one shared subtitle
  move session, but direct dragging must adopt the clip-segment move UX: the
  picked subtitle stays under the owner's fingertip with its original grab
  offset, crosses visible insertion slots continuously, auto-scrolls at the
  first/second and penultimate/last subtitle bands, reaches the first/last
  ordered slot, and commits document/Undo/save exactly once on drop. Every input
  frame must publish the same live order in the timeline and subtitle editor.
  Current-source inspection confirms chord entry pins
  `subtitleMoveModeSegmentID`, the active drag key and editor selection to one
  UUID, while the supplied screenshot shows the editor's move emphasis on an
  adjacent row. Before editing, distinguish a stationary-neighbor insertion
  index translated against the full editor projection, stale retained editor
  highlight state and playhead-active emphasis overriding the move identity.
  Log the move UUID, active drag UUID, insertion neighbor/slot, editor
  projection revision and editor move-highlight UUID at entry and after every
  previous/next step. Keep the moving UUID as a first-class retained
  presentation value separate from the insertion target and playback/current
  row: the timeline moving block and subtitle-editor move highlight must use
  that same UUID synchronously for the complete session and must never derive
  identity from the neighbor index. Cover exact shared boundaries, first/
  middle/last rows, previous/next, reversal, accelerated hold, filtered editor
  projections, confirm and cancel, and assert the three move identities remain
  equal while only the insertion slot changes. Special buttons remain dark
  blue, the editor retains its themed move
  background, a trackpad tap confirms without seeking, and the final playhead is
  the moved subtitle start. Reuse the clip move session's valid gesture,
  insertion and cached-visible-layout owners instead of duplicating them, while
  preserving subtitle frame timing and `move -> dissolve -> I` rebasing. Keep
  per-input work free of whole-document sorting, persistence, waveform rebuilds
  and synchronous media seeks; prove synchronous p95 `<=4.167 ms` and physical
  presentation p95 `<=8.333 ms` on the representative dense project. Add
  finger-anchor, direction reversal, first/last drop, edge-scroll, cache-refresh,
  single-release commit, no-op/cancel and clip/subtitle UX-parity regressions,
  then repeat the owner-finger flow and read back the same-session iPad logs.
  `SM8T5M2Q7N` further requires the subtitle currently moving in the subtitle
  editor to use a theme-authored near-black background and near-white text in
  every built-in, split and valid custom theme. Current retained rendering
  correctly gives the directly moving `.segmentReorder` item one exclusive
  style, but its body, every real-subtitle text line and the silence `+` branch
  hard-code `UIColor.black` and `UIColor.white`; its diagnostics and tests also
  compare those literals. The result bypasses the selected theme even though
  the red outline and move arrows already come through semantic palette values.

  Add `subtitleMoveFill` and `subtitleMoveText` semantic component colors to
  the app theme adapter, sourced only from each resolved TaptionThemeKit
  palette's existing neutral `surface.*` and `ink.*` colors. For a dark editor,
  use its recessed dark surface with its primary light ink; for a light editor,
  invert its primary dark ink against its light app surface. Split themes follow
  the subtitle editor's upper-surface appearance, and custom themes follow their
  validated resolved appearance. Pass the resolved pair once through
  `TimelineSegmentSurfaceLayerConfig` and use it for the moving body, every
  retained/overflow text line, silence `+`, lazy-line fail-closed reassertion
  and diagnostic inspection without reading the theme or allocating per input
  frame. Keep the existing destructive-red outline, move arrows, opacity,
  geometry, crossed-row canonical styling and one-release commit unchanged;
  both special-button movement and direct long-press Reorder must consume the
  same themed `.segmentReorder` presentation rather than fork it.

  Add exact semantic-routing tests for every bundled palette plus representative
  light-upper/dark-upper split and custom palettes, require the fill to be the
  darker member and text the lighter member with at least `4.5:1` contrast, and
  prove every multiline/overflow line and silence `+` uses the same pair during
  move and returns to canonical styling on confirm/cancel. Update literal-color
  diagnostics to compare the configured pair, then verify the moving subtitle
  visually in Simulator across dark, light, split and custom themes without
  XCUITest.
  `MS9F4Q2K7P` further requires the directly touched moving subtitle to remain
  attached to the exact original point under the fingertip before, while and
  after crossing any silence segment. Current source already computes
  `fingerAnchoredTargetStartFrame` from the live viewport touch coordinate and
  the session's immutable `segmentMoveGrabOffsetFrames`, but
  `resolveSegmentMove` then normally takes the moving row's visible range from
  `resolvedFinishedWholeSegmentMove.changedRanges`. When the destination index
  changes across a gap, that packed/reordered slot range can replace the raw
  finger-anchored range; the current code only forces the moving row back to
  `cursorRange` while `suppressesGapCandidateAttachment` is true or the row is
  missing. This mixes two different truths and explains why the lifted subtitle
  can jump away as the gesture enters or exits a silence row.

  Keep three values separate for the full direct-touch session: the lifted
  moving-block presentation range derived only from current finger X minus the
  immutable grab offset; the insertion cursor/destination slot used to preview
  ordering and snapping; and the release commit target. Always publish the
  moving UUID at the finger-anchored presentation range on every input callback,
  even when silence rows or neighboring subtitles are repacked around it and
  even when the insertion cursor snaps elsewhere. Silence geometry may move or
  split according to the existing reorder policy, but it must never retarget the
  lifted block, reset the grab offset or replace the moving UUID. On release,
  materialize the existing resolved slot once through the current document,
  Undo and save transaction; cancel restores the source ranges. Preserve the
  separate Special-button midpoint/playhead mode and do not force that
  non-finger route into direct-touch geometry.

  Add same-callback assertions that projected `fingerX`, moving-block local grab
  point and the original touched offset remain identical through entry into,
  traversal of and exit from leading/middle/trailing silence, with magnet on and
  off, both directions, immediate reversal, short/long gaps, zoom changes and
  edge auto-scroll. Log the raw finger target, grab offset, lifted range,
  insertion cursor, destination index, crossed row kind and presentation
  revision without rescanning the document. Test neighbor/silence preview,
  stable UUID, first/last slots, cancel and one-release commit separately, then
  confirm continuously on the physical iPad that the moving subtitle never
  leaves the owner's fingertip.

# Build 154 editor interaction physical gate

- [ ] `CR8M4Q2K7N`, `MV19K2Q7R4` Source and simulator work is complete. On the
  physical iPad, keep clip-move mode active and verify `middle -> last` and
  `last -> middle -> last`; then confirm/cancel and inspect clip order, caption
  remap, waveform, Undo/save, container logs and sustained trackpad smoothness
  against the 4.167 ms frame budget. Include a long density-LOD drag on the
  largest representative subtitle document and record frame time, peak memory
  and thermal state so simulator-only array/texture allocation evidence is not
  promoted to a physical-device guarantee.
- [ ] `CA9R2M7K4Q` With real media, drag both visible clip boundary arrows and
  verify frame-exact live trim plus one release commit. Confirm the square
  transition handle remains a separate dissolve-properties action and that
  video, waveform and captions stay synchronized.
- [ ] `SE8M3Q7K2R` Open the subtitle-style footer export popup and verify exactly
  transparent subtitle-only MOV and subtitle-plus-video outputs. Confirm
  outside-tap dismissal, current-style save/apply before export, localized copy,
  progress/cancel/error behavior and both resulting files.

# Clean main and TestFlight delivery

- [ ] `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R` Resolve the candidate-160 physical
  HEVC-with-alpha failure at
  the proven VideoToolbox property boundary, cut the next patch/build, retain
  install/readback, automated runtime, direct touch and App Store Connect as
  separate evidence, then leave `main` clean, push the admitted three-commit
  batch and upload the matching archive to TestFlight. Candidate
  `e1f1f6c30010e004ea229418a82b1e0ffd0776b7`, version `00.01.60 (161)`, passes
  the focused export lane at `78 / 78 / 0 / 0`; its fresh broad lane is
  `6,871 / 6,846 / 23 / 2`, with the same exact `23` failure identifiers as the
  prior baseline and zero new failures. Both registered iOS devices became
  unavailable before the revised alpha app could be installed, so physical
  alpha, install/readback, launch, automated runtime and direct touch remain
  open. The owner explicitly authorized `main` push and TestFlight upload on
  `2026-08-24` without converting those missing physical gates into PASS. Keep
  this queue until the remaining physical evidence is complete.

  The next company-test candidate is `00.01.61 (162)` at
  `3cc32a0286bceb4d64ba172b2e2d34cce14300e1`. Its matching distribution IPA
  passed signature and entitlement readback and App Store Connect processed it
  as internal TestFlight `VALID` under delivery UUID
  `b898ecd2-5520-4bd9-a9be-e1bd615dae2b`. This closes only the build, exact-SHA
  archive, upload and processing gates. The returned physical-iPad package
  `TaptionLogs-20260824-155223.txt.gz` (SHA-256
  `c3b00e229cb1d7fbed021ddd109e0417a8ea06ed2bd4fc783f3307697ca1089b`)
  independently binds the running app to the same version, build and full SHA,
  so candidate installation, launch and returned-log identity are complete.
  This app-generated package is not a separate bundle readback and cannot prove
  visible touch/UI behavior. Bundle readback, direct touch, subtitle-only alpha
  export and the remaining physical gates stay open; do not remove this queue
  item until those results are classified.

  The owner screenshot captured at `2026-08-24 09:15 KST` now adds direct
  physical-screen evidence for the open alpha lane: in the visible
  `3840x2160 / 59.94fps` Audi project, `Subtitle Video Export` reports
  `Rendering subtitle video` and then twice reports that required hardware
  encoding cannot preserve the selected codec or quality and that no output was
  created. The owner separately confirms that `All Video Export` still runs.
  Classify this as a subtitle-only transparent-video regression, not a failure
  of every H.264/HEVC export and not proof that simultaneous exports ran. The
  screenshot does not expose the installed build/SHA or the technical OSStatus,
  so it is FAIL evidence for the visible subtitle-only flow but cannot by itself
  identify the failing property or bind the result to candidate `161`.

  Current source explains the split: subtitle-only output always promotes MP4
  or MOV selection to a transparent MOV encoded as hardware
  `kCMVideoCodecType_HEVCWithAlpha`, whereas `All Video Export` uses the normal
  flattened H.264/HEVC path. The alpha path creates a required-hardware
  `VTCompressionSession`, treats `PreserveAlphaChannel` as optional, requires
  premultiplied `AlphaChannelMode`, and attaches the same premultiplied mode to
  every pixel buffer. Apple's HEVC-alpha contract permits declaring alpha mode
  on either the session or the buffer and warns that mismatched declarations
  fail; Apple also documents that `PreserveAlphaChannel` is not supported by
  every encoder. The earlier candidate-160 debug log recorded
  `preserve-alpha property failed (-12900)`, but candidate-161 source already
  makes that property optional. Do not reuse the old OSStatus as the cause of
  this new screen observation until the matching session log proves it.

  Reproduce each footer destination once on the same installed build and source
  with no overlapping job, then read back the bundle identity and capture the
  matching `subtitle_video_export_failed` event. At the existing direct-encoder
  owner, record the codec, dimensions/FPS, session-create status, each alpha
  property status, supported-property presence, format-prepare status,
  effective hardware flag and encoder ID before any file is created. Compare
  four bounded hypotheses: HEVC-with-alpha session creation rejected at
  4K/59.94; optional preserve-alpha rejection is still promoted accidentally;
  the required session alpha-mode property is rejected while the equivalent
  buffer attachment is accepted; or the encoder succeeds but Taption's
  positive-hardware readback is absent/decoded incorrectly. Keep the generic
  localized user message, but retain the precise technical reason in the
  privacy-safe export log.

  Fix only the measured owner. If the device accepts attachment-owned
  premultiplied alpha but rejects the duplicate session property, keep one
  canonical declaration instead of weakening alpha. If required-hardware
  session creation succeeds but hardware confirmation uses a different
  supported representation, require corroborating encoder ID/session evidence
  rather than accepting software. If the exact 4K/59.94 transparent contract is
  genuinely unsupported, stop for a product decision; do not silently flatten,
  downscale, lower FPS, switch to software/ProRes, or create a misleading file.

  Add focused session-property, unsupported-property, hardware-readback,
  cancellation, no-output-on-failure and subtitle-versus-full-output isolation
  tests. Then repeat both footer exports on the same physical iPad. Subtitle
  video passes only when a non-empty MOV exists and readback proves duration,
  `3840x2160`, rational `60000/1001` timing, HEVC codec, alpha-channel metadata
  and transparent/opaque pixel behavior; All Video Export must still produce
  its non-alpha artifact. Record actual Files save completion separately from
  renderer completion, and deduplicate this proof with `SE8M3Q7K2R` and the
  alpha lane in `ENC7H3M9Q2` rather than running a third export matrix.

# Prefix default style and low-zoom subtitle shading

# Project-open subtitle size flash

- [ ] `SF8K4M2Q7P` When a saved video/subtitle project opens, never present the
  oversized provisional subtitle shown in attached `사진 1.jpg`; the first
  visible subtitle frame must already use the project's configured style and
  must remain geometrically identical when the video and raster surface settle
  into the state shown in `사진 2.jpg`. The screenshots establish a real
  transition: while the player is still absent and the panel displays `Video
  loaded.`, the active subtitle is mounted at a much larger font/background;
  after the video frame appears, the same cue is rendered at its saved size.

  Root cause is confirmed: the active-scene fullscreen reference width starts
  as `nil`, so the initial raster substitutes the displayed player width. A
  `40 pt` subtitle at a `640 pt` player therefore first renders as `40 pt`;
  after the `1366 pt` scene reference arrives it resolves to `19 pt` (about
  `2.13x` smaller). Timeline drag is only the visible refresh trigger.

  Source correction is complete. The normal player now waits for both the
  player and the resolved fullscreen reference before mounting the subtitle,
  and `VideoPlayerLocalizedSubtitleOverlay` requires that reference as a
  non-optional input. Saved style, timing, raster/cache ownership and fullscreen
  behavior are unchanged. The deterministic project-open regression plus
  player/export parity suites are 27/27 PASS in
  `ios/Reports/SF8K4M2Q7P-project-open-focused.xcresult`; XCUITest was not run.

  Physically repeat the exact Audi `3840x2160 / 59.94fps` project with a screen
  recording and compare the first visible subtitle frame with the settled
  frame. Installation and screen-observed no-flash behavior remain separate
  evidence; do not version-bump, archive or upload in this source-only cycle.

# Subtitle Style factory defaults and prefix preview

- [ ] `SD8K4M2Q7P` Replace the single canonical Subtitle Style factory/reset
  value with the following contract. Main Text uses `Apple SD Gothic Neo`, size
  `40`, center alignment, line spacing `10`, text height/vertical offset `0`,
  bold on and `#FFFFFF`. Border width is `0` with `#000000`. Shadow is off with
  X/Y `0` and `#000000`. Background is on with `#000000`, opacity `50`, corner
  radius `10`, margin `10`, height `0`, width `20` and manual fit. Speaker
  presentation defaults to Icon Alignment off, SRT Color Tags off and
  Background Fit manual.

  The owner's factory-default override `BW8T4M2Q9V` supersedes the earlier
  width `0` in this same contract. Current `FactoryDefaults.json` and its
  focused assertions still use `backgroundWidth = 0`; set the single bundled
  Subtitle Style factory/reset value to `20` and update the matching proof.
  Preserve manual mode, range/step behavior, saved user defaults and existing
  project values; only a new factory-derived state or explicit Factory Reset
  receives `20`, while legacy missing-field decoding keeps its compatibility
  behavior.

  All S1-S4 slots share the same factory contract: no avatar, Talking playback
  mode, circular shape, transparent/no avatar background, the existing four
  SRT speaker colors unchanged, and a solid avatar border at `2 px`. Prefix
  Style uses a custom `Apple SD Gothic Neo` face at size `30`, bold on, custom
  text color off so each slot resolves to its S1-S4 color, border width `0`,
  shadow off and background off. Keep the actual prefix strings unchanged and
  empty by default. Treat the owner's `재생 - 말하기` as the existing
  `.automatic`/`Talking` mode rather than introducing another playback enum.

  Current `.desktopDefault` already matches most colors, alignment, background
  and speaker toggles, but it is size `42`, border `1`, shadow offsets `3/3`,
  and empty avatar configuration normalizes each slot to Fixed/representative
  playback. The existing prefix default is inherited at 80% of the caption
  size, not the requested explicit custom size `30`. Update these values at
  their existing model owners and make the factory Reset consume that one
  value; do not overwrite saved user defaults or project-owned styles merely
  because the app updates. Missing fields in legacy projects must retain their
  compatibility decode behavior unless the owner explicitly presses Reset.

  In `Subtitle Style > Text`, reorder the controls to Font, Alignment, Text
  Size, Line Spacing, Text Height, Bold and Text Color, preserving bindings,
  slider descriptors and accessibility identifiers. Rename the S1-S4 popup
  title from localized `Icon Style` to `Prefix Style` (`접두어 스타일`) through
  `Language/screens/subtitle_style.json`; do not hard-code the new shipping
  copy. Its preview must render one real composed subtitle line using the
  selected slot's actual prefix followed by localized `Test subtitle` / `테스트
  자막입니다`, through the same resolved prefix span and main caption style as
  player/export. When the stored prefix is empty, use the existing localized
  prefix placeholder only as a preview affordance and never persist it.

  Add model/default/reset/decode tests for every listed scalar and all four
  slots, including custom prefix face/size, speaker-color inheritance, Talking
  mode, absent avatar, circle/no background and solid 2 px border. Add source
  and rendered UI tests for Text control ordering, localized popup title,
  actual-prefix-plus-test-caption composition and preview/player/export style
  parity. Physically verify factory Reset separately from Load My Defaults and
  from reopening an existing styled project on both iPad and compact iPhone.

# Speaker avatar border shape and border-style popup layout

- [ ] `AS8T5M2Q7N` In `Subtitle Style > Speaker > Appearance`, rename the
  localized `Shape / 모양` row to `Border Shape / 테두리 모양` and present the
  choices in this exact order: `None / 없음`, `Circle / 원형`, `Square / 네모`.
  Current source exposes only `.circle` and `.original` (`Square`) through
  `SpeakerAvatarCropMode`, so `None` needs a real persisted/rendered state
  rather than a UI-only button. Treat it as no clipping/background/border shape
  while keeping the selected avatar visible in its original aspect; the Avatar
  picker already owns removal of the avatar itself. Preserve the current
  project-wide shape scope and circular factory default. Keep existing circle
  and square project values byte-compatible, and carry the new state through
  project/style coding, defaults, player/style preview, editor rows, subtitle-
  only output and burned-video export. Retain the selected line style, width
  and color while Border Shape is None so switching back restores them, but do
  not render a shape border in the None state.

  In the `Avatar Border Style / 아바타 테두리 스타일` popup, keep every line-
  style control inside the popup and safe-area bounds. The current compact
  popup fixes its content width at 360 pt while the shared `controlRow` reserves
  a 112 pt label and each of four buttons adds a 56 pt minimum plus horizontal
  padding, so the row is wider than the popup before spacing is counted. Do not
  shrink or change the shared control-row geometry used by unrelated Subtitle
  Style controls. Give this popup a width derived from the available container
  and a border-specific adaptive row/grid that fits `None`, `Solid`, `Dashed`
  and `Dotted` in English and authored Korean at supported Dynamic Type sizes,
  wrapping vertically when required without horizontal scrolling, clipping or
  off-screen hit targets.

  Add a noninteractive circular live line-style preview immediately before the
  `None` button. It must use the current avatar-border color, normalized width
  and selected solid/dashed/dotted stroke; when None is selected, retain only a
  theme-semantic faint guide circle so the preview slot does not collapse. The
  preview is always circular as requested, independent of the selected Border
  Shape. Move the localized `Done / 완료` action out of the title row into a
  trailing bottom-right footer, keep it visible inside the popup when the
  content scrolls, and preserve outside-tap dismissal and draft persistence.

  Change copy only through `Language/screens/subtitle_style.json`, using a new
  semantic key for Border Shape None rather than conflating it with line-style
  None, then rebuild the localization catalog. Add focused order/state/
  backward-decode, None-rendering, circle/square parity, player/export parity,
  line-preview, popup-bounds, bottom-right Done, outside-dismiss, VoiceOver,
  English/Korean, Dynamic Type and compact/regular iPhone/iPad tests plus
  simulator visual proof; do not run XCUITest.

# Avatar border settings do not reach visible output

- [ ] `AB8T5M2Q7N` Reproduce the reported failure where changing an avatar's
  Border Style, line type, width or color does not visibly affect the avatar.
  Current source inspection does not yet prove one broken assignment: the
  popup mutates `speakerAvatarBorderStyles`, normalization mirrors visibility
  into the legacy flags, `SpeakerDecoratedTextLayout` forwards the normalized
  style, and both `SpeakerAvatarBadgeView` and the Core Graphics export renderer
  contain stroke code. Existing focused tests stop at stored/cue values and do
  not prove that border pixels appear, while the apply diagnostic omits avatar-
  border fields. Treat this as an unconfirmed presentation/persistence defect,
  not as proof that another wrapper or setting is needed.

  Use one assigned S1 avatar and a high-contrast 8 px border to distinguish the
  complete path: popup draft immediately after each control, normalized style,
  live `onChange`, selected speaker/line decoration, player raster request
  identity and rendered cue, visible border pixels, final `Save`, project
  settings, save/reopen and both subtitle-video and burned-video output. Compare
  competing causes: a draft value overwritten during normalization, the wrong
  speaker slot or nondecorated repeated line, inner `Done` being mistaken for
  the main Style `Save`, stale raster/cache identity, SwiftUI stroke clipping or
  scale, Core Graphics stroke mismatch, and style-array loss on persistence.
  The inner `Done` must close the border editor while retaining its draft; the
  existing outer Style `Save` remains the single project/Undo/save commit, and
  Cancel restores the opening style.

  Fix only the measured owner. Every Solid/Dashed/Dotted, width and color input
  must update the Style preview and loaded-player avatar synchronously, and
  None must remove the stroke; after Save, the identical result must survive
  reopen and match both export paths. Preserve avatar identity, animation,
  shape, background, speaker assignment, subtitle timing and text. If the two
  renderers disagree, move only the UI-free dash/width/path decision into the
  existing subtitle/avatar policy owner and keep SwiftUI/Core Graphics drawing
  in their current adapters; do not add a second settings source.

  Add focused four-slot draft/normalization, live-change, Done/Save/Cancel,
  cache-invalidation and round-trip tests plus rendered pixel assertions for
  None/Solid/Dashed/Dotted, widths `1` and `8`, contrasting colors, circle and
  square shapes, transparent/filled backgrounds and animated/static avatars.
  Verify the Style preview, actual player and representative export separately
  on compact iPhone and iPad. Integrate the same popup-owner edit with
  `AS8T5M2Q7N`, but keep its layout acceptance separate; do not run XCUITest.

# Apply saved avatar border styling to the special-button avatar menu

- [ ] `AV8T5M2Q7N` Make the avatar special button and its expression-avatar
  menu render the latest saved avatar Border Shape, background, border line
  type, width and color for the resolved speaker slot. Current source already
  attempts this: `TrackpadSpeakerAvatarTargetResolver` embeds a normalized
  `SubtitleStyleSettings` value in its target, the 32 pt special-button badge
  reads that snapshot, and `SpeakerAvatarQuickPickerView` receives the same
  snapshot for its 5x5 tiles. The timeline context also compares style settings,
  so source wiring alone cannot prove the reported screen refresh. Reproduce
  and distinguish a stale target captured by the mounted popover, a parent
  equatable/cache boundary suppressing refresh, a wrong selected/active speaker
  slot, and the underlying border-rendering failure in `AB8T5M2Q7N`.

  After the main Subtitle Style `Save` callback, publish the normalized
  committed style before that callback returns and rebuild the special-button
  presentation from that same value. The visible 32 pt avatar and every open or
  subsequently opened expression tile must change immediately without
  selecting another subtitle, moving the playhead, closing/reopening the avatar
  menu or relaunching the app. If an already presented popover retains its
  opening target snapshot, separate stable target identity (segment, line,
  speaker slot and character) from the current style input or give the popup a
  narrow presentation signature; do not add a timer, notification, duplicate
  settings store or unrelated view remount. Cancel must retain the pre-popup
  style, and saving must not alter avatar selection, animation frame, manual
  expression choice, speaker assignment or subtitle data.

  Reuse the same `SpeakerAvatarBadgeView` and canonical border-render decision
  fixed by `AB8T5M2Q7N`; include the new None/Circle/Square Border Shape state
  from `AS8T5M2Q7N`. Add focused same-segment style replacement, selected versus
  active target, all four speaker slots, menu-open/menu-closed, Save/Cancel,
  None/Solid/Dashed/Dotted, width/color/background/shape, static/animated pack,
  context-equality and post-callback-visible-state tests. Then verify immediate
  badge and 5x5 menu refresh separately in Simulator and on compact iPhone and
  iPad; do not run XCUITest.

# Auto Caption factory defaults and unconditional fresh run

- [ ] `AD8K4M2Q7P` Make the single canonical Auto Caption factory/reset contract:
  Subtitle Segmentation on, Timing on, Align Cuts & Gaps on, STT2 Cross
  Validation off, VAD on, preset `10`, Noise Reduction on, Cut Analysis on,
  precision `-5`, Subtitle Auto Snap on, Speaker Recognition off, maximum
  speakers `2`, Speaker Learning on, and Built-in Acoustic Clustering selected.
  Remove the Start Fresh menu and always begin every Auto Caption/VAD run from
  a fresh analysis state. These are factory/reset and missing-preference
  defaults only: preserve explicit saved user/project choices during an app
  update, and do not silently rewrite an existing project merely by opening it.

  Before this execution, source already defaulted Segmentation/LoRA, Timing/DL, VAD, Cut
  Analysis, preset `10`, Subtitle Auto Snap and STT2 Cross Validation as
  requested. It instead defaulted Noise Reduction off, Align Cuts & Gaps off,
  Cut precision `0`, Speaker Recognition on, maximum speakers `4`, and Speaker
  Learning off. The built-in acoustic engine is already the fallback when the
  engine preference is absent. `freshRow` was conditionally exposed when clip
  splits exist and threads `draftStartFresh` through the run callbacks, so
  merely hiding the row would leave a resumable execution path. Change the
  closest existing setting/store owners and reset construction rather than
  adding another defaults wrapper.

  At first launch or after Factory Reset, choose STT1 deterministically from
  the highest-quality downloaded model that is valid for the selected language
  and executable on the current device. Use the existing catalog quality order
  with Large ahead of Medium ahead of Small; do not download a model or select
  an incomplete/corrupt artifact as a side effect. If no eligible downloaded
  model exists, select Apple Speech when its local runtime and language are
  available; otherwise leave STT1 honestly unavailable and show the existing
  localized guidance. The current launch preference is Small-first, so this
  ranking is a real policy change. STT2 must remain unselected and full cross
  validation off by default; preserve the established rule that STT2 has no
  battery gate.

  Delete the localized Start Fresh row, accessibility target and redundant
  draft/callback state, then make both the VAD-only Start and combined Auto
  Caption Start call the existing reset transaction unconditionally before new
  analysis begins. Clear only regenerable prior VAD regions, cut-analysis
  results, partial captions and derived clip splits owned by that run; preserve
  source media, manually authored captions and unrelated project edits. Keep
  Stop/cancel rollback and one document/Undo/save commit semantics intact, and
  reject late callbacks from the discarded generation. Cut Analysis still may
  start only while external power is connected; defaulting it on must not
  weaken that physical gate. Store Speaker Learning as on while Speaker
  Recognition is off, but keep effective learning disabled until recognition
  is enabled. Select `.acousticWindowClusterV2` as the factory engine without
  downloading the optional neural engine.

  Add focused tests for new/missing versus explicitly persisted preferences,
  Factory Reset, all listed values, precision clamping, and the raw-learning-on
  / effective-learning-off combination. Add a model-selection matrix for every
  installed subset, quality order, language/device incompatibility, corrupt or
  incomplete artifacts, Apple fallback and no available engine. Prove both
  start buttons always reset exactly once, no resume UI/state remains, manual
  captions survive, cancellation and late callbacks cannot restore old
  analysis, and the Cut external-power gate plus STT2 battery independence are
  unchanged. Run localization/source checks for removal of Start Fresh, then
  separately verify Factory Reset, model choice, repeated-run replacement and
  combined-stage execution on physical iPad and compact iPhone.

  Source completion status (2026-08-25): the bundled factory contract and
  installed-model resolution already contain the requested values and quality
  order. The redundant Start Fresh copy/state/callback path is now removed;
  STT-only, VAD-only and combined Start each invoke the existing guarded fresh-
  analysis reset exactly once before starting. Save remains settings-only.
  Generated localization is current, the localization/source check passes, and
  `AutoCaptionMenuOwnerBuild38Tests`, `AutoCaptionMergedMenuTests` and
  `FactoryDefaultsTests` are 33/33 PASS in
  `ios/Reports/AD8K4M2Q7P-focused-r2.xcresult`. Keep this item open for the
  named repeated-run/reset/model-selection checks on physical iPad and compact
  iPhone; no XCUITest, version bump, archive, upload or installation was run.

# Settings factory defaults

- [ ] `IS8K4M2Q7P` Make Settings Factory Reset and first-run/missing-field
  construction resolve to one canonical contract. Control: Trackpad Direction
  Inversion on, Touch Widget Haptics on, Magnet Snapping on, displayed Magnet
  Strength `5`, Trackpad Sensitivity `x1.0`, Detail Search Rate `x0.8`, Fast
  Search Maximum `x6`, and Zoom Window Duration `8 s`. Display: Obsidian Gold,
  portrait Keyboard Below Trackpad, Time/Frame Widget at Playhead displaying
  Time, Subtitle Preview on, Subtitle Log on, Subtitle Start Time on, Subtitle
  End Time on, and displayed Text Size `-2`. Speech: Waveform Floor `15%`,
  Waveform Height `100%`, Voice Recording Quality High, WAV, and microphone
  gain `+5 dB`. System: Language Automatic, plain subtitle save format and MP4
  video output. Interpret the owner's `재생해드. 시간` as the existing
  Playhead widget location plus `.clock` time display, without adding a new
  setting.

  Current `EditorInterfaceSettings()` already matches inversion, haptics,
  snapping, displayed magnet `5` (stored step `0` plus its display offset),
  sensitivity `x1.0`, fast search `x6`, zoom `8 s`, Obsidian Gold (persisted
  `.blue` palette ID), keyboard below, playhead/time, all requested visibility
  switches, displayed text size `-2`, waveform `15/100`, WAV, automatic
  language, plain subtitles and MP4. It currently differs at recording quality
  Standard and microphone gain `0 dB`. Detail Search is independently stored
  in `TrackpadPreciseScrubRatePolicy`, currently defaults to `x0.5`, and the
  Factory Reset button only replaces `EditorInterfaceSettings`; therefore it
  neither supplies the requested `x0.8` default nor resets an explicit stored
  detail-search value. Update the existing nearest owners; do not duplicate the
  external preference inside the Codable settings model solely for reset.

  Preserve explicit saved user/project settings across app updates. New or
  missing Codable fields use the contract above, while Factory Reset must reset
  both `EditorInterfaceSettings` and the existing detail-search preference in
  one visible action. Keep Load My Defaults and project-owned settings separate
  from Factory Reset. Publish the post-reset settings synchronously before the
  button callback returns, and ensure the slider/value labels immediately show
  `x1.0`, `x0.8`, `x6`, `15%`, `100%` and `+5 dB` without reopening Settings.

  Add default/init, missing-field decode, explicit-value preservation,
  normalization and Factory Reset tests for every listed setting, including
  the stored/displayed magnet and text-size offsets. Add focused coverage that
  the independent detail-search key defaults and resets to `0.8` while an
  existing explicit value survives a normal app launch. Verify reset UI state
  and actual trackpad/voice behavior separately on iPad and compact iPhone;
  source/build proof does not replace physical haptic, search-rate or microphone
  gain observation.

- [ ] `CT9U4M2Q7V` Add a `Fully Custom Theme` (`완전 커스텀 테마`) entry at the
  front of Settings -> Display -> Accent Theme, followed by one visible divider
  before the existing built-in theme swatches. Give the custom entry an `Edit`
  button. The current UI renders only three fixed built-in swatch rows and the
  active preset name, while `EditorAccentTheme` resolves every value from one
  immutable bundled schema-v2 palette catalog; there is no validated editable
  palette model, per-color description catalog, draft editor or persistence
  path. Do not mutate the bundled catalog or add raw color exceptions at UI
  call sites.

  Opening Edit must snapshot the currently resolved theme—built-in or already
  custom—as the draft, then show its complete color table grouped in the
  catalog's existing order: Surface, Text, Accent, Subtitle Editor, Timeline,
  Boundary, Playhead, Global Canvas, Video Canvas and State. Show a localized
  plain-language description of where each independently owned color is used,
  its swatch and exact RGB/HEX value, and a standard color picker/direct
  validated HEX input. Keep separate on-light/on-dark variants visible and
  labelled where the schema owns both. Changes preview in the editor surface
  without changing saved settings; Cancel restores the prior theme exactly,
  while Apply atomically stores the complete custom palette and selects Fully
  Custom Theme. Switching to a built-in preset must not destroy the last saved
  custom palette, and reopening Edit from a built-in preset seeds a new draft
  from that currently selected preset without overwriting the saved custom
  palette until Apply.

  Persist a versioned custom-palette value through the existing
  `EditorInterfaceSettings` scope, consisting of the base theme identity,
  appearance/split topology and validated overrides for every required leaf ID.
  Older projects/settings without it must decode unchanged; when a future
  catalog adds an ID, fill only the missing value from the saved base theme and
  never silently remap existing user colors. Route the result through
  `TaptionThemeKit` primitive -> semantic -> component resolution so every
  existing surface updates from the same palette and preset-only constraints do
  not accidentally rewrite a user's custom values. Show contrast/readability
  warnings for unsafe combinations without silently altering a directly chosen
  valid RGB value, and preserve semantic accessibility, Dynamic Type, compact
  iPhone scrolling and iPad layout.

  Factory Reset must delete the custom palette and select exact Obsidian Gold,
  whose stable persisted ID is already `.blue`; integrate that assertion with
  `IS8K4M2Q7P` rather than adding a second reset path. Load My Defaults and
  project-open behavior retain their current ownership. Before implementation,
  register custom-theme state, draft coordinator, runtime resolver and
  persistence/migration owners in `FEATURE_BOUNDARIES.md` and `CODEMAP.md`.
  Add focused catalog completeness/invalid HEX/missing-ID migration, Codable
  compatibility, preset-to-draft/custom-to-draft, Cancel/Apply, preset switch,
  factory reset, divider/order, every localized description, live preview,
  contrast warning and all-theme resolver tests; run localization and
  documentation checks, the ThemeKit package tests, a serialized generic iOS
  build, and separate physical iPhone/iPad color-editing proof. Provisional
  allowlist: `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/` palette
  schema/resolver owners and focused package tests,
  `ios/Taption/UX/Common/EditorThemePaletteCatalog.swift`,
  `ios/Taption/UX/Common/EditorChromePalette.swift`,
  `ios/Taption/UX/Common/EditorInterfaceSettings.swift`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift`,
  the closest existing Settings popup coordinator only if required,
  `ios/Taption/UI/Release/ContentViewModel+Settings.swift`,
  `ios/Taption/Resources/FactoryDefaults.json`, `Language/screens/settings.json`,
  `Language/screens/help.json`, generated localization resources, focused
  existing theme/settings/factory-default tests,
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md`, `temp.md`, and generated
  `ios/Reports/CT9U4M2Q7V-*` evidence only. Reconfirm and narrow the exact
  package/app boundary before the first implementation edit.

- [ ] `SP8K4M2Q7V` Make every speaker prefix align to the vertical center line
  of its caption text. In `Subtitle Style > Speaker > Prefix > Icon Style`,
  replace the generic caption sample with the selected speaker's actual current
  prefix and render it through the same resolved prefix-style path used by the
  main subtitle preview, player and video export.

  The current model calls `.inherited` the default, so it inherits the full
  caption font size even though the requested default is the same font at 80%
  size. The SwiftUI preview currently injects the prefix into a generic sample
  sentence, while the CoreText export builds a separate prefix span only when
  it detects customization. A smaller inline prefix would therefore sit on the
  caption baseline and the preview/player/export paths could disagree. Treat
  the requested default as a real resolved prefix contract: speaker color,
  caption font family and weight, font size `caption size × 0.8`, no border, no
  shadow and no background. Center the smaller prefix vertically against the
  caption line using one computed baseline offset in both SwiftUI/attributed
  preview and CoreText export; do not reposition the complete caption block.
  `Reset` must restore exactly this contract for the selected speaker. Preserve
  explicitly customized saved prefix styles, and migrate legacy untouched
  inherited values to the new default without converting them into fixed font
  sizes that stop following later caption-font changes.

  The Icon Style preview must show the selected speaker's stored prefix text;
  when it is empty, show only the existing localized prefix placeholder as an
  editor affordance, never persist that placeholder. Use the selected
  speaker's resolved color and current caption font/size so changes and Reset
  publish immediately. Validate all four speaker slots, multiline caption
  alignment, preview/player/fullscreen, transparent subtitle export and
  burned-video export at multiple output resolutions. Add model
  normalization/migration/reset, 80%-scale, baseline-offset and preview/export
  parity tests.

  Source and automated verification are complete: inherited/reset prefix style
  resolves to the caption face at 80% with speaker color and no effects, the
  Icon Style preview consumes the selected speaker's actual prefix, and video
  export applies the same resolved face with a centered CoreText baseline.
  Keep this item open for physical preview/fullscreen and both export proofs.

- [ ] `PT9K4M2Q7V` Make the Prefix Style popup's menu typography exactly match
  the equivalent Subtitle Style menu typography; the owner reports the current
  prefix-popup text as visibly too large. The prefix editor currently assembles
  its own title, speaker label, explanation, Done/Reset buttons, toggles and
  nested controls with several direct `TaptionTypographyMetrics` choices, while
  only its `controlRow`/`sliderRow` descendants inherit the main style editor's
  presentation. Compare each prefix-only role to its exact Subtitle Style
  counterpart and reuse that counterpart's semantic size, weight, foreground
  and line behavior. Do not globally shrink `TaptionTypographyMetrics`, scale
  the full popup, reduce touch targets or alter every other popup to compensate.
  Preserve text content, draft/apply/reset behavior, scrolling, preview height,
  Dynamic Type and VoiceOver. Add source and rendered role-by-role typography
  parity tests at default and accessibility sizes on compact iPhone and iPad,
  then require physical proof that Prefix Style no longer appears larger than
  Subtitle Style. Integrate with `SP8K4M2Q7V`/`PR8K4M2Q7P` because all three own
  `SubtitleStylePanelView+PrefixStyle.swift`, without changing their rendering
  semantics. Allowlist:
  `ios/Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift`, the closest
  existing subtitle-style typography test owner, `temp.md`, and generated
  `ios/Reports/PT9K4M2Q7V-*` evidence only.

- [ ] `PB9K4M2Q7V` Move the Prefix Style popup's current top-right `Done`
  action into a fixed bottom-right footer and rename its localized label to
  `Save` / `저장`. The current header button only closes the inner popup by
  clearing `activePrefixStyleSpeakerIndex`, while every prefix control already
  edits the parent Subtitle Style draft; it is not a project-save boundary.
  Preserve that transaction ownership exactly: the new footer Save retains the
  current prefix values in the parent draft and closes only the Prefix Style
  popup, while the main Subtitle Style Apply remains the sole project/Undo/
  persistence commit and its Cancel still discards the draft. Keep outside-tap
  dismissal behavior unchanged, do not create another Undo or dismiss the main
  popup, and keep Reset at the bottom-left of the same footer. The scrollable
  controls must clear the footer on compact iPhone and iPad, including Dynamic
  Type and keyboard focus. Use existing semantic theme/button metrics, replace
  the prefix-specific Done localization/accessibility identifier with a
  prefix-specific Save equivalent, and add focused layout/order/copy/action
  tests plus physical touch proof. Integrate serially with
  `PT9K4M2Q7V`/`PG9K4M2Q7V`/`PR8K4M2Q7P`/`SP8K4M2Q7V` because they share the
  Prefix Style owner. Allowlist:
  `ios/Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift`,
  `Language/screens/subtitle_style.json`, generated localization outputs, the
  closest existing prefix-style tests, `temp.md`, and generated
  `ios/Reports/PB9K4M2Q7V-*` evidence only.

- [ ] `PR8K4M2Q7P` Increase the rendered horizontal distance between each
  speaker prefix and its following subtitle body to exactly `150%` of the
  current resolved edge-to-edge gap. Apply the same proportional result to
  inherited and custom prefix styles, prefixes with or without their own
  background, all S1-S4 colors, multiline first-speaker decorations, compact
  preview, fullscreen player, transparent subtitle export and burned-video
  export. Do not modify the stored prefix string, add visible whitespace to an
  SRT, or change avatar-to-prefix spacing.

  Current SwiftUI composition combines `resolvedInlineSpacing()` with an
  additional legacy trailing space when the prefix has no background, while
  CoreText export constructs `"prefix body"` and separately kerns a prefix
  background. Therefore multiplying only one literal or appending another
  ordinary space would not produce a stable 50% increase and would diverge by
  font/background/render route. Extend the closest shared prefix presentation
  plan with one scaled edge-gap metric derived from the current measured gap,
  use it exactly once between prefix and body in both SwiftUI and CoreText, and
  include it in line measurement/wrapping and background bounds. Keep the
  vertical-centering/default-style work in `SP8K4M2Q7V` and `SD8K4M2Q7P`
  otherwise unchanged; execute and physically verify these prefix items as one
  batch to avoid duplicate renderer edits.

  Follow-up `PG9K4M2Q7V` replaces the fixed-only result with a per-speaker
  `Prefix Spacing` slider inside Prefix Style. Preserve the already implemented
  `1.5×` current effective gap as displayed/stored `0%`, so existing projects,
  missing fields and Reset remain pixel-identical at zero. Store one signed
  adjustment in each `SubtitlePrefixStyle`; use `-100%...+100%` in `5%` steps,
  where `-100%` reaches exactly zero edge-to-edge gap without overlap and
  `+100%` doubles the current effective gap. Apply the percentage to the one
  canonical measured gap after font/background resolution, not to an ordinary
  text space or one renderer's padding. Show the localized slider title and
  signed percent value, publish draft preview changes immediately, and persist
  only on the existing Subtitle Style Apply transaction. Cancel restores the
  opening value, Reset returns to `0%`, and save/reopen, My Defaults and presets
  retain each speaker's value. Keep main caption spacing, avatar-to-prefix
  spacing, authored prefix/SRT text and alignment unchanged. Extend Codable
  missing-field/clamp, all four speakers, min/zero/max, background on/off,
  custom font, wrap/measurement and SwiftUI/CoreText/export parity tests, plus
  physical slider and rendered-distance proof. Add
  `ios/Taption/Core/Common/Models/SubtitlePrefixStyle.swift`,
  `ios/Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift`,
  `Language/screens/subtitle_style.json`, generated localization resources and
  the focused prefix-style tests to this item's existing owner lane.

  Add deterministic 1.5-ratio tests across font sizes, custom fonts, scale
  factors and background on/off, plus preview/player/export pixel-metric parity,
  line-wrap boundary and unchanged serialized/SRT text tests. Physical proof
  must compare before/after edge distances at the same resolution and style on
  iPad and compact iPhone; source-only spacing assertions are insufficient.

- [ ] `ZF9K4M2Q7P` Reverse the completed low-zoom subtitle shading behavior:
  zooming out must never
  recolor a subtitle-segment background toward white or toward its border
  color. Delete `SegmentTimelineLowZoomSubtitleShadingPolicy` and every call to
  its zoom-dependent `fraction`/`color`/`uiColor` path. The direct cause is now
  source-confirmed: below `50%` that policy interpolates both inactive and
  selected fills toward their stroke colors, reaching the stroke color at
  `0%`; a theme with a white/light segment stroke therefore turns the complete
  segment background white. The policy currently feeds the retained vector
  host configuration in `SubtitleFrameTrackView`, the rasterized static cache
  in `SubtitleTimelineStaticSurfaceCache`, and the SwiftUI canvas fallback in
  `SegmentTimelineChromeLayers`, so deleting only one renderer would leave a
  pinch/release flash and inconsistent playback output.

  Keep every normal state-owned fill exactly invariant across `0...100%` zoom:
  inactive, active/selected, gap, merge-preview, overlap, trim/reorder and
  white-mode/theme states retain their existing non-zoom semantic colors. Show
  density only through the existing exact projected outline/line primitives:
  preserve `SegmentTimelineSubtitleVisualLODPolicy` box/line/subpixel behavior,
  per-segment borders and grouped-run `internalSeparatorXs`, so only pixels
  where those lines actually overlap or converge become visibly denser through
  normal compositing. Do not synthesize density by filling the block, blending
  its background, changing alpha by zoom, widening unrelated borders or
  changing segment geometry, frame projection, text, selection, hit targets or
  edit availability.

  Remove the now-unneeded zoom input from static fill preparation, canvas
  equality and cache keys wherever it has no remaining non-color owner. Also
  remove the older dormant low-zoom background mechanism instead of retaining
  dead wrappers: `SegmentTimelineLowZoomVisibilityPolicy` currently always
  returns false while both render paths still branch through it, and
  `lowZoomAggregatedSubtitleFill` remains a palette role used only by those dead
  branches. Preserve the independent low-zoom quantization/coalescing and
  outline/line LOD performance paths.

  Replace the obsolete monotonic-white-shading test with fill-invariance tests
  at `0/25/50/100%` for all semantic states and themes across retained, static
  and SwiftUI fallback paths. Add exact line-overlap/convergence, internal
  separator, pinch/release parity, cache-key and no-flash regressions, then
  physically screen-record a continuous `100% -> 0% -> 100%` pinch on iPhone
  and iPad to prove that backgrounds never change while converging lines remain
  visible. Provisional allowlist:
  `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`,
  `ios/Taption/UI/Release/SegmentTimelineChromeLayers.swift`,
  `ios/Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift`,
  `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`,
  `ios/Taption/UI/Release/SubtitleFrameTrackPreparationCache.swift`,
  `ios/Taption/Core/Engine/Presentation/SegmentTimelineLowZoomVisibilityPolicy.swift`,
  `ios/Taption/UX/Common/EditorChromePalette.swift`,
  `ios/TaptionTests/UX/SegmentTimelineChromeStyleResolverTests.swift`,
  `ios/TaptionTests/UX/SegmentTimelineLowZoomVisibilityPolicyTests.swift`,
  `ios/TaptionTests/UX/SubtitleFrameTrackPreparationCacheTests.swift`,
  `ios/TaptionTests/UX/TimelineSegmentSurfaceHostTests.swift`, `temp.md`, and
  generated `ios/Reports/ZF9K4M2Q7P-*` evidence only. Reconfirm and narrow the
  allowlist before the first implementation edit.

# Auto Caption stage-handoff latency

- [ ] `AP8K4M2Q7X` Reduce the visible and real handoff delay from Auto Caption
  to Cut Analysis and from Cut Analysis to Speaker Recognition, with priority
  on the long Cut Analysis finishing tail. Preserve the required order and do
  not start Speaker Recognition against subtitles that have not received the
  final validated cut alignment.

  Current status (2026-08-25): generation-qualified terminal handoff and
  instrumentation are in place, and sealed v1.2 full diagnostics run off-main.
  The remaining long v1.3 Cut tail is blocked on corpus admission and physical
  gates; keep this item unchecked.

  Current source exposes three distinct delay owners that must be measured
  separately before changing behavior. The combined-run coordinator polls each
  stage every `80 ms` and treats the stage as unfinished while either its
  public progress/state or its underlying task remains non-nil. The Whisper
  path keeps its task alive after the final subtitle packet while it prewarms
  the timeline, refreshes the model checksum, releases runtime caches, builds
  diagnostics, refreshes lint, promotes source subtitles and schedules
  remainder recognition. The Cut Analysis path reserves its last 10% for
  diagnostics/recovery, calls transition diagnostics after every sealed-runtime
  analysis, may run a second precise recovery pass, then performs candidate
  merge, duplicate-safe split reconciliation, subtitle alignment, Undo/save
  and media finalization plus per-boundary logging on the main actor before it
  clears `cutBoundaryDetectionTask`. The next stage cannot begin until all of
  that tail completes, even when the canonical result needed by the next stage
  is already available.

  The physical-iPad candidate-162 package
  `TaptionLogs-20260824-155223.txt.gz` now distinguishes the dominant delay.
  On the 76,074-frame Audi source, sealed v1.2 plus recovery completed in
  `3,559.934 s`. The bounded log still spent `175.354 s` moving from
  `97.674%` to `100%`, including `81.194 s` from `99%` to `100%`. By contrast,
  scan completion to Speaker Recognition start was `290 ms`, and the published
  cut-stage terminal event to Speaker Recognition start was only `25 ms`;
  diarization then completed in `8.925 s`. All four combined stages ended
  `ok`. MetricKit for build 162 reports one CPU exception but zero crash, hang,
  watchdog, memory-limit exit and abnormal exit. Therefore this run rules out
  the coordinator handoff itself as the reported multi-minute delay and makes
  the analyzer/recovery finishing tail the first optimization owner. Keep the
  coordinator rewrite conditional on a separately measured Auto Caption
  handoff regression.

  Add timestamps to the existing run/stage logs for: last Auto Caption result
  publish, required correction/alignment commit, recognition state terminal,
  recognition task terminal, Cut Analysis request/start, analyzer result,
  transition-diagnostics start/end, recovery start/end, last boundary publish,
  final edit commit, cut task terminal, speaker request and speaker task start.
  Report actual processing time separately from coordinator-only handoff time,
  main-actor time and optional maintenance time. Reproduce on the same long Audi
  source, device, build, charger, thermal state and Cut Analysis level before
  choosing the slow owner; an `80 ms` polling ceiling alone must not be claimed
  as the multi-second cause without those measurements.

  In the existing combined-run owner, replace task-lifetime polling with an
  explicit generation-qualified terminal result from each stage. Auto Caption
  becomes handoff-ready immediately after the final canonical subtitle packet,
  requested word corrections and required timing publication are committed;
  checksum refresh, cache release, lint, source-domain promotion and other
  non-blocking maintenance continue outside the next-stage dependency. Cut
  Analysis becomes handoff-ready only after its validated final frames,
  required recovery, candidate merge, split reconciliation, subtitle snap and
  single Undo/document/save commit are synchronously visible. Move only
  diagnostics serialization, per-boundary completion logging, cache cleanup and
  media work proven not to affect those canonical results off the critical
  handoff path. Cancellation, media revision changes and late callbacks must
  invalidate the generation and may never advance a new run.

  Optimize the Cut Analysis tail at its measured source. Do not run a full
  transition-diagnostics pass merely for logging when the accepted result
  already makes recovery unnecessary; request the minimum cached or
  level-qualified diagnostics needed by the recovery decision. When recovery
  is required, constrain it to unexplained transition peaks and reuse prepared
  frames/features instead of reopening or rescanning the complete asset. Batch
  final candidate merge and one edit transaction, and keep large diagnostic
  field assembly and file logging off the main actor. Do not skip refinement,
  weaken the exact-frame validator, drop zero-candidate recovery, start speaker
  recognition early, or trade cut accuracy for a faster progress bar.

  Reuse the completed Auto Caption audio artifact for Speaker Recognition only
  when its source revision, sample format and full requested range match the
  diarization extractor contract; otherwise keep the current extractor. A
  bounded model/audio prewarm may overlap non-CPU-heavy cut finalization only
  when memory and thermal budgets allow, but actual diarization starts after
  the cut/subtitle commit. Publish the next stage label/progress in the same
  main-actor turn as the preceding stage terminal result so the UI never sits
  at a completed stage with no active successor.

  Add deterministic stage-generation, cancellation, late-callback,
  canonical-result-before-handoff, optional-maintenance non-blocking,
  diagnostics/recovery routing, single-commit and shared-audio eligibility
  tests. On device, require coordinator-only handoff p95 at or below `100 ms`
  for both transitions, quantify the Cut Analysis post-analyzer tail before and
  after, and accept the optimization only with identical detected frames,
  split topology, subtitle timing/speaker input, saved project, diagnostics
  classification and no higher peak RSS or thermal regression.

# Clip Transition popup chrome, fixed size and defaults

- [ ] `CT8K4M2Q7P` Apply the app's canonical in-app popup chrome and semantic
  theme colors to the Clip Transition popup. Replace its locally assembled
  background, border, radius and shadow with the existing
  `taptionMainScreenPopupChrome` contract and use the shared control/button
  metrics where equivalent behavior already exists; keep the scrim tap-to-
  cancel and interior tap consumption unchanged. Every accent theme must resolve
  through `TaptionThemeKit` adapters, with no new raw color or duplicated popup
  constants.

  Fix the outer popup to the full Dissolve-control dimensions so switching
  between None and Dissolve never changes its width or height. Use the current
  expanded Dissolve layout as the size contract, reserve the conditional
  control/message region, and put overflow inside the card when compact iPhone,
  Dynamic Type or short safe-area height cannot fit it; do not scale text below
  accessibility requirements or let the card exceed safe-area margins. The
  current view uses `maxWidth: 480` with content-driven height and hides all
  transition controls for None, so the card visibly resizes and bypasses the
  shared popup modifier.

  For a new hard-cut pair, initialize the draft as Dissolve, duration exactly
  `0.5 s` quantized once to the project FPS, and Audio Dissolve on. The current
  duration is already `0.5 s`, but the new draft begins as None with audio mode
  `.none`. Resolve audio availability asynchronously without flashing the
  toggle: retain the requested-on draft while probing, then use equal-power
  audio when at least one adjacent clip has supported audio; if both sides are
  silent or the effect does not support audio, show the existing disabled/off
  effective state. Opening an existing transition must preserve its stored
  effect, exact duration frames and audio mode rather than applying new
  defaults. Cancel remains non-mutating and Apply remains one document/Undo/save
  commit with exact frame and export parity.

  Add focused source/rendered tests for shared popup chrome, semantic colors in
  every theme, identical None/Dissolve card bounds, safe-area/compact/Dynamic
  Type containment and unchanged scrim behavior. Add new-versus-existing draft
  tests at 23.976, 29.97, 59.94 and integer FPS, plus delayed audio discovery,
  one-sided audio, both-silent, unsupported/unknown effect, cancel/apply and
  reopen persistence. Physically verify popup geometry and colors on iPad and
  compact iPhone, and separately confirm preview/export carry the exact 0.5 s
  video dissolve and equal-power audio curve.

- [ ] `TU9M4Q2K7P` Extend `CT8K4M2Q7P` without duplicating its popup chrome or
  transition-default work: make every control inside the Clip Transition popup
  use the exact Settings popup UI language. This includes the title and label
  hierarchy, setting-card rows, effect segmented control, duration slider and
  value/editor treatment, audio toggle, and the footer's secondary Cancel and
  primary Apply buttons, with the same semantic theme colors, metrics, disabled
  state, hit targets and accessibility behavior. Preserve the existing wording,
  transition/effect semantics, duration and audio behavior, scrim-tap cancel,
  frame-exact draft preview and one-time Apply commit. Do not copy another set
  of visual literals: extract or reuse the narrow Settings-popup primitives in
  `EditorSettingsPopupView+Common.swift` and
  `EditorSettingsPopupComponents.swift`. The direct mismatch is that
  `ClipTransitionEditor.swift` already uses the shared outer popup chrome but
  still builds its title, Picker, Slider, Toggle and footer buttons from local
  controls and metrics instead of the Settings popup components.

  Make popup presentation mutually exclusive in the requested direction. If
  any other editor popup or popup menu is requested while a Clip Transition
  draft is open, synchronously call the existing
  `cancelNLEClipTransitionEdit()` path before the new popup becomes visible.
  This must restore the baseline transition, stop draft preview, avoid document,
  Undo and save mutations, and never Apply or stack the transition popup behind
  the new one. The direct cause of the current stacking risk is split ownership:
  the transition overlay is model-owned at `ContentView`, while Settings,
  subtitle style/export, Auto Caption, project, chapter/video info,
  timing/split/merge and other editor popup routes are local to `EditorCanvas`.
  Add one narrow callback/routing seam between those owners and route every
  popup/menu presentation through it; do not add NotificationCenter or a
  recurring coordination mechanism.

  Focused validation: extend `ClipTransitionEditorTests` for shared component
  and semantic-style parity, Cancel/Apply states and compact/Dynamic Type
  layouts; extend popup routing/source tests for cancellation-before-publish
  ordering across every opening route, preview restoration and zero
  document/Undo/save mutation. Run localization and documentation checks only
  if their owned files change, then verify the rendered popup and cross-popup
  cancellation separately on iPhone and iPad. Provisional implementation
  allowlist: `ClipTransitionEditor.swift`,
  `EditorSettingsPopupView+Common.swift`,
  `EditorSettingsPopupComponents.swift`, `EditorCanvasView.swift`,
  `EditorCanvasView+Popups.swift`, `ContentView.swift`,
  `ContentViewModel+NLEClipTransition.swift`,
  `ClipTransitionEditorTests.swift`, `EditorTouchWidgetPopupZOrderTests.swift`,
  `EditorCanvasPopupKeyboardCleanupSourceTests.swift`, `temp.md`, and generated
  reports. Reconfirm and narrow this allowlist before the first implementation
  edit.

# Hardware volume buttons and volume widget synchronization

- [ ] `VB8K4M2Q7P` Keep the device hardware Volume Up/Down buttons and Taption's
  video volume widget bidirectionally synchronized through the system output
  volume as the single authority. A hardware-button change must immediately
  update the widget fill, speaker/mute glyph, accessibility percentage and the
  iPhone corner-button state; a widget drag or mute tap must change system
  output volume, and the next hardware press must continue from that same
  value. When the iPhone widget is hidden, retain the newest hardware value so
  opening it never flashes or restores a stale level. Do not introduce a
  separate AVPlayer gain curve: keep player volume normalized and system output
  as the audible owner.

  Current source already intends this contract: widget changes call
  `SystemVolumeBridge`, and `AudioSessionVolumeObserver` observes
  `AVAudioSession.outputVolume` for hardware/Control Center changes. The
  observer is a process singleton with one replaceable callback and one global
  `startObserving`/`stopObserving` lifetime, while video-panel instances can
  coexist during layout/fullscreen transitions. One disappearing instance can
  therefore stop observation or leave a callback owned by a stale panel.
  Additionally, updates are discarded while `isVolumeInteracting`, so a final
  system acknowledgement racing the interaction end can leave the displayed
  value stale. Reproduce first with logs that identify panel/observer owner,
  hardware event value, widget binding value, interaction phase and system
  readback; distinguish lifecycle ownership, callback replacement and
  acknowledgement-race hypotheses before editing.

  Fix the measured closest owner with explicit subscriber/owner identity and a
  latest-value snapshot; do not add another volume coordinator. A stale panel
  may unsubscribe only itself and may not stop a live panel's observation.
  During a widget drag, ignore only echo updates that match the in-flight
  request; queue a genuinely different hardware value and reconcile once the
  drag ends. Publish the reconciled widget state on the main actor in the same
  callback, preserve mute restore volume, keyboard retention and exclusive
  slider gestures, and handle audio-route/background/foreground changes by
  reading the current system output rather than cached player state.

  Add deterministic multi-panel subscribe/unsubscribe, stale-owner teardown,
  hardware-during-drag, delayed bridge acknowledgement, mute/restore, hidden
  iPhone widget, fullscreen/layout transition and route-change tests. On real
  iPad and iPhone, verify repeated hardware Up/Down, widget drag, widget mute,
  Control Center and wired/Bluetooth route changes while stopped and playing;
  record system readback separately from the visible widget and audible output.

# Project Browser swipe edit, title and memo

- [ ] `PO8K4M2Q7P` In Project Open, a right-to-left swipe on a project card must
  reveal a trailing Edit action with a pencil icon. Tapping Edit opens one
  app-styled editor for both Project Title and an optional multiline Memo;
  saving applies both values together. Keep the existing row tap-to-open,
  long-press actions and destructive delete behavior, and disable full-swipe
  execution so an ordinary horizontal gesture cannot mutate metadata. The
  current browser exposes only a leading-edge Delete swipe and keeps Rename in
  a long-press menu/one-field system alert, so the requested discoverable edit
  path and memo do not exist.

  Continue treating title editing as the existing managed-project rename: use
  the validated filename stem, rename the folder/FCPXML/generated assets
  atomically, preserve external source references, and surface duplicate-name
  resolution through the final displayed title. Add a small versioned project-
  browser metadata sidecar in the managed project folder for the memo rather
  than inserting Taption-only data into standard FCPXML. `LocalAISSProjectStore`
  owns atomic sidecar read/write and rename/duplicate/delete/archive movement;
  `RecentProjectEntry` carries the decoded display value; `ProjectBrowserView`
  owns only draft/edit presentation. Define these state/runtime/persistence
  owners in `FEATURE_BOUNDARIES.md` before implementation. Preserve old projects
  with no sidecar as an empty memo, reject corrupt/oversized sidecars safely,
  and never alter the project modification date merely by listing it.

  Show a non-empty memo immediately below Video Location in the project card.
  Use a distinct semantic theme color such as the current palette accent text,
  not a hard-coded RGB value, while keeping readable contrast in every theme;
  allow the memo to wrap instead of middle-truncating it like a path. Use a
  localized Memo label, editor title, placeholder, Save/Cancel and accessibility
  copy from `Language/screens/projects.json`. Normalize surrounding whitespace
  and line endings; unless the execution interview changes it, use a bounded
  `500`-character multiline memo and treat an empty saved value as sidecar-field
  removal. Cancel leaves both title and memo untouched, and a partial rename or
  memo-write failure rolls the complete edit back.

  Add gesture/source tests for trailing right-to-left Edit disclosure, no full
  swipe, row-open isolation and retained long-press/delete actions. Add store
  tests for legacy empty memo, Unicode/multiline normalization, bounds, corrupt
  sidecar, atomic rollback, rename, duplicate, delete, export/import and title
  collision handling. Add rendered/localization/accessibility tests for the
  combined editor and memo placement/color/wrapping. Physically verify touch
  and trackpad swipes, keyboard Save/Cancel, reopen persistence and card layout
  on iPad and compact iPhone; file mutation proof and visible swipe behavior
  remain separate evidence.
# TP8K4M2Q7P execution status (2026-08-24)

- Source implementation is frozen in `167e30c28`: bundled JSON factory
  defaults, saved/recent/project precedence, Auto Caption defaults, project
  title/memo editing, hardware-volume synchronization, clip-transition defaults
  and popup containment, prefix preview/export parity, and load-time subtitle
  flash suppression are implemented.
- Generic iOS `build-for-testing`, localization generation, JSON validation and
  diff checks pass. No simulator was launched and no test suite was executed,
  per the owner instruction.
- Keep `SF8K4M2Q7P`, `SD8K4M2Q7P`, `AD8K4M2Q7P`, `IS8K4M2Q7P`,
  `PR8K4M2Q7P`, `CT8K4M2Q7P`, `VB8K4M2Q7P` and `PO8K4M2Q7P` open only for
  fresh iPad/iPhone install/readback and real touch/render/runtime proof. Delete
  each item after that named physical evidence passes.
- Cut v1.3 remains corpus-gated planning work. Runtime `1.2.0` is unchanged.
- Independent review found and closed the partial transition-audio probe race;
  because build 164 had already been cut and pushed, the corrected distribution
  candidate is `00.01.64 (165)`.

# QA9M4Q2K7P current-tree source audit (2026-08-25)

- Do not reopen `SP9G4M2Q7R`, `DV9G4M2Q7T`, `SL9T4M2Q7P`,
  `AF9T4M2Q7P` or `ZF9K4M2Q7P` as source tasks. Current source already owns the
  shared top-rail gap, body-only divider geometry, clamped one-step slider-end
  buttons, pan-invariant subtitle-arrow resolution and zoom-invariant segment
  fills. Their unchecked state is physical render/touch acceptance only.
- The nearest current-tree layout, arrow, fill and Settings suites are 189/189
  PASS in `ios/Reports/QE9M4Q2K7P-source-complete-audit-r4.xcresult`. A broader
  233-test audit exposed one unrelated existing keyboard-layout expectation
  (`landscapeKeyboardEditingFramesKeepTouchWidgetSpaceWhenSegmentsLiftAsWholePanel`)
  and otherwise passed 232 tests; this batch did not change that owner or hide
  the failure.
- `LE9K4M2Q7V` already contains the exact viewport-box and presentation-identity
  repairs, but remains open for same-project current-candidate frame-sync/log
  reproduction and the named physical interaction proof. Do not infer a new
  source failure from the older build-166 package alone.

# PV-007 continuation

The Clip Reorder implementation requests listed below (`CR9L4Q2K7M`,
`CT9M4Q2K7P`, `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P`) are source-complete
in candidate 168. Their unchecked state now means physical acceptance evidence
only; do not repeat their implementation unless a same-candidate device failure
is first reproduced and re-diagnosed. `RS8P7V2K4M` and durable `PV-007` own the
remaining gate.

- [ ] `RS8P7V2K4M` Continue the existing durable `PV-007` Clip Reorder physical
  gate without reopening completed source work. The exact company-test binary
  is `cc72f7ad20e513d0243ffd903271491a625a91a0`, `00.01.67 (168)`; its archive,
  distribution IPA/version/build/SHA/signature readback, upload, App Store
  Connect `VALID` processing and `Internal` group association are complete.
  Earlier candidate-166 installs and logs do not establish candidate 168.
  Continue at the first unproved gate: physical install plus embedded-SHA
  readback, then separate app launch/current log and real owner-touch PV-007
  behavior on iPad and iPhone. TestFlight-client display is also unobserved; the
  owner-canceled XCUITest remains unrun.

- [ ] `CR9L4Q2K7M` Reopen only the failed thumbnail-swipe part of `PV-007` on
  iPhone: while the Clip Reorder window is open, a horizontal drag that starts
  on any clip thumbnail must scroll the filmstrip whether that clip is already
  selected or becomes selected on touch-down. The current view attaches both a
  zero-distance selection `DragGesture` and the delayed long-press/reorder drag
  to every thumbnail; publishing selection also triggers an active-clip change
  that programmatically recenters the strip. That overlapping ownership is the
  current source-level cause candidate for the reported `select then stop`
  behavior, and the existing policy tests do not exercise real ScrollView pan
  arbitration. During implementation, distinguish it on-device, then keep
  touch-down selection visual state without issuing selection-driven recentering
  or retaining thumbnail drag ownership once horizontal movement claims scroll.
  Preserve the fixed stationary `0.5`-second lift promotion; only after that
  promotion may reorder drag disable scrolling. Preserve shared upper-region,
  thumbnail-strip and seek-bar position, bounds, edge auto-scroll, Reset/Confirm
  semantics, clip timing/order truth and the completed `CR8N5Q2K7M` behavior.
  Add focused selected/unselected swipe-ownership, tap-selection and delayed-lift
  regression coverage, then require physical iPhone slow/fast left/right swipe
  proof before returning `PV-007` to PASS. Allowlist:
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`,
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`, `temp.md`, and
  generated `ios/Reports/CR9L4Q2K7M-*` evidence only.

- [ ] `CT9M4Q2K7P` Fix missing or late Clip Reorder thumbnails with an
  actual-render-size decode path. The current thumbnail view always requests the
  global `280x116pt` maximum multiplied by display scale—up to `840x348px`—even
  when the compact iPhone card is much smaller. The non-lazy strip instantiates
  every card, each cache miss creates its own asset/generator work, and there is
  no visible-first concurrency bound; a decode failure is silently left as the
  permanent placeholder for that request identity. These are the source-level
  cause candidates to distinguish with first-paint, decode-count and failure
  measurements on the reported physical project. Compute the pixel request from
  each card's resolved on-screen size and live display scale, rounded into a
  small stable cache bucket and never above the rendered pixel budget. Keep the
  full strip layout needed for drag geometry, but admit only a bounded number of
  visible and near-viewport decodes at once, prioritize the selected/visible
  cards, cancel obsolete offscreen requests, coalesce identical in-flight work
  and retain bounded decoded images by their source revision and pixel bucket.
  Add one bounded fallback for a valid local frame that fails to generate and
  record failure/latency without retry loops; Photos/iCloud-unavailable media
  must remain distinguishable from scheduling delay. Do not upscale, decode the
  entire source into memory, lower visible quality, alter aspect ratio, clip
  order/timing, selection/drag behavior or the `0.5`-second lift contract. Add
  focused actual-size/pixel-budget, priority/concurrency, cancellation,
  coalescing, cache-revision and failure-fallback tests, then physically verify
  first-visible paint, zero persistent blanks, fast scroll refill, memory and
  213-clip responsiveness on iPhone. Integrate with `CR9L4Q2K7M` in one serial
  owner lane because both touch the same view. Allowlist:
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`,
  `ios/TaptionTests/UX/TrackpadSpecialTouchAreaViewTests.swift`,
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`, `temp.md`, and
  generated `ios/Reports/CT9M4Q2K7P-*` evidence only.

- [ ] `RH9M4Q2K7P` Show an immediate red border when a long press has actually
  promoted a clip into movement state in both the owner's clip-segment movement
  flow and Clip Reorder. Keep ordinary selection in its existing selection
  color; switch only the moving clip's visible border to the semantic
  `destructiveAccent` in the same promotion callback, retain it through drag and
  edge auto-scroll, and restore the normal selected/unselected border on drop,
  cancel or recognizer loss. Current Clip Reorder source already assigns
  `destructiveAccent` to its local dragged slot and lifted thumbnail, so first
  distinguish on-device whether the reported surface never receives the moving
  state, the lifted overlay is not the visible surface, or the theme token is
  not visibly red. Current normal `NLEClipStripView` deliberately has no clip-body
  long-press move recognizer and owns only selection/seek, so identify the exact
  owner-named clip-segment movement surface before editing rather than restoring
  the retired direct-strip reorder path. Reuse one movement-border state policy;
  do not hard-code RGB values, change border thickness/layout, start movement
  before the fixed hold threshold, recolor neighboring clips, or alter order,
  timing, Undo/save, scrolling and `CR9L4Q2K7M`/`CT9M4Q2K7P` behavior. Add focused
  idle/selected/armed/moving/drop/cancel state tests and physical iPhone proof
  that red appears exactly at promotion on both named surfaces. Provisional
  allowlist pending that surface distinction:
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`,
  the closest existing clip-segment movement presentation owner confirmed from
  live evidence, its focused test owner, `temp.md`, and generated
  `ios/Reports/RH9M4Q2K7P-*` evidence only.

- [ ] `CS9M4Q2K7P` Recompose the Clip Reorder widget so the clip cells begin
  directly below the playback bar instead of below the current expanding empty
  pan surface. Under every clip thumbnail, show that clip's first real subtitle
  and let the read-only subtitle column use the remaining vertical space down to
  the bottom filmstrip seeker bar. The current presentation descriptor contains
  only clip image/name/frame data, while the document snapshot already carries
  canonical subtitles and the reorder preview already precomputes clip-owned
  subtitle placement; derive the first subtitle once at session entry from that
  existing ownership truth instead of rescanning or remapping rows during drag.
  Exclude gap/loading rows, use earliest clip-local source order with stable-ID
  tie-breaking, carry the same text with its clip through preview/reset/confirm,
  and reserve an aligned empty subtitle area for clips with no subtitle. Keep
  thumbnail width and subtitle-column width identical, align text at the top,
  preserve authored line breaks and clip overflow at the seeker boundary rather
  than changing the widget's outer size. Horizontal swipes beginning on the
  thumbnail or subtitle column must move the same bounded filmstrip; subtitle
  text is not editable and must not steal selection, delayed lift or seeker
  input. Keep long-press reorder promotion on the thumbnail, and make the lifted
  visual and insertion geometry remain attached to the same stable clip while
  its subtitle column follows the permutation. Preserve frame/subtitle truth,
  first/last bounds, compact iPhone layout, accessibility, Reset/Confirm mutation
  boundaries and `CR9L4Q2K7M`/`CT9M4Q2K7P`/`RH9M4Q2K7P` behavior. Add focused
  first-subtitle ownership, split-boundary, no-subtitle, reset/permutation,
  vertical-layout and shared-scroll hit-routing tests, then verify portrait and
  landscape iPhone rendering and touch physically. Integrate in the same serial
  Clip Reorder owner lane. Allowlist:
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderModeCoordinator.swift`,
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`,
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`,
  `ios/TaptionTests/UX/TrackpadSpecialTouchAreaViewTests.swift`, `temp.md`, and
  generated `ios/Reports/CS9M4Q2K7P-*` evidence only.

- [ ] `PW9M4Q2K7P` Add Settings -> Display -> `Main Playback Widget` with the
  localized choices `Top` and `Bottom` (`메인 플레이백 위젯`, `상단`, `하단`).
  The existing settings model already persists five detailed playback-widget
  slots and `FactoryDefaults.json` already owns `topOfTouchpad`; the missing
  pieces are a binary settings projection and a transient Clip Reorder override.
  Preserve decoding of all five legacy positions and the existing five-guide
  direct reposition gesture: the settings row displays each legacy slot by its
  top/bottom lane, selecting Top writes exact `topOfTouchpad`, and selecting
  Bottom writes exact `bottomOfTouchpad`. Factory reset and a new installation
  must continue to resolve to Top. Define one pure effective-position policy:
  while Clip Reorder is active, render and reserve layout using exact Top even
  when the stored preference is Bottom; do not mutate settings, project data,
  Undo, save state or My Defaults, and restore the stored Bottom immediately on
  cancel/confirm/forced exit. Disable/ignore playback-widget reposition commits
  during that forced-top session so the temporary override cannot be persisted.
  Apply the same effective value to the transport, timeline lane reservation,
  playhead/time-frame presentation and compact/landscape layout rather than
  moving only the visible pill. Keep keyboard-edge and already-anchored phone
  constraints authoritative where no alternative lane physically exists. Add
  localized visible/accessibility/detail copy through the catalog, update the
  matching Help contract, and add focused legacy migration, Top/Bottom menu,
  factory reset, stored-Bottom -> reorder-Top -> exit-Bottom, cancel/confirm and
  no-persistence tests plus physical iPad/iPhone layout proof. Integrate with the
  serial Clip Reorder batch without changing its clip/subtitle behavior.
  Allowlist: `ios/Taption/UX/Common/EditorInterfaceSettings.swift`,
  `ios/Taption/ContentView.swift`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift`,
  `Language/screens/settings.json`, `Language/screens/help.json`, localization
  pipeline outputs, `ios/TaptionTests/UX/EditorInterfaceSettingsTests.swift`,
  `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`, `temp.md`, and
  generated `ios/Reports/PW9M4Q2K7P-*` evidence only.

# Consent-gated problem-report email

- [ ] `BR9K4M2Q7V` Change Settings -> System -> Report a Problem from the
  current generic Mail/Messages/AirDrop share sheet to a consent-gated Mail
  flow addressed to `builday365@gmail.com`, with the newly generated recent
  diagnostics package attached automatically. Tapping the row must first open
  the app's standard message popup. The popup identifies the destination only
  as Taption Support, does not display the raw address, states the troubleshooting
  purpose and exact attachment categories/covered time/size, and shows an
  unchecked `I agree to attach and send recent diagnostic logs` checkbox. Keep
  Send disabled until the user checks it; Cancel creates no mail and transmits
  nothing. Never persist or preselect this consent, and do not treat opening the
  popup as consent.

  After consent, build one bounded external-report package from the most recent
  available app/interaction/crash evidence, attach it with the correct gzip MIME
  type, prefill the localized subject/body, place the support address in Bcc,
  and present Apple's standard `MFMailComposeViewController`. The user must
  still review and explicitly tap Send or Cancel in the system composer; do not
  send silently, upload to a backend or report queued mail as delivered. Delete
  the app-owned temporary attachment after the composer finishes and log only a
  non-identifying prepared/presented/sent/cancelled/failed result.

  The requested sender and recipient secrecy have platform limits that must be
  kept honest. MessageUI uses a Mail account configured on the device, but the
  app cannot discover or force the current iCloud email address; use the
  composer-selected account and let the user select iCloud when more than one
  account exists. Bcc keeps the support address out of the ordinary To field and
  out of other recipients' delivered headers, but Apple owns the composer UI
  and may expose its Bcc field when the user expands it. Do not modify or cover
  the system view hierarchy to claim the address is absolutely invisible. If
  `canSendMail()` is false, show localized Mail-configuration guidance and do
  not create or transmit a package. Official platform contract:
  `developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller`.

  Do not attach the current generic package unchanged. It embeds complete
  automation/interaction log files, and its user-content masking is deliberately
  disabled for internal/TestFlight channels, so those builds can contain exact
  project/media names and paths. Create an external-report mode that forces
  sanitization on every channel without weakening the separate internal-device
  evidence logs: remove subtitle/free text, Apple ID/email, full paths, original
  filenames/project names, security bookmarks/tokens and unsupported payloads;
  retain only bounded event vocabulary, timing/frame counts, app/build/OS/device
  class, masked stable correlation tokens, storage totals and minimal crash/hang
  summaries required for support. Fail closed if sanitization, readback or
  attachment creation cannot be verified. The consent popup must accurately
  describe the resulting package rather than promise that logs are anonymous.

  Integrate this collection/recipient/purpose/retention/deletion fact with the
  `PP9K4M2Q7P` privacy-policy and App Store privacy-answer audit. Apple's current
  App Privacy rules may permit optional-disclosure treatment only when every
  criterion for infrequent, optional, clearly disclosed and affirmatively
  submitted customer-support data is actually met; do not infer `Data Not
  Collected` from the checkbox alone, and keep any App Store Connect publication
  as a separate owner-authorized external write. Before implementation, register
  consent state, external-package policy and Mail presentation ownership in
  `FEATURE_BOUNDARIES.md`/`CODEMAP.md`.

  Add focused unchecked/checked/cancel/reopen consent, no-package-before-consent,
  Mail unavailable, recipient/Bcc, attachment MIME/readback, bounded recent
  window, forced all-channel redaction, forbidden secret/user-content sweep,
  composer result/temporary cleanup, localization/accessibility and compact
  iPhone/iPad popup tests. Run localization/documentation validation, diagnostics
  and MessageUI tests, a serialized generic iOS build, and separate physical
  proof that consent, attachment, sender-account selection, Send and Cancel work
  on iPhone/iPad; actual delivery/read receipt remains separate evidence.
  Provisional allowlist:
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift`,
  `ios/Taption/UI/Release/EditorCanvasView.swift`,
  `ios/Taption/UI/Release/EditorCanvasView+Popups.swift`,
  `ios/Taption/UI/Release/BugReportShareSheetPresenter.swift` or its narrow
  MessageUI replacement, `ios/Taption/Core/Common/Diagnostics/BugReportPackage.swift`,
  `ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift`,
  `ios/Taption/Core/Common/Diagnostics/DiagnosticsUserContentMask.swift`,
  the existing root callback owner in `ios/Taption/ContentView.swift`,
  `Language/screens/settings.json`, `Language/screens/help.json`, generated
  localization resources, `ios/TaptionTests/UI/BugReportShareTests.swift`,
  focused diagnostics masking/package tests, Xcode framework membership only if
  MessageUI requires it, `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md`, `temp.md`, and generated
  `ios/Reports/BR9K4M2Q7V-*` evidence only. Reconfirm and narrow the privacy and
  mail-presentation boundary before the first implementation edit.

# Compact top-left menu layout

- [ ] `MW9K4M2Q7V` Minimize the red-boxed menu's rendered horizontal and
  vertical footprint to the smallest size required by its visible controls,
  then align that compact menu to the top-left of its existing parent region.
  Preserve every control, label, order, action, touch target, accessibility
  frame and safe-area boundary; remove only unintended container expansion,
  flexible spacers or max-width/max-height frames that make the menu occupy
  unused space. The screenshot is the visual scope contract, but the supplied
  path `/Users/u_mo_c/Downloads/스크린샷, 2026-08-24 오후 10.57.10.png` is not
  present in the current workspace, so the exact menu, source owner, target
  bounds and allowlist remain unresolved until the image is reattached or made
  readable. Do not infer a different menu from nearby screenshots. After the
  target is recovered, inspect the closest `CODEMAP` owner, use intrinsic
  content sizing plus top-leading alignment without shrinking hit areas, and
  add compact iPhone/iPad, Dynamic Type, localization, safe-area and physical
  touch/layout proof. Provisional allowlist: the recovered menu's single
  closest UI owner, its focused layout test, `temp.md`, and generated
  `ios/Reports/MW9K4M2Q7V-*` evidence only.

# Candidate 168 physical validation

- [ ] `IP9D4M2Q7T` Validate the implemented batch and its performance claims on
  the 12.9-inch iPad Pro without treating TestFlight availability, download or
  installation as touch proof. Source implementation and focused tests are
  complete in exact binary candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`, `00.01.67 (168)`; its archive,
  signed IPA readback, upload, `VALID` processing and `Internal` group
  association have passed. Do not rebuild, bump or modify this implementation
  merely to resume validation.

  Record TestFlight-client display, install, installed version/build/embedded
  SHA readback, launch, current-session app log, console capture and direct
  visible/touch observation separately. XCUITest was owner-canceled and must not
  be resumed without renewed authorization. For any authorized performance
  harness, report p50/p95/max/count and threshold verdicts rather than merging
  the 240 Hz input and 120 Hz presentation budgets. Keep missing media, device
  lock and owner-only interaction as unmet preconditions instead of product
  failures.

  This iPad cycle does not close `PV-007` iPhone compact-width or owner-finger
  proof. Archive/upload/App Store Connect writes are already complete and are
  not to be repeated by this validation item.

# Clip Edit eight-card viewport density

- [ ] `CV8T5M2Q7N` In Clip Edit mode, size the horizontal filmstrip so one
  viewport shows exactly eight complete clip cards. The current implementation
  derives every card width from thumbnail height multiplied by that source
  clip's aspect ratio, then applies fixed 10 pt gaps and side padding; the
  visible count therefore changes with media aspect ratio, device width and
  orientation instead of following an eight-card layout contract.

  Add one pure layout policy that resolves a shared card-slot width from the
  live filmstrip viewport after its horizontal insets and seven inter-card
  gaps. Keep that eight-slot width when fewer than eight clips exist instead of
  stretching the remaining cards, and retain continuous horizontal scrolling
  for the ninth and later clips. Recompute the width on size-class, split-view
  and orientation changes without losing the selected clip or scroll position.
  Source thumbnails must preserve their aspect ratio without distortion inside
  the fixed slot, and stationary and lifted cards must use identical geometry
  so selection, 0.5-second lift, insertion thresholds and edge auto-scroll do
  not jump. Keep the three-row scrolling subtitle viewport, lower horizontal
  touchpad lane, contextual trash footer and exact project/timeline state
  unchanged.

  Preserve a distinct minimum 44 pt clip hit target; if a supported compact
  viewport cannot fit eight such targets even after reducing only filmstrip
  insets and spacing to their compact semantic minimum, stop before
  implementation and confirm the compact-layout exception with the owner
  rather than silently showing fewer than eight clips or overlapping targets.
  Decode thumbnails against the resolved display size rather than the former
  larger aspect-derived width. Add focused 1/7/8/9-plus clip, mixed portrait/
  landscape media, no-stretch, resize, scroll-retention, stationary/lifted
  geometry, hit-target, selection/reorder, thumbnail-budget and compact/regular
  iPhone/iPad layout tests plus simulator visual proof. Integrate with
  `CR8T4M2Q7V`, `TS8R4M2Q7V`, `SV8R4M2Q7V` and `CE8R4M2Q7V`; do not run
  XCUITest.

# Route upper-waveform dragging through touch-widget navigation

- [ ] `WD8T4M2Q9V` Make a one-finger horizontal drag on the upper waveform
  navigation surface move at the same responsive rate and through the same
  canonical navigation function as a drag on the Touch Widget. Current normal
  and landscape `WaveformPanelView` construction already sends its terminal
  frame callback to `scrubTrackpadPlayheadTimelineNavigation`, but the upper
  surfaces do not all share the Touch Widget's gesture-to-frame mapping:
  `TimelineViewportCanvas` maps the touched viewport position directly, while
  `SubtitleGlobalCanvasView` still reaches
  `scrubGlobalCanvasTimelineNavigation`, which enables overview seek throttling;
  the Touch Widget instead derives relative translation through
  `NLEDragSkimmingPolicy.translatedFrame` and then uses the unthrottled shared
  playhead route. Therefore do not merely raise an arbitrary sensitivity
  constant or add another callback wrapper.

  First identify the exact reported upper hit region by recording its surface
  role, recognizer samples, point delta, target-frame delta and callback source.
  Route that surface's one-finger drag through the Touch Widget's same anchor,
  direction, sensitivity/frame-mapping policy and
  `scrubTrackpadPlayheadTimelineNavigation` publication path, using a truthful
  waveform input source and no overview-only seek throttle. Equal physical
  horizontal translations at the same zoom, timeline duration and interface
  sensitivity must produce equal signed frame deltas on both surfaces. Preserve
  marker taps, clip/trim exclusions, two-finger pinch, inverted direction,
  selection/edit-session and keyboard retention, fixed-center playhead, exact
  FPS/frame boundaries and per-sample ruler/waveform/clip/subtitle/text/player
  synchronization; commit terminal state once on release. Add mapping-parity,
  route/source, throttle-off, zoom/fit, inversion, pinch/exclusion and
  input-callback tests, then compare real continuous drags on iPad and iPhone;
  source wiring, simulator behavior and physical motion remain separate proof.

# Enlarge four Touch Widget special-button visuals

- [ ] `SI8T4M2Q9V` Increase only the visible glyphs for Play/Pause, Repeat,
  Marker and Speaker Avatar in the Touch Widget special-button grid by exactly
  `10%` from their current rendered baseline. Keep every button cell, hit
  target, divider, row/column geometry, spacing and action unchanged. Current
  `scriptButtonLabel` gives ordinary SF Symbols a shared 12-point size and the
  selected-avatar badge a separate 32-point size, then applies the shared
  `TrackpadSpecialTouchAreaStyle.glyphScale`; a blanket change would also grow
  Previous/Next, text-editing, history and clip controls and could double-scale
  icons already using the shared factor. Resolve one descriptor-based visual
  multiplier applied exactly once to `.playback`, `.repeatPlayback`,
  `.tabTiming` and `.speakerAvatarExpression`, including both the fallback
  smiling-face symbol and a real avatar badge, while every other glyph remains
  pixel-identical. Add exact rendered-size/unchanged-cell assertions plus
  selected/unselected, enabled/disabled, real/fallback avatar, compact iPhone,
  iPad and landscape clipping checks.

# Auto Caption combined-run elapsed time and estimate

- [ ] `AT8T4M2Q9V` While `Auto Caption > Start All` is running, show a compact
  localized `Elapsed time / Estimated time remaining` row with continuously
  advancing elapsed time and a conservative remaining-time estimate for the
  complete enabled-stage run. Current `AutoCaptionMenuRunState` owns stage and
  fraction state only; stage-local monotonic `startedAt` values are discarded
  into terminal diagnostics, and the only visible estimate belongs to Cut
  Analysis, so the combined-run UI cannot currently present either value.

  Add one generation-scoped timing state beside the combined-run coordinator:
  capture monotonic uptime exactly once when Start All is accepted, retain
  stage start/terminal samples across VAD, Auto Caption, Cut Analysis and
  Speaker Recognition, and reset it synchronously on Stop, cancellation, media
  replacement or a new generation. Elapsed time must never use wall-clock time.
  Estimate from trustworthy stage progress/rate samples and the existing Cut
  Analysis remaining-time range where available; do not infer time directly
  from the equal-stage-weight overall fraction, fabricate an ETA at 0%, or let
  a stale generation update a newer run. Until enough stable evidence exists,
  display localized `Calculating estimated time` rather than a false number;
  smooth later updates without allowing the visible estimate to freeze stage
  handoff or drive job execution. Format under one hour as `mm:ss` and one hour
  or more as `h:mm:ss`, update the presentation about once per second, and keep
  the existing progress bar and stage log geometry usable on compact iPhone
  and iPad.

  Own the English base and authored Korean visible/accessibility templates in
  `Language/screens/video_analysis.json`; do not hard-code labels in Swift or
  reuse Cut Analysis copy when it would imply a stage-only estimate. Add
  monotonic/reset/generation, insufficient-sample, zero/non-finite progress,
  smoothing, stage-transition, Cut ETA reuse, completion/cancellation and time
  formatting tests plus localization checks. Validate the row against a real
  multi-stage run, comparing displayed elapsed and estimate with logged stage
  timestamps; simulator timing alone does not establish device ETA quality.

# Subtitle-time edit popup shape and group movement

- [ ] `TR8T4M2Q9V` Make both `Time` and `Frame` format controls in the Subtitle
  Time Edit popup use one consistent rounded-rectangle silhouette for their
  fill, clipping and outline in every selected, unselected and pressed state.
  The current label background is clipped with
  `RoundedRectangle(controlCornerRadius)`, but its one-point outline is drawn
  with `Rectangle`, which leaves a visibly square border around the rounded
  control. Reuse the exact same rounded shape and semantic palette stroke for
  both layers; keep the joined-pair size, zero spacing, actions, accessibility
  identifiers and touch targets unchanged. Add a focused source/rendering
  contract that prevents either format option from restoring a rectangular
  overlay.

- [ ] `TP8T5M2Q7V` Remove the two leading `+` sign-toggle buttons from the
  Subtitle Time Edit popup's clock rows, one before Start time and one before
  End time. They are not increment controls: the current `timeEditRow` creates
  a separate button that flips each row's `isNegative` state and publishes a
  preview, which duplicates signed timing manipulation and makes the leading
  `+` look like an extra time stepper. Delete those two visible controls,
  actions and accessibility values, let the `MM` field begin the row with no
  placeholder gap, and preserve the existing minute/second/centisecond arrow
  steppers, direct field editing, signed frame calculations, Time/Frame
  conversion, preview and Apply behavior. In particular, do not remove the
  underlying ability for a decrement or frame edit to cross zero because
  `SM8T4M2Q9V` needs signed overflow to create a leading black filler. Add a
  focused popup contract proving that neither Start nor End renders a sign
  toggle while signed conversion and cross-zero stepping remain frame-exact.

- [ ] `SM8T4M2Q9V` Add two explicit localized checkboxes to the Subtitle Time
  Edit popup: `Move all previous subtitles` and
  `Move all following subtitles`, with authored Korean equivalents. The
  selected subtitle is always edited; during a whole-segment move where start
  and end change by the same signed frame delta, each enabled direction applies
  that identical delta to every real subtitle before or after the selected
  segment. If neither direction is enabled, edit only the selected subtitle;
  a duration-only edit never ripples neighboring rows. Confirm the two default
  checkbox states with the owner before implementation because the current
  code silently treats every non-zero equal-delta edit as a following-subtitle
  ripple, has no previous-subtitle option, and exposing unchecked controls
  would change that established default.

  Resolve the operation entirely in integer frame indexes and preview the same
  result that Apply will commit. If the moved subtitle set would extend before
  frame zero, prepend an exact-length black, silent filler clip and translate
  the existing timeline plus the requested subtitle result right by that
  overflow so the intended relative movement is preserved. If any moved
  subtitle ends after the current video timeline, append an exact-length black,
  silent filler clip. Add both when both boundaries overflow. The filler is a
  canonical persisted project/NLE clip with stable identity, project FPS and
  canvas size, no fabricated file URL, audio or automatic transition; it must
  survive save/reopen and appear identically in player, waveform/timeline and
  every export path. Leading insertion must deterministically translate all
  timeline-anchored media, transitions, markers, cut/analysis ranges and other
  subtitle rows so source synchronization is not changed accidentally.

  Current playback/export code can synthesize an unpersisted black tail from
  `minimumTimelineFrames`, and composition tracks can contain empty ranges, but
  the project mapping has no dedicated persisted black-filler clip or matching
  leading-extension contract. Define that filler state and its coordinator,
  runtime and persistence ownership in `FEATURE_BOUNDARIES.md` before editing
  the project/NLE owners; do not disguise it as a normal source-media clip.
  Preview must publish the post-extension timeline synchronously, Cancel must
  restore the complete pre-popup snapshot, and Apply must record subtitle
  movement plus any leading/trailing filler as one undo/autosave transaction.
  Add focused tests for each checkbox and both together, equal versus unequal
  deltas, first/middle/last subtitle, gaps/overlaps, exact frame-zero/end
  boundaries, front/tail/both overflows, persisted round-trip, transitions and
  marker/analysis alignment, preview/cancel/apply parity, undo/redo and player/
  export black-frame plus silent-audio parity on iPhone and iPad layouts.

# Real-time still-frame video-canvas adjustment

- [ ] `VP8T5M2Q7N` In Video Player Widget > Adjust, make every one-finger drag
  sample move the visible preview immediately instead of showing the final
  position only after release. The current source already updates
  `liveCanvasAdjustmentPreview` and directly calls
  `applyRetainedCanvasPreview` from `onChanged`, but the reported screen still
  behaves release-only; existing tests prove callback ordering and model-layer
  geometry only, not that the transformed pixels reach the display during the
  gesture. Reproduce with real media and distinguish gesture delivery, a
  retained-player-store miss, SwiftUI reconciliation overwriting the preview,
  and `AVPlayerLayer` transaction/presentation batching by recording each input
  sample, requested transform, direct-apply result, model/presentation-layer
  geometry and first visible presentation time. Do not treat the current
  source assertions as runtime proof.

  Freeze the exact project frame currently visible when Adjust begins into one
  preview-resolution still surface, preserving the active NLE composition,
  orientation, crop, aspect and color appearance. Capture or decode that frame
  once before the drag hot path; do not seek, decode, allocate a new image,
  rebuild the player item or publish document settings for each input sample.
  Keep the real player surface stable behind the still image. During drag,
  reuse the existing clamp and centre/grid-snap calculations and synchronously
  mutate only the retained still-image layer's position/transform plus its
  guides before the input callback returns. Scale the snapshot only to the
  pixels the widget can display, release it on mode exit/media replacement or
  memory pressure, and never retain another project's frame. If exact frame
  acquisition fails, record the reason and fall back to the current direct
  retained-layer preview without reverting to release-only behavior.

  On release, apply the same final geometry to the real `AVPlayerLayer` before
  removing the still surface, then commit exactly one settings/Undo/autosave
  transaction with no position jump or flash. Cancel and interrupted gestures
  restore the entry settings and remove the snapshot. Preserve playhead frame,
  subtitle overlay alignment, fill bounds, dimming/grid guides, snapping and
  existing pan direction; do not alter export geometry or unrelated playback
  controls. The synchronous drag path must meet p95 `<= 4.167 ms`, which is the
  240 Hz input budget; visible refresh is still limited by the device display
  rate and must update on every available presentation frame rather than wait
  for release. Add callback-to-visible-state, snapshot identity/invalidation,
  frame/color/orientation, fallback, cancel/release/Undo, allocation and budget
  tests, then verify continuous motion and final-frame parity separately in
  Simulator and on representative iPhone and iPad hardware.

# Reset video-canvas sliders with the settings

- [ ] `VR8T5M2Q7N` In Video Player Widget > Canvas, make `Reset Adjust`
  synchronously return every visible Resolution, Aspect Ratio and Fit Method
  slider thumb to the index represented by the reset settings. The settings
  value currently resets correctly, and `resetCanvasPresentation` attempts to
  call `syncSliderValues(from: next)`, but that helper exits when any one of the
  three `is*SliderEditing` flags is true. A slider gesture whose terminal flag
  is delayed or cancelled can therefore block all three local `@State` values,
  leaving stale thumbs even after the model has reset.

  Treat Reset as an authoritative end to every slider interaction: clear all
  three editing flags and update the three bound slider values from the same
  reset `next` value inside the Reset button callback, bypassing the ordinary
  while-dragging synchronization guard. Derive the indexes from the live
  resolution options and standard aspect/fit lists rather than hard-coding
  positions. Programmatic thumb changes must not emit preview or commit
  callbacks, and any late callback from the cancelled gesture must not restore
  its pre-reset value. Keep the existing single settings/Undo/autosave reset
  transaction and make the visual reset work even when the persisted settings
  were already defaults but only the slider state was stale. Add focused tests
  for each active/stale editing flag, all three together, model no-op reset,
  late slider callbacks, reopen synchronization and compact iPhone/iPad layout;
  keep `VP8T5M2Q7N` still-frame drag behavior and export geometry unchanged.

# Remove deleted projects from Home recents

- [ ] `RP8T5M2Q7N` After a managed project is deleted, remove every matching row
  from Home > Recent Projects immediately and persist that removal so the row
  does not return after relaunch. The direct happy path already calls
  `recentProjectStore.removeProjects(path:)`, publishes its result to
  `recentProjects`, and has one exact-path model test; the reported stale Home
  row therefore requires reproducing the uncovered case rather than adding a
  duplicate UI-only filter. Check folder-backed/FCPXML projects, renamed or
  duplicated history records, normalized-path or bookmark aliases, compact
  phone Home, iPad Home and deletion while metadata/thumbnail prefetch is in
  flight.

  On successful deletion, and when the managed project is already confirmed
  missing, derive the canonical deleted-project identity once and atomically
  purge all recent-history entries for that same project from
  `RecentProjectStore`; publish the post-purge array before the delete callback
  returns. Cancel its open prefetch, invalidate only its Home metadata/poster
  cache entry and reconcile the highlighted recent-row index so an asynchronous
  completion cannot leave or revive a stale card. Keep the row when deletion
  throws and the project still exists, and do not remove unrelated media
  sessions or another project that merely shares a display name. Add focused
  same-path/multiple-history/alias, missing-file, failure-retention,
  in-flight-metadata, persistence/relaunch, highlighted-row and immediate Home
  rendering tests on iPhone and iPad.

# Add subtitle-only SRT to the footer Export menu

- [ ] `SE8T5M2Q7N` Add `Export SRT Subtitles / SRT 자막 출력` as the final row
  in the popup opened by the main bottom `Video Export` button. The popup's
  `SubtitleStyleFooterExportDestination` enum and focused contract currently
  lock it to exactly two video destinations, Transparent Subtitle Video and
  All Video, even though `requestSubtitleSRTExport()` already owns the required
  subtitle-only Save As path. Extend the existing popup instead of creating a
  second export menu or another SRT formatter.

  Add a final `.srt` destination after `.videoWithSubtitles`, render it with a
  document/text glyph and stable accessibility identity, close the popup and
  synchronously commit any pending subtitle text before routing it to the
  existing `requestSubtitleSRTExport()` flow. It must present a new `.srt` file
  destination and export only the current non-gap subtitle track with the
  existing exact timing, encoding, filename, speaker-color/plain-SRT prompt and
  metadata-sidecar contract. It must work with or without loaded video and must
  not start hardware rendering, export a video, create FCPXML/project output or
  require the video-export save-first transaction. Keep the other two rows,
  their order and behavior unchanged, and identify the diagnostic source as the
  main footer export menu rather than the retired Subtitle Style surface.

  Create the visible/accessibility key in
  `Language/screens/subtitle_style.json` with English source
  `Export SRT Subtitles` and authored Korean `SRT 자막 출력`; update the export
  guidance in `Language/screens/help.json` through the localization pipeline.
  Add focused exact-three-row/order, last-row placement, no-video, loaded-video,
  no-video-render/project-save, pending-text commit, plain/tagged prompt,
  cancellation/completion, `.srt` filename and iPhone/iPad popup-fit tests.

- [ ] `SF8T5M2Q7N` Name every user-facing, video-backed subtitle SRT with the
  video's exact filename stem plus `.srt`: for example,
  `Family Trip.mp4` becomes `Family Trip.srt`. Preserve internal spaces,
  Unicode, punctuation and any hyphen that was already present in the video
  name; remove only the final video extension. Never synthesize hyphens,
  underscores, `-mp4`/`-mov`, `_subtitles`, `_final_cut` or `_00` in the first
  suggested SRT name.

  The current managed-project route passes `localProjectNameCandidate` through
  the cache-oriented `SubtitleAutosaveBackupStore.sanitizedStem`, which replaces
  every non-alphanumeric character, including spaces, apostrophes and the dot
  before the video extension, with `-`. The canonical project SRT then inherits
  that slug from the FCPXML stem. The explicit subtitle-only Save As route also
  ignores the loaded video's name and calls `SRTExport.nextSaveAsFilename`,
  falling back to `edited_subtitles_00.srt`. These are separate causes of the
  same visible filename mismatch.

  Add one exact media-filename-stem resolver shared by the subtitle editor's
  generated filename, explicit subtitle-only exporter and newly created managed
  project's canonical SRT. Prefer the captured original media display name,
  then a file-backed selected video, then the primary NLE clip and valid video
  source name; Photos assets must use their captured original filename rather
  than the `ph://` identifier, and a multiclip project uses its primary video's
  filename rather than `N clips`. Strip the final extension before appending
  lowercase `.srt`, preserve internal whitespace verbatim and pass the result
  through only the filesystem-invalid-character guard that does not slugify
  spaces. Do not use the autosave cache sanitizer for user-facing project/SRT
  names.

  An explicit Export SRT with video loaded always suggests that exact name and
  leaves an existing-file collision to the system Replace/rename flow instead
  of pre-numbering it. Saving an explicitly imported SRT in place keeps the
  user's existing SRT filename; video-free subtitle work keeps the current
  localized untitled fallback. Existing managed projects retain their on-disk
  paths when resaved, while newly created project sidecars and their manifest
  references use the exact video stem. Do not rename diagnostic STT1/STT2,
  autosave/backup or internal temporary files.

  Add focused cases for `Summer Trip 01.mp4 -> Summer Trip 01.srt`, Korean and
  repeated internal spaces, multiple dots, apostrophes, an original hyphen,
  Photos and primary multiclip names, imported-SRT Save versus video-backed
  Export, collision presentation, new-project sidecar/manifest readback and
  save/reopen. Verify the actual FileExporter suggestion and resulting filename
  separately on compact iPhone and iPad Simulator without XCUITest.

# Group Help version details into a clear hierarchy

- [ ] `VH8T5M2Q7N` In Help > Version > Version Details, present exactly three
  visually distinct, always-expanded top-level blocks in this order:
  `App Information / 앱 정보`, `Packages / 패키지`, and
  `Libraries / 라이브러리`. The App Information block contains, in order,
  `App Version / 앱 버전`, `Build / 빌드`,
  `Source Commit / 소스 커밋`, and `Date / 날짜`. Packages and Libraries each
  contain their matching manifest entries as child rows with name and version;
  keep the existing LoRA/DL policy metadata visible as children of Libraries
  because those values are owned by the subtitle policy libraries.

  The current catalog gives only dependency rows an optional package/library
  section, while app/build/commit/date and policy rows have no section. The
  popup then renders one flat `ForEach` with uniform row padding and dividers,
  so there is no App Information parent and the policy rows become orphaned
  after the dependency groups. Replace that optional flat grouping with an
  explicit ordered group model and render a semantic group container, header,
  indented child rows and within-group dividers. Use stronger header typography
  and larger spacing only between groups; keep child label/value alignment,
  full source-commit readability and compact iPhone/iPad scrolling without
  adding collapse controls or changing version data owners.

  Add the group headings and `Date / 날짜` through
  `Language/screens/help.json`; author Korean `패키지` and `라이브러리` rather
  than shipping English fallbacks. Use `TaptionThemeKit` semantic tokens,
  Dynamic Type and accessibility headers/reading order. Keep manifest decode
  failures inside the affected dependency group instead of returning an
  ungrouped row. Add focused tests for exact group/order and app-row order,
  package/library partitioning of all manifest entries, policy placement,
  failure-state grouping, localization, accessibility identifiers and compact
  iPhone/iPad layout; verify the rendered hierarchy in Simulator without
  XCUITest.

- [ ] `VD8T5M2Q7N` Remove the visible `Done / 완료` button from the header of
  Help > Version > Version Details, including its reserved trailing space and
  `button.help.version_details.done` accessibility identifier. The current
  custom popup explicitly places a text dismissal button beside the title even
  though its scrim already owns tap-outside dismissal, making the header action
  redundant with the requested lightweight details view.

  Keep tap-outside dismissal and add the non-visual accessibility Escape
  dismissal action to the popup so VoiceOver and keyboard users are not trapped;
  do not add an X icon or another visible replacement. Keep the Version Details
  title left-aligned across the reclaimed header width, and do not remove or
  rename the shared Help close localization key because other Help surfaces use
  it. Integrate this with `VH8T5M2Q7N` and add focused source/UI contract tests
  proving that the Version Details header has no dismissal button, the scrim
  and accessibility Escape still close it, and compact iPhone/iPad headers do
  not reserve the removed control's space.

# Match Subtitle Learning to the Settings popup UI

- [ ] `LP8T5M2Q7N` Apply the Settings popup's complete visual system to the
  Subtitle Learning popup on iPhone and iPad while preserving every learning,
  correction-note, translation and dismissal behavior. The two popups already
  share `PopupViewportPolicy.primaryEditorLayout`, `PrimaryEditorPopupScrim`
  and `taptionMainScreenPopupChrome`, but Subtitle Learning's interior still
  builds its own header buttons, raw `chromeWash` cards, borderless rounded
  containers, custom text field/button chrome and system
  `.borderedProminent` Train controls. Its nested Correction Note destination
  also uses a system `Form`, so the surface does not actually match Settings
  and can drift whenever the Settings UI tokens change.

  Reuse the Settings popup components and metrics directly rather than copying
  their numeric values: the same title typography and header alignment,
  `SettingsPopupCard` fill/border/radius/padding, scroll-body
  `cardBackground`, row/detail typography and spacing, standard Taption toggle,
  text-field/value chrome, `SettingsPopupFooterActionButton` hierarchy, hit
  targets and footer insets. Keep the learning-specific information hierarchy
  and actions, including Re-apply Corrections, Correction Note, per-language
  Train, custom/built-in policy toggles, target language and Prepare Bilingual
  Export; style the existing close action with the same soft-control family
  without removing it or adding Settings save/default behavior. Apply the same
  card, row and control styling to the Correction Note destination while
  retaining its NavigationStack back path.

  Do not change training data, policy resolution, language list, progress,
  translation tasks, immediate preference writes, source-revision guards or
  canonical subtitle mutations. Keep all existing visible/accessibility text
  in the localization catalog and add no hard-coded copy. Update the current
  shallow popup-parity test to require the shared Settings components and to
  reject learning-only raw card chrome or system prominent buttons. Add
  focused action/state/navigation, scroll/footer fit, Dynamic Type,
  VoiceOver order and dark/light/split/custom-theme tests, then compare Settings
  and Subtitle Learning side by side in compact iPhone and regular iPad
  Simulator without XCUITest.

# Double-tap subtitle proofreading and correction suggestions

- [ ] `SC8T5M2Q7N` Add an app-owned proofreading flow to the subtitle editor:
  double-tapping a word highlights that exact word and opens an anchored popup
  with replacement-word suggestions and corrected sentence suggestions. This
  is feasible with the existing Apple text stack. Use the existing deterministic
  Korean correction rules and `UITextChecker` guesses for immediate word-level
  suggestions, then use the on-device Foundation Models framework for sentence
  alternatives only when `SystemLanguageModel.default.availability` is
  `.available`. Do not make Apple Intelligence a requirement: on unsupported
  hardware, older OS versions, disabled/not-ready Apple Intelligence or an
  unsupported language, keep deterministic/dictionary word correction working
  and present an honest localized unavailable state for sentence suggestions.

  The current display-mode double-tap recognizer discards its tap location and
  opens the segment-action confirmation dialog, while the active multiline
  `UITextView` deliberately disables automatic correction. Route a double-tap
  on rendered subtitle text to one shared correction session without enabling
  silent system autocorrection or opening the keyboard in normal mode. Preserve
  the existing segment actions through the row/chrome double-tap path; gap rows
  remain a no-op. In active text edit mode, reuse the native selected word range
  and show the same app-owned popup rather than creating a second correction
  behavior.

  Define a dedicated correction-suggestion state/coordinator owner before
  implementation rather than adding its lifecycle to `ContentViewModel`. The
  session owns segment identity, source revision, exact UTF-16 word range,
  anchor rectangle, language, word candidates, sentence candidates,
  availability/loading state and request generation. Map the display tap to the
  actual laid-out glyph/word range using the rendered font, wrapping, alignment
  and composed-character boundaries; do not estimate a character index from
  horizontal position. Whitespace or punctuation taps must not select an
  unrelated word.

  Show word suggestions immediately and load sentence suggestions
  asynchronously. Never auto-apply a candidate. A chosen word replaces only
  the highlighted range; a chosen sentence replaces only that subtitle's text.
  Each accepted replacement publishes visible state before the input callback
  returns and creates exactly one document mutation, Undo entry and save while
  preserving timing, speaker/avatar data and all other subtitle segments.
  Dismissal, row changes or a source-text revision cancel the request, and stale
  results must be discarded. Suggestions are transient and are not persisted.
  Do not add a cloud fallback and never log subtitle text, selected words,
  prompts or generated candidates.

  Add every popup label, loading/unavailable message and accessibility string
  through the subtitle localization catalog. Use `TaptionThemeKit` semantic
  highlight/popup tokens, Dynamic Type and VoiceOver reading order. Add focused
  tests for tap-to-word mapping across Korean, English, emoji, punctuation,
  multiline wrapping, RTL and large text; normal/edit mode parity; preservation
  of the row segment-action path; gap behavior; availability/cancellation/stale
  responses; exact-range replacement; and one Undo/save with unchanged timing
  and metadata. Verify iPhone and iPad Simulator layout without XCUITest, and
  classify sentence-generation runtime proof as a separate physical-device
  gate on Apple Intelligence-capable hardware.

# Structured subtitle diagnostics with learned CPS limits

- [ ] `LG8T5M2Q7N` Change every subtitle warning/error log entry from one long
  sentence into a two-level diagnostic: a short error title on the first line
  and its measured explanation directly below it. For the reading-speed case,
  the Korean presentation is exactly the following hierarchy, with no numbered
  prefix or em dash joining the two levels:

  ```text
  읽는 속도가 너무 빠릅니다
  초당 11.48자로, 허용 한도는 초당 {limit}자입니다.
  ```

  Apply the same title/detail structure to every existing subtitle diagnostic,
  including length, duration, line count/wrap, overlap, recognition confidence,
  spelling/linguistic findings and unsaved text/timing changes. Preserve the
  useful remediation sentence inside the detail where one already exists, but
  do not repeat the title in that detail. Render title with semantic emphasis
  and detail beneath it in secondary body styling in both the row warning popup
  and marker-preview diagnostic path; keep critical versus warning color,
  scrolling, compact iPhone/iPad fit and VoiceOver title-before-detail order.

  The current `SubtitleWarningDetail` carries only one source template, and the
  popup converts it to a numbered flat `Text`. Split its localization contract
  into title and detail sources plus replacements instead of parsing a rendered
  sentence. Add all English source strings and authored Korean copy through
  `Language/screens/subtitles.json`; do not hard-code the example or formatted
  numbers in Swift. Keep locale-aware decimal formatting consistent across the
  visible popup, marker preview, accessibility value and status presentation.

  Do not hard-code the CPS allowance or continue sourcing it only from the
  LoRA packaging policy. Resolve the active language's LoRA
  `packaging.maxCPS` and DL `timing.maxCPS` independently through the existing
  validated custom -> bundled language profile -> generic fallback rules. Use
  the stricter available active cap when both participate, and the available
  cap when only one participates, so the single displayed `{limit}` is exactly
  the limit that produced the `tooFast` finding. Keep the resolved LoRA/DL
  source identities with the lint-policy result for diagnostics/tests, without
  exposing internal model labels in the user-facing sentence.

  Add focused tests for every lint kind's nonempty localized title/detail,
  exact observed and limit substitution, `11.48` formatting, no numbered or
  dash-joined legacy presentation, LoRA-only/DL-only/both/custom/bundled/generic
  CPS resolution, stricter-cap warning behavior, popup/marker-preview parity,
  Dynamic Type and VoiceOver ordering. Run localization generation/check and
  the focused subtitle warning, language-policy resolver and lint tests; verify
  the rendered hierarchy on compact iPhone and regular iPad Simulator without
  XCUITest.

# Auto Caption automatic translation and multilingual SRT tracks

- [ ] `TR8T5M2Q7N` Add `Auto Translation / 자동 번역` as the fifth tab directly
  after `Speaker Recognition / 화자 인식` in the merged Auto Caption popup. Add
  it as the final optional combined-run stage, after speaker recognition, while
  keeping its tab-level Start able to translate already-existing subtitles by
  itself. Translation must not start until a current non-gap subtitle snapshot
  exists; a skipped/disabled speaker stage must not block it. Give translation
  its own enabled state, progress per target language and caption, cancellation,
  failure summary and elapsed/estimated time integration instead of hiding its
  work inside the Auto Caption or speaker terminal state.

  This is the first executable slice of `ACTION_ITEMS.md` FEAT-015, not a
  second translation domain. Before source implementation, register dedicated
  `SubtitleTranslationTrack` state/persistence, `SubtitleTranslationProvider`
  runtime and `AutoCaptionTranslationCoordinator` lifecycle owners in
  `FEATURE_BOUNDARIES.md` and `CODEMAP.md`. `ContentViewModel` may snapshot
  source subtitles and apply an accepted active-track selection, but must not
  own provider sessions, multi-language job state, caches or persistence.
  Preserve the canonical source subtitle track; "translate directly" selects
  an independent translated track for display/export and never destructively
  replaces the source text.

  Offer two mutually exclusive output styles:

  1. `Translated only / 번역문만`: render one translated line in the chosen
     language. Allow 1–5 distinct target languages and create one independent
     one-to-one track per language. The first selected target becomes the
     initial preview track, while the user can switch among all completed
     tracks without rerunning translation.
  2. `Translation + original / 번역문 + 원문`: allow one target language and
     render exactly the translated text on the first logical line and the
     original source text in parentheses on the second, for example
     `Hello~\n(안녕하세요~)`. Normalize provider-inserted internal line breaks
     for this two-line presentation without changing the separately retained
     source or translated track text.

  Replace the current free-form BCP-47 target field with a searchable language
  picker. Build its candidates from Apple's `LanguageAvailability.supportedLanguages`,
  show localized language names plus an unambiguous region/script qualifier
  when needed, filter out the effective source language and verify every
  source-target pair with `LanguageAvailability.status`. Derive source language
  from the current recognition/import metadata; use Apple detection or the
  device/app language only as an explicit fallback, never as a silent override
  of known subtitle provenance. Show installed, downloadable and unsupported
  states honestly, and let Apple's system sheet request permission for any
  required language-model download.

  Keep Apple Translation as the default and initially enabled provider. Reuse
  the current view-owned `TranslationSession` integration, but replace the
  serial per-caption loop with a bounded `TranslationSession` batch carrying
  each stable segment ID as `clientIdentifier`. Map out-of-order responses back
  to the exact source segment, preserve source timing, frame boundaries,
  speaker/avatar identity and order, and publish a target track only after all
  responses validate against its immutable source revision. Cancel or discard
  stale work after any source edit, project close, rerun, provider change or
  target removal. Do not treat byte-identical proper names as translation
  failure; retain explicit per-request success/failure instead of inferring
  success by comparing strings.

  Persist completed translation tracks with source track ID/revision, stable
  source segment IDs, source/target BCP-47 tags, source and translated text,
  provider/strategy provenance and stale state so save/reopen is lossless.
  Editing or regenerating one language must not rewrite another language or the
  canonical source. Existing transient `preparedBilingualCaptions` and the
  Subtitle Learning translation controls must migrate to this owner or forward
  to it; do not retain two competing translation caches. Coordinate the visual
  Settings-style work in `LP8T5M2Q7N` without duplicating this behavior.

  Add a translation SRT save-style selector. For either selected style, derive
  the base stem from the loaded video filename exactly, preserving case and
  spaces, and append the localized target-language name at the presentation
  boundary: `영상이름_영어.srt`. In translated-only multi-language mode, export
  up to five individual files such as `영상이름_영어.srt`,
  `영상이름_일본어.srt`, and so on; each file contains only that language's
  translated cues with the source cue count/order and exact timecodes. Sanitize
  only characters illegal in a filename, detect collisions before writing,
  validate every UTF-8 SRT in a temporary location, and publish the selected
  set atomically so a failed target cannot masquerade as a complete five-file
  export. Do not silently insert source text into an incomplete translated-only
  file.

  Keep a provider seam for a later `OpenAI / ChatGPT` translation option. The
  Apple provider remains on-device and the shipping default; never fall back to
  a remote provider automatically. A future OpenAI adapter should use the
  Responses API with strict structured output keyed by segment ID and target
  language, validate the same immutable track contract, and send subtitle text
  only—not media, audio, speaker embeddings or project files. Do not embed an
  OpenAI API key in the app or add a live remote call in this batch. Enabling a
  remote provider later requires separate owner approval, explicit per-run
  consent, privacy/retention and provider-cost disclosure, revocable Keychain
  credentials or a server-issued token, cancellation, rate-limit/retry policy
  and a no-upload Apple fallback.

  Add all tab, mode, language-search, download, progress, failure, export and
  accessibility text through `Language/screens/video_analysis.json` and
  `Language/screens/subtitles.json`, including authored Korean. Update Help for
  the fifth tab, source-language behavior, two output styles, five-language
  limit, on-device model downloads and the fact that ChatGPT integration is not
  active until separately configured. Add focused tests for tab/stage order;
  translation-only run; 1–5 target selection and sixth-target rejection;
  searchable localized names and language-pair status; target-first/source-in-
  parentheses formatting; batch response reordering; identical proper names;
  stale/cancel/partial failure; independent-track persistence; exact timing and
  speaker preservation; filename spaces/localized suffixes/collisions; and five
  distinct translation-only SRT contents. Validate menu and export UI on iPhone
  and iPad Simulator without XCUITest, but classify actual Apple translation,
  language download, offline reuse, cancellation, memory and thermal behavior
  as separate physical-device gates because Translation runtime does not
  execute in iOS/iPadOS Simulator.

# Separate physical-device gates from the implementation queue

- [ ] `DV8T5M2Q7N` Create the owner-requested root `test.md` and move every
  verification-only physical-device item out of `temp.md` without duplicating
  its checklist owner. The file does not currently exist, and `temp.md` mixes
  three different states: implementation still required, source complete with
  only physical acceptance remaining, and pure install/runtime/touch gates.
  Moving every paragraph that merely mentions iPhone or iPad would discard
  implementation acceptance criteria, so classify by remaining work rather
  than keyword.

  Move a whole checklist item when it is explicitly source-complete or its only
  action is install/readback, launch/log, real interaction, performance/export
  measurement or physical reproduction. The initial whole-item move set is:

  - fixed-build recovery: `AV8I4Q2K7M`;
  - encoded-video gates: `EN18HOT148`, `TE18ENGIN1`, `GH18ENCOPT`,
    `ENC7H3M9Q2`, `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M`;
  - Auto Caption device gates: `BA8K4M2Q7W`, `VAD18MID50`, `VAD18DLMID`,
    `AC18LOGBUG`, `AC18POWER0`, `AC18CUTZER`;
  - editor/runtime gates: `LOG6P4N8Q2`, `LE9K4M2Q7V`, `ST18RIPBLK`,
    `ST18BOUND0`, `CR8M4Q2K7N`, `MV19K2Q7R4`, `CA9R2M7K4Q`,
    `SE8M3Q7K2R`;
  - the source-frozen TP8 batch: `SF8K4M2Q7P`, `SD8K4M2Q7P`,
    `AD8K4M2Q7P`, `IS8K4M2Q7P`, `PR8K4M2Q7P`, `CT8K4M2Q7P`,
    `VB8K4M2Q7P`, `PO8K4M2Q7P`;
  - the current-tree source-audited render batch: `SP9G4M2Q7R`,
    `DV9G4M2Q7T`, `SL9T4M2Q7P`, `AF9T4M2Q7P`, `ZF9K4M2Q7P`;
  - candidate-168/PV-007 gates: `RS8P7V2K4M`, `CR9L4Q2K7M`,
    `CT9M4Q2K7P`, `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P`,
    `IP9D4M2Q7T`;
  Treat secondary IDs named inside those entries as aliases/evidence scopes,
  not new duplicate checkboxes. Merge overlapping physical work into one test
  scenario while retaining every contributing ID: the H.264/HEVC/HDR/alpha
  export matrix, Auto Caption battery/charger/VAD fixture matrix,
  candidate-168 install/readback/launch/log/PV-007 flow, and source-frozen TP8
  iPad/iPhone UI pass must each run once per admitted candidate rather than once
  per historical item. Keep `TF8M4Q2K7P` in `temp.md` because its alpha failure
  still contains unresolved source work; link its later physical closeout to
  the consolidated export matrix instead of moving the unresolved fix.

  Keep every source- or product-change item in `temp.md` until its implementation
  and focused non-device proof are complete, even when its final paragraph names
  future physical acceptance. At completion, move only its remaining gate into
  `test.md` and replace the removed paragraph with a short cross-reference; do
  not copy the same acceptance text into both files. Simulator runs, generic
  builds, archive/upload/App Store Connect processing, log-only diagnosis and
  source tests remain distinct evidence and do not become physical PASS merely
  because their related item moved.

  Organize `test.md` by admitted candidate and evidence class: TestFlight-client
  visibility; install plus version/build/embedded-SHA readback; launch; current
  app/console logs; direct visible touch/render behavior; export/performance;
  and iPad versus iPhone result. Preserve the existing prohibition on XCUITest
  without renewed owner authorization and the rule that no source edit, version
  bump, rebuild or upload follows a device failure until the same candidate's
  failure is reproduced and classified. Remove empty headings and the dated
  TP8/QA status prose from `temp.md` after its still-relevant provenance is
  attached to the matching `test.md` gate.

  Validate the reorganization with a mechanical inventory requiring every
  unchecked request ID to have exactly one checklist owner across `temp.md` and
  `test.md`, zero duplicated acceptance paragraphs, no orphan heading and no
  loss of implementation-only items. Run `git diff --check` and documentation
  validation only; this file move does not authorize an Xcode build, device
  action, version change, Git operation or TestFlight write.
