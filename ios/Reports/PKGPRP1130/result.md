# PKGPRP1130 — seeded property tests for the `ios/Packages` pure kernels

Request (2026-11-30, from the manager session): turn fixed bugs into
property tests and find implicit invariants in the Swift packages; prove
finite domains by enumeration, search large ones with ≥ 1,000 seeded cases,
and report counterexamples. Package source was not changed. Allowlist kept:
new test files under `ios/Packages/*/Tests/**` and this folder.

Tree: app `fd890129b` + the manager's dirty working tree (untouched);
`FinalierProjectFormatKit` is a symlink to `/Users/u_mo_c/Documents/finalier-kit`
at `67ea2a4`, so its two new test files are untracked files in **that**
repository (reported, not committed).

## Files added

| Package | Test file |
|---|---|
| TaptionCoreEngine | `Tests/TaptionCoreEngineTests/PKGPRP1130PropertyTests.swift` |
| TaptionSpeechPolicy | `Tests/TaptionSpeechPolicyTests/PKGPRP1130SpeechCleanupPropertyTests.swift` |
| TaptionFileSupportKit | `Tests/TaptionFileSupportKitTests/PKGPRP1130FileSupportPropertyTests.swift` |
| FinalierProjectFormatKit | `Tests/FinalierProjectFormatKitTests/PKGPRP1130FormatPropertyTests.swift` |
| FinalierProjectFormatKit (`FinalierPackageIO`) | `Tests/FinalierPackageIOTests/PKGPRP1130PackagePropertyTests.swift` |
| TaptionVideoOutputKit | `Tests/TaptionVideoOutputKitTests/PKGPRP1130VideoOutputPropertyTests.swift` |

Each file carries its own hand-written SplitMix64 generator
(`PropertySeededGenerator`, no dependency). A random property runs 1,000
seeds by default (`PKGPRP1130_CASES`; the package publish property uses
`PKGPRP1130_PACKAGE_CASES`) and reports the first five failures as
`seed=<n>: <detail>`, so a counterexample replays exactly. Every random
property that found nothing is a **search**, not a proof; the properties
marked "enumeration" are proofs over the stated finite domain only.

## Counterexamples found

Update 2026-11-30 (owner request, this session): C1 and C2 are **fixed** in
`SpeechCleanupCandidateDetector.swift` (commit b2103b90a, Cut 00.03.75):
`complement` stops at the first range that starts at or past `bounds.end`
(the clamp proposed below), and `detect` drops a filler cue or word whose
clamped range is empty. The `withKnownIssue` markers on the four
TaptionSpeechPolicy properties were removed; they now run as plain
`#expect` regression tests. Verdict: see run5 in the commands table. C3
(FinalierProjectFormatKit) is unchanged and still marked.

The sections below record the counterexamples as found, before the fix.

### C1. `SpeechCleanupCandidateDetector.cutPlan` extends a cut up to a later locked range (TaptionSpeechPolicy) — **severity: high**

- Invariant: the one-tap cut plan covers only frames some cut-suggested candidate proposed, and its ranges are sorted and disjoint.
- Minimal counterexample (deterministic test `cutPlanWithALaterLockKeepsOnlyTheProposedFrames`): one `longSilence` candidate `10..<20`, locked `[30..<40]`, `minimumCutFrames: 2`.
  Expected `[10..<20]`. Actual `[10..<30]`.
- Random search first seeds: `1364197637` (`211..<737` then `322..<737`), `1364197638`, `1364197641`, `1364197643`, `1364197644` (property `cutPlanIsDisjointRespectsLocksAndCoversOnlyProposedFrames`).
- Cause: `complement(of:within:)` appends `cursor..<range.start` for every range of the sorted union without clamping `range.start` to `bounds.end`. `detect` only ever passes ranges already clamped to the timeline, so it is unaffected; `cutPlan` passes the locked union against each candidate range, so a lock that starts after the candidate pulls the cut forward to the lock, through speech, and successive candidates produce overlapping ranges.
- Proposed fix (one line in `complement`): `if range.start > cursor { gaps.append(SpeechCleanupFrameRange(start: cursor, end: min(range.start, bounds.end))) }` and stop the loop once `range.start >= bounds.end`; equivalently clamp each locked range to `range` before subtracting. Behaviour test: the minimal case above.
- Impact: the app's filler/silence cleanup (`SpeechCleanupCoordinator`) applies this plan as one undo step. With any locked cue after a proposed silence, the plan deletes un-proposed footage up to that cue.

### C2. Filler candidates past `totalFrames` are emitted as empty ranges (TaptionSpeechPolicy) — severity: low

- Invariant: every candidate lies inside `[0, totalFrames]` and a cut-suggested candidate is non-empty.
- Minimal counterexample (`fillerCueBeyondTheTimelineIsNotDropped`): cue `944..<1104` text `"음 어"`, `totalFrames 500` → candidate `fillerCue 944..<944`.
- Random seeds: `1364197640`, `1364197644`, `1364197658` (`fillerWord 1490..<1490`, total 1458), `1364197659`, `1364197669`.
- Cause: `clamp` keeps `start = max(start, 0)` but `end = min(end, total)`; when `start >= total` the result is `[start, start)` and nothing drops it.
- Proposed fix: after clamping, `guard !range.isEmpty else { continue }` for filler cues and filler words (silence and sparse paths already filter empties). `cutPlan` ignores empty ranges, so the practical effect is only a stray empty candidate in review lists.

### C3. `TaptionFinalierJSONValue.double(n)` with a whole value decodes as `.int(n)` (FinalierProjectFormatKit) — severity: low, contract mismatch

- Invariant (the type's own doc comment): "lossless, deterministic round trips (integers stay integers)".
- Minimal counterexample (`wholeValuedDoubleDoesNotRoundTrip`): `.double(2)` encodes as `2`, decodes as `.int(2)`.
- Random seeds (`documentsRoundTripThroughDeterministicBytes`): `1364198183`, `1364198184`, `1364198186`, `1364198194`, `1364198202`.
- Cause: the decoder tries `Int64` before `Double`; `JSONEncoder` writes `2.0` as `2`.
- Impact: bytes are deterministic and the numeric value is preserved; only the enum case changes. App DTOs decode the canonical files with their own `Codable` types, so no project data is lost. A consumer that reads the opaque `TaptionFinalierJSONValue` and switches on `.double` would miss whole-valued doubles.
- Proposed fix: either document the normalisation (int/double are one JSON number) or encode whole doubles with a fractional marker. The tolerant property `documentsRoundTripUpToNumericRepresentation` (numbers compared by value) passes.
- The `.finalier` package property was made to use non-whole doubles so it measures the package, not this representation rule.

### Why known issues
The manager asked to keep a failing property but to mark it `withKnownIssue`
when it would otherwise break the package suite. Every one of C1–C3 fails
deterministically on its seeds, so without the marker `swift test` exits 1
for TaptionSpeechPolicy and FinalierProjectFormatKit. The markers are
non-intermittent: if the package is fixed, the test **fails** ("known issue
did not occur") and the marker must be removed with the fix.

## Properties, domains, verdicts

Legend: **E** = proof by enumeration over the stated finite domain; **S** =
seeded random search (cases shown), found nothing unless a C-number is given.

### TaptionCoreEngine (`PKGPRP1130PropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `frameToTimeToFrameIsIdentityOverTheEnumeratedDomain`: `frame(for: time(for: n)) == n` in floor/nearest/ceil | 9 rates {23.976, 24, 25, 29.97, 30, 50, 59.94, 60, 120} × n ∈ 0...300,000 × 3 modes | E, 8.1 M cases | pass |
| `frameToTimeToFrameIsIdentityForLargeRandomFrames` | same rates, n ∈ 300,000...2^40 | S 1,000 | pass |
| `namedRatesResolveToExactRationals` (23.976→24000/1001, 29.97→30000/1001, 59.94→60000/1001, integers→n/1) | 9 rates | E | pass |
| `rateResolutionIsIdempotentAndClose`: `rate(for: rate(for: x).fps) == rate(for: x)`, within 2e-6 relative | x ∈ [1, 240], near-integers, perturbed NTSC | S 1,000 | pass |
| `roundingModesAreOrderedMonotoneAndSnapIsIdempotent`: floor ≤ nearest ≤ ceil, ceil−floor ≤ 1, monotone, `snappedTime` idempotent | t ∈ [0, 36,000 s] | S 1,000 | pass |
| `unitsPerFrameMatchesExactRationalArithmetic` | 9 rates × 9 timescales where divisible | E | pass |
| `adjacentFrameAlignedCuesMeetOnExactlyOneFrame` (SubtitleCueFrameSchedule): adjacent one-frame cues own n−1 and n, no gap/overlap | 9 rates × n ∈ 1...20,000 | E, 180,000 | pass |
| `everyCueOwnsAtLeastOneFrameAndCoversItsOwnStart` | start ∈ [0, 7,200 s], length ∈ [0, 5 s] | S 1,000 | pass |
| `moveKeepsLengthAndReportsExactDeltaOverTheEnumeratedBox` (SubtitleRippleTimingPolicy) | start −10...40 × length 0...40 × requested −50...90 | E, 294,831 | pass |
| `moveIsOverflowSafeOverTheWholeIntRange` | Int incl. ±extremes | S 1,000 | pass |
| `queriesAgreeWithBruteForce` (TimelineIntervalIndex overlapping/containing/first/candidate window vs scan) | 0...40 intervals in −50...200, 8 queries each | S 1,000 (8,000 queries) | pass |
| `itemRecoveryIsIdempotentAndNeverInFlight` (TaptionCaptionQueuePolicy) | 10 item phases | E | pass |
| `queueRecoveryIsNeverRunningAndIdempotent` | 5 phases × dismissed | E, 10 | pass |
| `selectionNeverTouchesSuccessfulOrUnrequestedItems` | 10 × 2 × 2 | E, 40 | pass |
| `retryBudgetAndElapsedAreTotalFunctions` | spent nil/−5...5, uptimes incl. NaN/±inf | S 1,000 | pass |
| `countsProgressAndEstimateFollowTheModel` (PackagedBatchCaptionQueueProgressSummary vs independent count model; progress ∈ [0,1] monotone; estimate nil-iff rule, ≥ 0, non-increasing) | 0...30 items, NaN/inf/negative durations | S 1,000 | pass |
| `randomEditSequencesPreserveTheTrackInvariants` (NLESingleVideoTrackEngine): valid input never yields `outputInvariantViolation`; after every success clips valid/sorted/non-overlapping, non-video items untouched, cut conserves visible frames and source coverage with adjacent halves, move conserves shapes and extent, delete removes exactly the target and shifts only later clips, trim changes exactly the applied delta and keeps gaps on shorten, mark/restore is an involution, `NLETimelineIndex` agrees on total/visible count/point ownership | 1...6 clips (mixed source fps, gaps, tombstones) + 0...2 audio items, 1...12 commands | S 1,000 sequences | pass |

### TaptionSpeechPolicy (`PKGPRP1130SpeechCleanupPropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `candidatesLieInsideTheTimelineAndTheirCue` (+ sorted, unique ids, score ∈ [0,1], locked cues never named) | 0...8 cues (filler/mixed/content/locked/word-timed, some outside timeline), 0...6 VAD regions, random config | S 1,000 | **C2**, fixed → pass (run5) |
| `cutSuggestedCandidatesAreNeverEmpty` | same | S 1,000 | **C2**, fixed → pass (run5) |
| `fillerCueBeyondTheTimelineIsNotDropped` | 1 minimal case | deterministic | **C2**, fixed → pass (run5) |
| `longSilenceNeverOverlapsSpeechOrProtectedCues` (+ silences disjoint) | same | S 1,000 | pass |
| `detectionIsDeterministicAndOrderIndependent` | same, shuffled inputs | S 1,000 | pass |
| `cutPlanIsDisjointRespectsLocksAndCoversOnlyProposedFrames` | same + random minimum | S 1,000 | **C1**, fixed → pass (run5) |
| `cutPlanWithALaterLockKeepsOnlyTheProposedFrames` | 1 minimal case | deterministic | **C1**, fixed → pass (run5) |
| `sparseSpansAreNotRepeatedSilences` | same | S 1,000 | pass |
| `scrubSelectionMatchesTheOverlapRule` | same + random scrub/minimum | S 1,000 | pass |

### TaptionFileSupportKit (`PKGPRP1130FileSupportPropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `streamingProofMatchesWholeDataProofForAnyChunkSize` (CAP1126S01 rule family): streamed proof == whole-data proof == CryptoKit; memo hits once | 0...70 KB random bytes, chunk 1 B...4 MiB | S 250 (disk) | pass |
| `memoNeverReturnsAStaleProofAcrossRewrites` (BLB1125H02/CAP1126S01 rule): same-size in-place rewrite, resize, identical rewrite, untouched | 2...8 steps per file | S 250 (disk) | pass |
| `resolvedPathsNeverEscapeTheRoot` (MRMANI1126 rule): result inside resolved root or throws; leading escaping symlink throws; unsafe components throw; all-safe never throws | 1...5 components from safe/unsafe pieces, two symlinks in root | S 1,000 | pass |
| `reservedNamesAreFreeMinimalAndDistinct` (TaptionPairedOutputNamePlanner): never occupied (case/normalisation), minimal ordinal vs independent scan, distinct pair, no separators, re-reserve differs | 11 stems × 3×3 extensions × 3 suffixes, 0...5 occupied ordinals | S 1,000 | pass |
| `digestIsOrderIndependentAndSensitiveToEveryComponent` (TaptionCheckpointDigest) | 0...6 project proofs ± srt ± mov | S 1,000 | pass |

Observation (not asserted): a stem such as `..7` survives `sanitizedStem`
and produces a dot-leading (hidden) file name `..7.srt`; only `.`/`..` are
rejected. Reported as an observation for the owner, not a defect claim.

### FinalierProjectFormatKit (`PKGPRP1130FormatPropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `srtFormatThenParseRoundsToTheMillisecond` | t ∈ [0, 99 h] | S 1,000 | pass |
| `srtFormatIsMonotoneAndTotal` | pairs in [0, 99 h], NaN/±inf/negatives | S 1,000 | pass |
| `fcpxmlRationalRoundTrips` | n ∈ ±1e9, 10 denominators, zero-denominator and no-suffix negatives | S 1,000 | pass |
| `chapterTimestampAndTitleFollowTheirBounds` vs independent integer formatting | [0, 99 h], random multi-line labels | S 1,000 | pass |
| `displayAndTimelineAreInverseOnTheirDomains` (FinalierTimelineMapping) | 0...6 kept ranges | S 1,000 | pass |
| `geometryRoundTripsThroughThePlayheadCentre` (FinalierTimelineGeometry) | same, zoom 8...900, width 320...2048 | S 1,000 | pass |
| `sealedGenerationsValidateAndRoundTrip` (seal → validate → encode → decode → re-encode; verify accepts sealed bytes and rejects a flipped byte) | sequence 1...50, duplicate/unsorted parents, duplicate blobs, random files | S 1,000 | pass |
| `rootHashBindsEveryField` (7 single-field mutations give 7 distinct hashes; foreign root hash fails decode) | same | S 1,000 | pass |
| `documentsRoundTripThroughDeterministicBytes` (strict equality) | random nested JSON depth 3 | S 1,000 | **C3** (known issue) |
| `wholeValuedDoubleDoesNotRoundTrip` | 1 minimal case | deterministic | **C3** (known issue) |
| `documentsRoundTripUpToNumericRepresentation` | same generator | S 1,000 | pass |

### FinalierPackageIO (`PKGPRP1130PackagePropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `publishThenReopenReturnsTheLastCommittedGenerationUnderRandomFaults`: create + 1...3 random publishes, one under a random fault (crash before/after op 1...40, or failing op 1...6 with ENOSPC/EIO); after every step a fresh reopen with blob verification returns the last committed generation (previous one when the fault struck before the commit rename), same document, same blob bytes, sequence +1 per commit, no conflict heads; package stays writable | 1,000 scenarios on disk | S 1,000 | pass |
| `fileHashMemoNeverPublishesAStaleBlob` (BLB1125H02 rule through the package): `.file` blob rewritten same-size / resized / untouched between publishes with the memo on; ledger hash and read-back bytes equal the disk bytes | 250 scenarios × 1...6 publishes | S 250 | pass |

### TaptionVideoOutputKit (`PKGPRP1130VideoOutputPropertyTests.swift`)

| Property | Domain | Kind / cases | Result |
|---|---|---|---|
| `activeLayersMatchTheBruteForceScanInPlanOrder` (ExportOverlayCompositionPlan interval tree vs `isActive` scan, plan order, normalised descriptors) | 0...40 layers incl. negative/empty/reversed ranges, NaN/out-of-range opacity, equal z; 10 frames each | S 1,000 (10,000 queries) | pass |
| `appendPlanReplaysEveryFrameSignature` (SubtitleVideoExportFrameAppendPlan) | 0...400 frames, 0...12 overlapping cues | S 1,000 | pass |
| `bitrateIsBoundedSteppedAndMonotone` (HEVCExportBitratePolicy) | sizes incl. ≤ 0, fps incl. NaN/0/1000, 3 tiers, HDR | S 1,000 | pass |
| `resolvedQualityCoversTheTimelineEnvelope` (TaptionVideoOutputQualityResolver) | 0...6 random profiles, override, shuffled order | S 1,000 | pass |
| `onlyACriticalStretchCanPause` (ExportThermalThrottlePolicy) | 4 states × low power × 6 elapsed values | E, 48 | pass |
| `invalidTuningFallsBackAndSamplingIsPeriodic` | bad tunings, period −2...50 | S 1,000 | pass |

## Fixed bugs turned into rules

- BLB1125H02 (skip re-hashing unchanged blobs): `memoNeverReturnsAStaleProofAcrossRewrites` (TaptionFileProofMemo) and `fileHashMemoNeverPublishesAStaleBlob` (FinalierFileHashMemo through `publish`). The rule: a memo may skip the hash only when the answer equals the bytes on disk.
- CAP1126S01 (ctime-only drift tolerated, content change rejected): `streamingProofMatchesWholeDataProofForAnyChunkSize`; the ctime-only retry itself stays covered by the existing `TaptionFileProofChangeTimeTests` (it needs a controlled attribute change during the read, not a random one).
- MRMANI1126 (missing leaf vs symlinked root changed the containment verdict): `resolvedPathsNeverEscapeTheRoot` on `TaptionContainedPath.resolve`, the package half of that path; the app-side `BatchCaptionQueueProjectProofs` key/proof ordering is app code, outside this scope.
- QUESAV1126: app-only (`BatchCaptionCollectionStore`), no package rule.
- BUGFIX1118: no report folder exists under `ios/Reports/BUGFIX1118`; nothing to convert.

## Commands and result lines

Runner: `ios/Reports/PKGPRP1130/run_pkg_tests.sh <label> <package>...`
(holds `ios/Scripts/build_lock.sh`, `TMPDIR=/Volumes/QUEHDR1125/tmp`,
`swift test --disable-sandbox --scratch-path /Volumes/QUEHDR1125/spm-pkgprp1130/<package>`).
Toolchain: Apple Swift 6.4.2, Xcode at `/Applications/Xcode.app`, macOS host
(package tests run on the Mac; no simulator, no device).

| Package | Run | Command (inside `run_pkg_tests.sh`) | Result line | Exit |
|---|---|---|---|---|
| TaptionCoreEngine | run3 (`run3-TaptionCoreEngine.log`) | `swift test --disable-sandbox --scratch-path /Volumes/QUEHDR1125/spm-pkgprp1130/TaptionCoreEngine` | `✘ Test run with 319 tests in 41 suites failed after 5.370 seconds with 1 issue.` — all 7 `PKGPRP1130` suites passed (17 tests); the one issue is the pre-existing timing test `NLEClipEditProjectionCacheTests/denseProjectionMaterializesInLinearTime()` (`p95 <= 8.333` ms) at load 90; it passed in run2 (load 20) and failed again solo in `run4-TaptionCoreEngine-projection-solo.log` at load 529. Environmental per `taption-validate-change`; not touched by this work. | 1 |
| TaptionSpeechPolicy | run5 after the C1/C2 fix (`run5-TaptionSpeechPolicy.log`) | `zsh ios/Reports/PKGPRP1130/run_pkg_tests.sh run5 TaptionSpeechPolicy` (same `swift test --disable-sandbox --scratch-path .../TaptionSpeechPolicy`) | `✔ Test run with 77 tests in 13 suites passed after 8.216 seconds.` — zero known issues; `cutPlanIsDisjointRespectsLocksAndCoversOnlyProposedFrames()`, `cutPlanWithALaterLockKeepsOnlyTheProposedFrames()`, `candidatesLieInsideTheTimelineAndTheirCue()`, `cutSuggestedCandidatesAreNeverEmpty()`, `fillerCueBeyondTheTimelineIsNotDropped()` all pass | 0 |
| TaptionSpeechPolicy | run2 (`run2-TaptionSpeechPolicy.log`, before the fix) | same with `.../TaptionSpeechPolicy` | `━ Test run with 49 tests in 8 suites passed after 0.534 seconds with 5 known issues.` (the 5 known issues are C1 ×2 and C2 ×3) | 0 |
| TaptionFileSupportKit | run3 (`run3-TaptionFileSupportKit.log`) | same with `.../TaptionFileSupportKit` | `✔ Test run with 19 tests in 7 suites passed after 9.169 seconds.` plus XCTest `Executed 10 tests, with 0 failures` | 0 |
| FinalierProjectFormatKit (both targets) | run2 (`run2-FinalierProjectFormatKit.log`) | same with `.../FinalierProjectFormatKit` | `━ Test run with 69 tests in 8 suites passed after 2.457 seconds with 2 known issues.` (C3 ×2) and `✔ Test run with 30 tests in 2 suites passed after 236.063 seconds.`; stdout `PKGPRP1130 package property: cases=1000 faultless=968 committedUnderFault=116 rolledBack=884` | 0 |
| TaptionVideoOutputKit | run2 (`run2-TaptionVideoOutputKit.log`) | same with `.../TaptionVideoOutputKit` | `✔ Test run with 25 tests in 7 suites passed after 0.207 seconds.` plus XCTest `Executed 7 tests, with 0 failures` | 0 |

Wall time of the heavy properties: FrameTimeQuantizer enumeration 5.4 s,
NLE random sequences 0.8 s, package publish/reopen 179 s, memo-through-package
56 s, file integrity 9 s. Mac load averages during the runs ranged 5–530
(other sessions building); only the pre-existing timing test above reacted.

Run 2 (`run2-*.log`) also carried two wrong expectations of mine, corrected
for run 3 without touching any package: `elapsed(since:at:)` maps an
overflowing `uptime - start` (two finite extremes) to 0 by design, and a
`TaptionContainedPath` piece such as `a/b` is two safe components after the
join, while `\`, `:` and `%` are legal in `.fileSystem` syntax.

Run 1 (`run1-*.log`) is the discovery run: TaptionCoreEngine and
TaptionVideoOutputKit did not compile (test-file syntax, fixed), and the
other three packages reported the counterexamples C1–C3 plus two wrong
expectations in my own model (name-planner suffix trimming; a deeper
`escape` component is a nonexistent leaf, not the symlink), corrected before
run 2.

## Not covered, and why

- `StreamingLoudnessNormalizer`, `HardwareVideoEncoder`, `VideoOutputSamplePipeline`, `ServerSubtitle*` (TaptionVideoOutputKit): AVFoundation/VideoToolbox or sample-buffer owners, not pure; no property written.
- `TaptionCoreEngine` NLE clip-transition, trackpad, waveform, circular-touch and presentation policies: geometry/gesture state machines whose invariants are not stated in one sentence anywhere; left to the owners rather than invent rules.
- `TaptionSubtitlePolicy`, `TaptionThemeKit`, `TaptionBottomMenuKit`, `TaptionAvatarPolicy`, `TaptionSpeechRuntimeKit`, `TaptionSpeechServerCore`, `TaptionCutAnalysisKit`, `TaptionSubtitleLearningKit`, `TaptionVADRuntime`, `TaptionEditorTestSupport`: outside the five packages the brief named; not examined.
- `FinalierPackage` managed media, snapshot and conflict-head paths: covered by the existing scenario tests only; the property exercises publish/open/readBlob.
- Disk-backed properties use 250 or 1,000 scenarios (stated per row); they are searches on the Mac's APFS, not on iOS.
- Nothing here is device, simulator or App Store evidence.

## 2026-12-01 — BUG-011 closed as documented (owner choice "1 1 1", item 3)

- Decision: a whole-valued `.double` decodes as `.int` with the same value; this is the contract, not a bug. Documented on `TaptionFinalierJSONValue` (`TaptionFinalierPackageLayout.swift`).
- Tests: `withKnownIssue` removed; `documentsRoundTripThroughDeterministicBytes()` compares against the canonical number form; `wholeValuedDoubleDecodesAsTheSameIntegerValue()` pins the rule.
- Evidence: `bug011.log`, `swift test --filter PKGPRP1130FormatPropertyTests` exit 0, 11 tests in 3 suites passed.
- Note: the package lives in the finalier-kit repository (symlinked); its commit is separate from the app repo. Not committed.
