# Taption 00.02.95 (299)

- Release app version: `00.02.95`
- Document version: `00.02.95-ios`
- App build number: `299`
- Requests: `FIX006P360`, `DEV006I359`, `GIT006D358`, `FIX006D357`, `PRJ006F339`.
- Source: fix the iPad original-media protection failure discovered after candidate298 was cut. Candidate299 is required because app behavior changed; candidate298's failed physical evidence remains immutable and it will not be uploaded. The clean candidate commit and frozen inputs are recorded under ios/Reports/FIX006P360/; later documentation commits are separate.
- Delivery: main commit/push, physical iPad tests and additional TestFlight/Internal delivery are explicitly authorized.

## Changes

- Normalize both protected source paths and enumerated project.assets paths through the existing canonicalFilePath helper. iPad Foundation can return /var bookmarks and /private/var enumeration URLs for the same file; original-media protection now compares them consistently before deleting a native project tree.
- Preserve297's deletion recovery through bound collection bookmarks or one contained parent grant. Retain failed records and edits, reject foreign or ambiguous grants and symlink escape, honor active export locks, and publish successful deletion to Home and persisted catalogs.
- Limit the shared ContentViewModel test suite's preference reset to Simulator. Physical tests preserve owner preferences and can explicitly restore the supplied baseline through UserDefaults to keep the daemon and disk state consistent.
- Retain the settings placement, subtitle defaults fixes and recognition diagnostics.

## Evidence status

- Candidate298's physical native tests executed all19 exact selectors/36 cases:17 logical/32 cases passed;2 original-protection selectors/4 cases failed with8 assertion issues. Only owned temporary originals were deleted. This is a product failure, distinct from the UI-automation timeout.
- The physical test suite also emptied the owner's preferences through a shared initializer. The before baseline was restored while the app was stopped; immediate raw file bytes/hash and both4-entry catalogs matched. Native UserDefaults and normal-relaunch verification remain pending. Existing57/78 queue files and current pointer remained byte-identical after that run.
- Fixed source Simulator build-for-testing and test-without-building exited0. All18 exact deletion selectors/35 argument cases passed, with0 failed/skipped/missing and successful missing-selector/missing-argument negative controls and zero-execution gate. All6 source/test input hashes remained frozen. These tests used the298 label before the299 cut;299's checkpoint is included in the physical19-selector run.
- Reports/FIX006P360/focused-r2-selector-verdict.json and source-freeze-after-simulator.json preserve the fixed-source evidence. Reports/DEV006I359/ preserves the iPad baseline, failed298 run and recovery receipts.
- Candidate299's clean-source physical19-selector/36-case run, installed version/source readback and preferences/queue readback are pending. Source tests do not prove rendered Home or touch behavior.
- Canonical299 archive/export/signatures/GPU entitlement, embedded source/version/build, upload and ASC VALID/INTERNAL_ONLY, designated Internal group/tester visibility, IN_BETA_TESTING and authored Korean/English notes readback are pending.
- Prior297 delivery remains VALID/Internal/tester1/IN_BETA_TESTING with immutable ba1dc1a42436b53ad132447662d8b695f3af259a-dirty provenance. It is not relabeled as the299 candidate.

## Current gates

- Verify the4 previously failing original-protection cases on iPad without changing their expectations. Confirm all19 selectors/36 cases, restored preferences/catalogs and byte-identical57/78 queues/current pointer, including normal app relaunch.
- Restore and read back the normal299 app separately from the test host, then complete signed TestFlight/Internal delivery.
- UI automation previously timed out enabling automation mode; its synthetic runner failure executed0 RemoteControl selectors/commands. Controlled confirmation cancellation/deletion, immediate Home update and cold-relaunch screens remain unproved until automation is available.
- Actual deletion of the original3 projects, external Files/permission cases, subtitle Save/Cancel/My Defaults and iPhone physical UI remain open. Preserve user projects, original media, exported captions and queues.
- Whole-background0/2, GPU/expiration diagnosis and listening remain open. Other unfinished requests remain in temp.md/test.md.

