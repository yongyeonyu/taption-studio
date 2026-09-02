# TaptionCutAnalysisKit v1 contract

## Ownership

`TaptionCutAnalysisKit` owns frame-feature extraction, the `-10...+10` level
ladder, candidate detection, exact-frame refinement and gradual-transition
placement. It imports no Taption project, timeline, UI or persistence type. The
app decides whether and how a returned boundary mutates a project.

The package supports iOS 18 and macOS 15. `TaptionCutLab` is the native macOS
benchmark executable. Third-party runtime dependencies are forbidden.

## Public behavior

- `CutAnalysisLevel` accepts exactly `-10...+10`.
- A higher level cumulatively enables detector families and may lower an
  existing detector threshold. It may not disable a lower-level detector or
  lose a boundary already accepted at a lower level.
- `-10` performs the least feature work and finds only the strongest hard cuts.
  Each cold level adds real sampling or detector work. `+10` performs the most
  work and includes hard, structural, local-change, motion-jump,
  face-candidate and gradual-transition detection.
- Canonical speed monotonicity is measured from exactly seven cold repetitions
  per level in balanced order after one unrecorded warm-up. The implementation
  must not sleep or run dummy work to manufacture timing.
- Boundary frame zero is never returned. A hard/jump boundary is the first
  frame of the new shot. A gradual boundary is the transition midpoint.
- Presentation timestamps are quantized with the supplied source FPS. Duplicate
  timestamps use the last decoded sample; missing CFR slots retain the previous
  visual feature, so a later source frame is never renumbered by decode count.

## Inputs and delivery

File-backed callers use `analyze(videoURL:level:...)`. Photos and player owners
create `CutAnalysisAssetSource` synchronously from an `AVAsset` and explicit
`CutAnalysisSourceMetadata`, then use `analyze(source:level:...)`. The immutable
box is the concurrency boundary; callers must not mutate an `AVMutableAsset`
while analysis is active.

`progress` is a Sendable observation callback. `boundaryResolved` is an async,
Sendable, chronological callback. The analyzer awaits every resolved callback
before resolving the next boundary or returning the final result. This lets an
app apply each MainActor split progressively without a reconciliation race.
Task cancellation and `CutAnalysisCancellationToken.cancel()` both terminate
work with `CutAnalysisError.cancelled`. A caller may set
`setPrefersBackgroundSafeCompute(true)` when its app leaves the foreground.
New Vision optical-flow requests then use CPU/background processing, and an
in-flight default request that fails after that transition retries the same
adjacent frame pair once on the background-safe route.

## Resource and evidence boundaries

`prepare` creates a reusable all-level tuning cache. It is explicitly bounded
by `CutAnalysisResourcePolicy`; exceeding the limit fails before allocation.
Canonical single-level `analyze(videoURL:level:)` and `analyze(source:level:)`
prepare only that level's feature plan. A level-specific cache cannot be reused
at a different level.

`CutAnalysisResult` separates total decode/feature time from candidate,
refinement and verification time. Mac measurements are relative benchmark
evidence only; iPad memory, thermal and elapsed-time claims require device
evidence after app integration.

The `taption_cut_analysis_level_ladder_v1` ground-truth schema is not imported
or read by this library. Ground truth belongs only to the external evaluator.

## Profile tuning and freeze

The compiled Swift constants are the default profile so a future XCFramework
does not depend on `Bundle.module`. The matching JSON is a tuning artifact for
`TaptionCutLab`. After the 63-boundary ladder passes, the v1 public initializer
is frozen to those compiled constants before XCFramework publication; custom
profile loading remains a lab-only surface.

## v1.0 XCFramework seal

The first frozen distribution version is `1.0.0`, identified by the annotated
Git tag `cut-analysis-v1.0.0`. Sealing is permitted only after the canonical
63-boundary level ladder passes. The tag must target the current commit, and
every compiled library source plus the canonical JSON profile must match that
commit exactly.

`ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh` builds iOS
device, iOS simulator and macOS slices with library evolution enabled. It
records individual source, profile and binary SHA-256 locks plus the aggregate
source/profile identity in every framework slice. Existing artifacts are never
overwritten, and every build typechecks a public binary-consumer fixture
against all three slices.

The default destination is the local binary distribution package
`ios/Packages/TaptionCutAnalysisRuntime`. Its manifest exports the frozen
`TaptionCutAnalysisKit` module while the review source package remains available
for CLI tuning and source-level tests. The source commit and annotated tag are
created first; the generated XCFramework and lock files are committed in a
following binary-consumer commit because the binary embeds the tagged source
revision. The app then changes only its local package reference from the review
package to this binary distribution package.

Run the script with `--verify-existing` to recheck the annotated tag and commit
identity, current source and profile, lock-file membership, all hashes,
embedded metadata, stable module interfaces and the binary consumer without
rebuilding. Verification remains valid from a later consumer commit only while
every frozen source, profile, manifest, contract, builder and consumer fixture
still matches the annotated source tag. Creating the tag and generating the
artifact remain explicit release actions after the benchmark gate; preparing
this procedure alone does not publish or seal a candidate.

## Post-v1.0 detector evolution

The `cut-analysis-v1.0.0` tag, its XCFramework and recorded locks are immutable.
Later source changes are a new version candidate and must never rebuild,
overwrite or retag the v1.0 artifact.

The v1.1 candidate keeps the v1 public API and frame semantics while replacing
the primary hard/jump evidence internally:

- stable image edges support dense optical-flow topology, signed translation
  and affine trajectory evidence;
- flow magnitude alone is never a boundary, and coherent camera, subject or
  parallax motion remains continuous even when it is large;
- a trajectory-only candidate owns a fixed physical context so its score and
  minimum level cannot change when a more sensitive cold cache evaluates more
  neighboring pairs;
- repeated trajectory-only cadence is rejected as continuous motion, while
  distinct exact-frame candidates remain separate;
- color, histogram, structure, face and semantic evidence may verify, classify
  or resolve low-texture ambiguity but cannot override explained continuous
  edge flow; and
- cross-dissolves remain interval decisions backed by distributed edge
  turnover and resolve to one midpoint.

A v1.1 seal requires a distinct annotated tag and versioned artifact. Before
that action, the controlled 4K 21-level ladder must match all 63 authored frames
with zero extras, real-video truth and continuous-motion controls must pass,
seven balanced cold repetitions must satisfy the timing contract, cancellation
and bounded-memory tests must pass, and the v1 public consumer must typecheck
and run against the replacement binary. Source-level success alone does not
authorize replacing the app's frozen runtime.

## v1.1 XCFramework distribution

The v1.1 source is identified only by the annotated tag
`cut-analysis-v1.1.0`. It never replaces or retags `cut-analysis-v1.0.0`.
`ios/Scripts/build_taption_cut_analysis_runtime_v1_1_xcframework.sh` publishes
the new artifact and locks under the separate
`ios/Packages/TaptionCutAnalysisRuntimeV1_1/` package, leaving the v1.0 package
byte-for-byte intact.

The v1.1 builder records source, profile, distribution-policy and binary
SHA-256 locks. Every slice has library evolution enabled, Mach-O current
version `1.1.0` and compatibility version `1.0.0`. It requires the public Swift
interfaces to match v1.0, typechecks the external consumer against all three
slices and executes a macOS client linked to v1.0 with the v1.1 binary
substituted. `--verify-existing` repeats these checks without rebuilding or
overwriting the distribution.

The build action also requires two evaluator JSON inputs from the same package
source hash: controlled-4K accuracy evidence with 63/63, zero extras and
cumulative detection, plus seven-repetition cold timing evidence with endpoint
ordering, linearity and runtime-ratio gates. Their SHA-256 values are embedded
in the v1.1 metadata; benchmark files remain under `ios/Reports/` rather than
inside the distribution package.

Creating this versioned library does not switch the app package reference. App
adoption remains a separate integration and device-validation action.

## v1.2 canonical runtime consolidation

The v1.2 source is identified by the annotated tag `cut-analysis-v1.2.0` and
keeps Mach-O compatibility version `1.0.0`. Its source, controlled-4K accuracy
evidence and seven-repetition cold timing evidence must pass the same seal
gates before an XCFramework is generated. Both reports use the same controlled
4K fixture so the timing seal measures the exact detector behavior already
accepted by the accuracy seal. The artifact locks the raw bundled profile file,
while evidence separately locks the runtime's canonical encoded profile
identity.

`ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh` is the sole
active builder. It publishes the generated manifest, artifact and locks under
`ios/Packages/TaptionCutAnalysisRuntime/`, and verifies public API and macOS ABI
substitution against the sealed v1.1 artifact recovered from its pinned Git
revision. The active Xcode package, dependency catalog and Help details expose
exactly this one canonical runtime identity.

The v1.0 and v1.1 tags and their committed artifacts remain immutable history;
they are not duplicated as active packages or Help rows after v1.2 adoption.
Source seal, binary generation, app adoption, device install/readback and
physical behavior remain separate evidence gates.

## v1.3 recovery-path adoption

The v1.3.3 patch source candidate becomes sealed only when identified by the
annotated tag `cut-analysis-v1.3.3`. It keeps public source compatibility and
Mach-O compatibility version `1.0.0`. The tuning SPI may omit
gradual-transition scanning only when the caller prepared an all-level cache;
every diagnostic field consumed by app recovery must remain exact against full
diagnostics. Level-qualified caches continue to fail closed for this route.

Version 1.3.1 changes only median aggregation storage: spatial, face and detail
windows sort their newly collected values in place instead of creating a second
sorted array. Ordering, median indexes, level profiles, frame truth, callbacks,
diagnostics and public API remain identical to v1.3.0.

Version 1.3.2 retains that allocation reduction and adds the explicit
background-safe compute preference on the existing cancellation token. The
default foreground route remains unchanged. Background CPU retry preserves the
same frame pair, detector profile, output fields and cancellation checks; it
does not weaken detection or publish a partial result.

Version 1.3.3 retains the same foreground route. Each background-safe Vision
operation is measured with process CPU time and wall time, so parallel work
charged to the process during that interval contributes to a 60% target. This
paces the Vision-heavy failure path below iPadOS's observed 80% background CPU
enforcement threshold without changing detector inputs, profiles, frame
placement or results. The delay observes foreground restoration and
cancellation between 50 ms sleep slices, so it stops within one slice.
Canonical foreground timing evidence incurs no process-CPU sampling or throttle
delay, and Vision telemetry excludes intentional idle. If process CPU sampling
is unavailable, pacing fails safe by treating the Vision interval as one full
CPU core. One Vision operation may idle for at most ten seconds so unrelated
sustained process load cannot stall analysis indefinitely; if that limit cannot
restore the target, analysis fails closed with
`CutAnalysisError.backgroundCPUOvercommitted` instead of resuming above budget
or misreporting a user cancellation. Device evidence remains required for the
complete process workload.

Before the tag or binary is created, the admitted corpus must be sealed and the
controlled 4K fixture must pass one exploratory accuracy run plus seven
balanced cold repetitions from the exact v1.3 package source hash. The source
candidate must also match the sealed v1.2 runtime for final boundaries,
progressive callbacks, progress completion and common transition diagnostics.
Full versus gradual-disabled recovery diagnostics are compared separately on
the controlled 4K fixture and the protected moving-video sample.

The canonical builder recovers the immutable v1.2 artifact from pinned Git
revision `0508a1b0d75798be3a5c9d9c138417511758976e`, verifies its annotated tag,
locks and metadata, then checks public API compatibility and macOS ABI
substitution before publishing v1.3 under the existing
`TaptionCutAnalysisRuntime` package identity. The app may switch to the
gradual-disabled SPI only after that artifact exists and its focused runtime
boundary tests compile and pass. Until then, the active app runtime remains
the sealed v1.3.2 artifact.
