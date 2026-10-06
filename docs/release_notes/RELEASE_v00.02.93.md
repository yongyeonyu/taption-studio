# Taption 00.02.93 (297)

- Release app version: `00.02.93`
- Document version: `00.02.93-ios`
- App build number: `297`
- Requests: `FIX006D357`, `LOG006D356`, `PRJ006F339`, `PTH006F348`.
- Source: frozen local changes on `ba1dc1a42436b53ad132447662d8b695f3af259a-dirty`; the base commit alone does not contain this candidate. Exact inputs, source patch and delivery evidence belong to `ios/Reports/FIX006D357/`.
- Delivery: owner-authorized TestFlight/Internal delivery. The owner will reproduce the affected project deletions on iPad and upload a fresh session log.

## Changes

- Resolve a collection's bound folder bookmark before checking deletion and export locks. A legacy checkpoint without a child bookmark can recover one contained folder from its parent's grant when the recorded folder is absent. Preserve a surviving recorded folder; reject ambiguous grants and symlink escapes.
- Validate the saved queue ID, schema, child identities and folder binding before missing-manifest cleanup. Prove absence through a readable authorized ancestor. Preserve originals inside relocated assets, exported captions, edit metadata after rejection and active export locks.
- Record deletion target IDs, bookmark/scope observations, error domain/code and matching catalog counts before and after deletion. Publish successful deletion to Home and persisted recent/collection catalogs; preserve collection records after an unavailable or denied folder failure.
- Retain candidate296's recognition diagnostics, settings placement and four review fixes without changing their behavior.

## Evidence status

- Simulator build-for-testing r2 and focused execution exited0. All18 exact logical selectors and35 cases including every boolean argument combination passed; failed0/skipped0/missing0. Missing-selector/argument negative controls and the zero-execution gate passed. The4 source/test inputs remained frozen. This run preceded the version-only candidate cut.
- The first run compiled successfully but failed2 logical selectors/4 parameter cases. Preserve its xcresult and failure classification. The source defect in parent-only redirect and incorrect XML fixture comparisons were repaired before r2.
- Eight AVAudioSession main-thread warnings appeared in both r1 and r2. Record them separately from test failures; these tests do not prove audio or physical interaction behavior.
- macOS Foundation's independent bookmark authority probe passed6 checks. It is separate from app, Simulator and physical iPad evidence.
- Swift syntax, documentation and diff checks passed. The successful Simulator build supplies compilation proof; syntax parsing alone does not.
- Candidate297's exact version checkpoint executed1/passed1/failed0/skipped0/missing0; selector admission and the zero-execution gate passed. The initial archive preflight exited75 before Xcode because the8GiB requirement was unmet. Free space subsequently reached8.72GiB and the same frozen candidate completed canonical archive/export with exit0. Both signed artifacts read back00.02.93(297) and ba1dc1a42436b53ad132447662d8b695f3af259a-dirty, Internal-only export and the GPU entitlement. Newly added deletion diagnostic strings are present in the archive executable. artifact-admission-297.json records IPA137728511bytes and its complete SHA256.
- The quiet Xcode log contains two "command failed with exit code0 but produced no further output" diagnostics. Preserve them separately: the canonical command completed successfully, current compile outputs exist and signed artifact admission passed. No dependency incompatibility or product source failure was inferred from those messages.
- Upload exited0. ASC processing is VALID/INTERNAL_ONLY; Internal contains297 with one tester and internal state IN_BETA_TESTING. Korean/English beta notes match their authored text. delivery-verdict-297.json and asc-internal-readback.json record these server facts. Browser UI and physical install/launch/deletion remain owner-delegated and unobserved; API readback does not close those gates.
- The uploaded296 log records7 collection.json deletion failures and2 separate successes without target IDs or raw resolved paths. It proves the missing-file failure and retained catalog behavior, but cannot attribute all7 failures to this one source defect.
- Candidate296's replaced release note and immutable delivery evidence remain preserved in Reports and Git history.

## Current gates

- Install297 on the owner's iPad, delete the affected projects, check Home immediately, relaunch and check that deleted cards remain absent. Upload a fresh log for any failure or reappearance.
- Preserve original media, exported captions, existing projects and the57/78 queues. No owner data was used or deleted for these Simulator fixtures.
- Actual Files/unknown legacy roots, permission loss, partial-delete retry, subtitle Save/Cancel/My Defaults, additional source recognition and listening remain physical gates.
- Prior iPad whole-background0/2 and GPU/expiration diagnosis remain open. Simulator, API or iPhone evidence cannot close them.
- Other unfinished outcomes remain in temp.md/test.md.
