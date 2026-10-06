# Taption 00.02.96 (300)

- Release app version: `00.02.96`
- Document version: `00.02.96-ios`
- App build number: `300`
- Request: `REV007D362`.
- Source: freeze the child-folder permission preflight fix and focused group/child regression before the authorized300 device/TestFlight cycle. Clean binary source7bbd701c4550843d5fbf6dbd039bc58a69c50eb9 is recorded in Reports/REV007D362/candidate-300.json; later docs commits are separate.
- Delivery: owner explicitly authorized main commit/push, clean state and additional TestFlight/Internal upload.

## Changes

- Inspect native deletion roots through throwing file attributes. Parent traversal denial now rejects deletion before intent or completion markers; only explicit missing-file errors allow an empty plan.
- Exercise both group and individual child permission denial, saved-edit/marker preservation and retry after restoring access.
- Retain prior deletion recovery, original-media protection, subtitle defaults and diagnostics.

## Evidence status

- Scoped review covers deletion/permissions/retry, path ownership, source/export preservation, UI publication/concurrency, subtitle defaults, recognition/background diagnostics, test isolation and release provenance. One P1 found and fixed; no additional new blockers identified in that scope. Reports/REV007D362/review.json.
- Real chmod probe of extracted current owner before fix accepted an empty plan for denied child edits; fixed owner throws NSCocoaErrorDomain257. This is distinct from app test execution.
- Candidate300 iPad exact19 selectors/37 cases all PASS; failed/skipped/missing0, every Boolean condition confirmed, missing-selector/missing-argument negative controls and zero-execution gate passed. Previously untested child traversal denial now rejects before marker changes and retries successfully after permission restoration.
- Normal300 app build has no unit-test plugins; generated source7bbd701c4, install/launch and runtime00.02.96/300 confirmed. Cold relaunch rendered Home0; exact RemoteControl1/1 passed. Preferences12 keys and catalogs0 remained unchanged, as did57/78 queues/current raw bytes. Subsequent UI007S363 Help version details directly read the installed full SHA7bbd701c4550843d5fbf6dbd039bc58a69c50eb9. TestFlight client installation remains unobserved.
- Canonical archive/export/signatures/GPU/internal-only export/source/version/build and upload passed. ASC buildcd77bc80-0f2f-47ac-b1eb-55ad8028c483 VALID/INTERNAL_ONLY, Internal group contains build, tester1/IN_BETA_TESTING and authored ko/en-US notes readback PASS. Reports/REV007D362/delivery-verdict-300.json.
- Shared DerivedData package manifests were missing; first build stopped before app compilation/tests. A fresh owned /tmp/taption-rev007d362-device path resolved packages and completed with all required expanded Swift5/Lifetimes/sandbox/regex flags. Shared outputs and SourcePackages were not patched or purged. All9 frozen app/test inputs stayed unchanged.
- Prior299 actual3 deleted projects stayed absent after cold relaunch, settings/57/78 queues were preserved and exportedSRT57 inventory unchanged after targeted legacy-root data repair. These facts remain299 evidence;300 does not inherit physical UI proof.

- UI007S363: physical iPad subtitle System Save/Cancel/My Defaults round trip and cold relaunch Plain passed. Owner settings/default files were restored; preferences semantics and57/78/current queue bytes preserved. Exact RemoteControl1/1 passed, with one immediate-reopen harness failure retained separately. This used an empty editor; project export/iPhone behavior remains unproved.

## Current gates

- Full media/touch coverage beyond observed Home0, TestFlight client install, external Files/iPhone UI, speech input failure, whole-background0/2 and listening remain separate unproved gates.
