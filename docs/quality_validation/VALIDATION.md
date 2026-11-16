# FINALiER validation contract

Use `$taption-validate-change` for proof selection and execution. This document
defines what each proof surface means and the current product gates.

## Proof surfaces

Treat these as separate facts:

- source or document inspection;
- focused unit test;
- generic build;
- simulator behavior;
- physical-device install and version readback;
- physical-device runtime or touch behavior;
- archive, export, upload and App Store state.

A PASS on one surface never implies another.

## Stable public candidate gate

A stable public candidate exists only when all required evidence identifies the
same frozen source revision and candidate version/build:

- release blockers are closed or explicitly accepted by the owner as known
  limitations;
- the candidate version set and active release note pass static agreement;
- focused tests and the serialized app build pass for the candidate source;
- physical install and version/SHA readback identify that same source;
- representative iPad touch and trackpad motion pass for every changed
  interaction surface, with iPhone proof added where compact layout or public
  behavior differs;
- changed save/reopen, export or professional-editor handoff paths pass their
  matching representative fixtures;
- archive, TestFlight/App Store processing and account readiness are reported
  independently rather than inferred from local proof.

A Draft PR, dirty worktree, simulator-only result, static screenshot or local
version edit is not a stable public candidate. Any source change after the cut
invalidates the old candidate for the next physical or distribution cycle.

## Reproducible source-build gate

- Xcode Cloud and release build hooks must not fetch copy or model inputs,
  require a content-service secret, or mutate tracked source and resources.
- Help and app copy source: `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
  "Help 정책". The pre-build hook runs read-only localization and
  documentation checks and fails if the tracked worktree changes.
- A build reports the exact Git SHA, version/build and dependency/model
  provenance. The same frozen inputs must be sufficient to reproduce the same
  app content without Notion or another mutable external source.

## Commercial project-durability gate

A native `.finalier` implementation is not public-release ready until
focused fault-injection and representative Files/iCloud/external-media tests
prove:

- one complete generation is published or the previous complete generation
  remains readable after cancellation, crash, low storage and write failure;
- the package schema is versioned, an unsupported or invalid newer generation is
  quarantined without touching the last valid one, and there is no legacy
  project migration (owner decision);
- external bookmarks, managed media, missing-media relink, duplicate/rename,
  Consolidate Media and iCloud conflict-copy behavior preserve project truth;
- SRT and FCPXML are regenerated derivatives and cannot become newer competing
  document authorities.

## Shipping localization gate

- English and Korean public shipping entries, Help, errors/recovery,
  privacy/consent and accessibility labels are authored and reviewed.
- `build_localization.py report` shows zero `N/A` for the English and Korean
  shipping catalog. Runtime automatic translation is not release proof.
- Focused localization tests prove stable keys, placeholder parity, generated
  resource agreement and English fallback without exposing `N/A`.

## Device-surface regression matrix

Project schema, edit commands, frame meaning and export semantics must agree on
iPad and iPhone even when the visible feature set differs. Run physical proof
on every device surface touched by a change. Advanced iPad-only presentation
does not require duplicating its exact layout on iPhone, but opening, editing,
saving and exporting the same project may not lose hidden data.

## Concurrent analysis and editing gate

For every analysis job that can overlap playback or subtitle editing, exercise
dispatch, progress, completion, cancellation and failure while the user edits
text and timing and continues playback. Require current project/media identity,
stable-ID and revision checks at publication; a conflicting late result is
rebased only when its source text remains valid or is rejected without
overwriting the foreground edit. Analysis Undo/cancellation may revert only
analysis-owned mutations, and save/reopen must retain both the accepted result
and every foreground edit. Record each job and the editor path separately.

## Current performance gates

Recheck the named source constant before reporting a changed value.

- Synchronous input work: `4.167 ms` at the 240 Hz work budget
  (`InteractionFrameBudgetPolicy.targetRefreshHz`).
- Visible presentation p95: `8.333 ms` on a 120 Hz display
  (`BetaDeviceTestRunner+EditingLatencyMatrix.swift`).
- Release decoder settle: `<= 100 ms`
  (`TimelineScrubSeekCoalescerTests` and
  `VideoPlaybackUXControllerTests`).
- Playback heartbeat: p95 `<= 50 ms`, max `<= 120 ms`
  (`BetaDeviceTestRunner.swift`), valid only with at least one recognized
  non-gap subtitle.

Do not merge these metrics. Report p50, p95, maximum, invocation count,
timeouts and display-link stalls separately.

## Input callback visibility gate

The required publication order and budget are defined in
`docs/product_behavior/EDITOR_INPUT_CALLBACK_VISIBILITY.md`. The gate: the
post-callback assertion passes without pumping the run loop. Use
`EditorInputCallbackVisibilityContractTests` as the broad source guard and the
nearest owner test for behavior. Physical motion remains a separate gate.

## Evidence boundaries

### Test execution

An exact selector includes its parentheses. A missing-parentheses selector can
exit successfully with zero tests. Prove total, passed, failed and skipped from
the same xcresult. Zero executed tests are neither PASS nor product FAIL.

A full `TaptionTests` run executes XCTest and Swift Testing in one host. Report
them separately: parallel Swift Testing starves main-actor and wall-clock tests
that pass with `-parallel-testing-enabled NO`, so a parallel-only failure is a
scheduling finding until the serial lane also fails. Tests tagged
`.timingSensitive` (`ios/TaptionTests/TimingSensitiveTag.swift`) are proved in
that serial lane (`ios/Scripts/run_timing_sensitive_tests.sh`) beside the full
run. A regression verdict compares with a same-revision baseline only.

### Nested sandbox

When the shell already runs inside a sandbox (an agent session, a CI sandbox),
the Swift compiler cannot create the sandbox it uses to expand macros. The
failure is reported against a macro, never against the sandbox, so it reads like
a source error:

```
sandbox-exec: sandbox_apply: Operation not permitted
error: external macro implementation type 'SwiftMacros.TaskLocalMacro' could not
       be found for macro 'TaskLocal()'; ... swift-plugin-server produced
       malformed response
```

`@TaskLocal` appears in `FluidAudio` and `swift-snapshot-testing`, so this
surfaces as a build failure in a third-party package that has not changed. It is
not a code defect and not a credential problem. Two ways out:

- `swiftc -disable-sandbox` for a direct compile; `swift test --disable-sandbox`
  for SwiftPM (the format kit documents this in its own README).
- `OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'` for `xcodebuild`.

Do not record such a failure as a product FAIL, and do not "fix" it by pinning
an older dependency: the pinned version still uses `@TaskLocal`.

### Sandboxed `xcodebuild`

The same nesting breaks Xcode's own machinery, in three places that each look
like a different defect:

- **Run-script phases.** Xcode wraps `PBXShellScriptBuildPhase` in
  `sandbox-exec`, which cannot nest, so `Generate Build Provenance` and the
  localization hook fail with `sandbox_apply: Operation not permitted` and
  `PhaseScriptExecution failed`. Pass `ENABLE_USER_SCRIPT_SANDBOXING=NO`. This
  disables the sandbox around *our* scripts only; it does not weaken signing.
- **DerivedData.** `xcodebuild` may fail to write
  `~/Library/Developer/Xcode/DerivedData/.../info.plist` (`Operation not
  permitted`, `Unable to write to info file`) even when the surrounding shell can
  `touch` the same path. Pass an explicit `-derivedDataPath` on the external
  work volume (`taption-validate-change` "Build safely"). This is a harness
  workaround, not a project setting — never commit it into the pbxproj.
- **Package resolution.** `-list` and builds fail with `Couldn't fetch updates
  from remote repositories` (exit 74) when the session has no network. Pass
  `-disableAutomaticPackageResolution`; the resolved state is already pinned by
  `Package.resolved`.

Two further traps are not sandbox-related but produce the same "the build is
broken" reading:

- the unit-test action belongs to scheme `Taption` (testable
  `TaptionTests.xctest`). `Taption Tests` is a *host app* and is not configured
  for the test action, so `-scheme "Taption Tests"` exits 66 with
  `not currently configured for the test action`. That is a scheme fact, not a
  test failure;
- Swift Testing reports outside the XCTest summary. A `-only-testing` run prints
  `Executed 0 tests` while the real result is the following
  `✔ Test run with N tests in M suites passed`. Treat the `Executed 0` line as
  uninformative whenever Swift Testing suites are in scope — the same rule as
  the missing-parentheses selector above, from the other direction.

A negative result from a tool that can silently return nothing is not evidence
of absence. A shell search that finds no match in a file known to contain the
pattern is a broken search; confirm with a second reader (the editor's search,
`awk`, or a diff) before concluding that a change is missing.

### Simulator

The simulator cannot prove physical touch, HEVC/device codec behavior or
drawable-presentation acknowledgement that depends on
`MTLDrawable.addPresentedHandler`. A zero counter on a structurally unavailable
simulator path is no evidence about the device path.

### Shared file and queue policies

Package checks must use public imports and prove persisted phase strings,
proof keys and checkpoint digest compatibility. File integrity checks cover
same-size rewrites with restored mtime, mutation during hashing, cancellation,
legacy literal filenames, escaping symlink ancestors and actual read limits.
App adapter tests separately prove that the store/coordinator uses those rules.
Stamp-based memo reuse is a filesystem observation, not an external-provider
content guarantee. A progress value below 100% is not a measured speedup;
only successful delivery authorizes terminal completion.

### Console and runtime warnings

App-container and exported iCloud JSONL logs do not contain SwiftUI runtime
warnings. A no-warning gate requires console/os_log capture during the exact
interaction window. Missing console capture is an unmet precondition, not zero
warnings.

### Automation-mode timeout

`Timed out while enabling automation mode` is infrastructure evidence until a
named test executes. `host-automation-mode.log` reports the Mac host's state,
not the iPad setting. Keep host preflight, iPad Enable UI Automation state,
pairing/DDI, runner output and xcresult separate.

### Runtime flags

`run_beta_device_test.sh` forwards `AISS_*` variables by prefix. Every A/B lane
must record both the requested value and the app-reported effective value.
Mismatch fails the lane.

### Representative fixture

The canonical long performance fixture is Git-ignored and may need explicit
provisioning in a worktree. Missing media or synthetic subtitles make touch,
playback, editing, keyboard, pinch and performance conclusions inconclusive.

## Verdict discipline

- Product FAIL: quote the exact observed failure.
- Harness or unmet precondition: name the missing prerequisite.
- Regression: compare only with a same-revision baseline.
- Build success: compilation/signing only.
- Install success: app transfer only.
- Readback: installed identity only.
- Physical behavior: current representative-media observation only.

Store generated evidence in `ios/Reports/` or the active `handoff/` cycle.
