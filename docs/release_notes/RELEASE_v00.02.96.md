# Taption 00.02.96 (300)

- Release app version: `00.02.96`
- Document version: `00.02.96-ios`
- App build number: `300`
- Request: `REV007D362`.
- Source: freeze the child-folder permission preflight fix and focused group/child regression before the authorized300 device/TestFlight cycle. Candidate source will be recorded in Reports/REV007D362/candidate-300.json; later docs commits are separate.
- Delivery: owner explicitly authorized main commit/push, clean state and additional TestFlight/Internal upload.

## Changes

- Inspect native deletion roots through throwing file attributes. Parent traversal denial now rejects deletion before intent or completion markers; only explicit missing-file errors allow an empty plan.
- Exercise both group and individual child permission denial, saved-edit/marker preservation and retry after restoring access.
- Retain prior deletion recovery, original-media protection, subtitle defaults and diagnostics.

## Evidence status

- Scoped review covers deletion/permissions/retry, path ownership, source/export preservation, UI publication/concurrency, subtitle defaults, recognition/background diagnostics, test isolation and release provenance. One P1 found and fixed; no additional new blockers identified in that scope. Reports/REV007D362/review.json.
- Real chmod probe of extracted current owner before fix accepted an empty plan for denied child edits; fixed owner throws NSCocoaErrorDomain257. This is distinct from app test execution.
- Candidate300 focused exact19 selectors/37 cases, install/runtime, canonical archive/export/signature/source/upload and ASC Internal readback remain pending.
- Prior299 actual3 deleted projects stayed absent after cold relaunch, settings/57/78 queues were preserved and exportedSRT57 inventory unchanged after targeted legacy-root data repair. These facts remain299 evidence;300 does not inherit physical UI proof.

## Current gates

- Execute300 focused19 selectors/37 cases with fresh post-deletion owner baseline; preserve catalogs0, other settings and57/78 queues/current.
- Canonical300 signed archive/export/provenance and upload; ASC VALID/INTERNAL_ONLY/Internal group/tester/IN_BETA_TESTING and authored Korean/English notes readback.
- Direct installed runtimeSHA, new300 representative UI, TestFlight client install, external Files/iPhone UI, speech input failure, whole-background0/2 and listening remain separate unproved gates.
