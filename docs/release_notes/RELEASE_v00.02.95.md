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

- Clean candidate source: 5f299ea823e5e3aac218e9250b73adbb032b4479, committed and pushed before builds. Later documentation commits do not change binary provenance.
- Fixed source Simulator18 exact selectors/35 cases and iPad299 native19 selectors/36 cases passed; failed/skipped/missing0. All4 previously failing physical original-protection cases passed. Candidate298 failed physical evidence remains preserved and298 was not uploaded.
- Normal299 app installed and launched separately from the test host. Runtime version299 was observed. Preferences restored through UserDefaults matched the original raw baseline after native tests. After normal/cold relaunch and UI actions, all12 preference keys and both4-entry catalog JSON meanings matched; catalog serialization key order changed raw Data. Original57/78 queues/current pointer remained byte-identical.
- UI automation enabled by the owner: r4 and r5 exact RemoteControl session each1/1 passed. Screens show3 groups, group delete context menu, authored Korean preservation confirmation, dismissal without deletion, unchanged list and rendered Home4 entries after cold relaunch. This proves those observations, not positive deletion of a project.
- Canonical archive/export/signatures/GPU entitlement/source/version/build admission and upload exited0. ASC299 VALID/INTERNAL_ONLY, designated Internal group build visibility, tester1/IN_BETA_TESTING and authored ko/en-US notes readback passed. IPA SHA256 ceabe4887d514cd27fc6a77b0783c5fc4347166803fd5d971d3e7761c38b960c.
- Evidence: ios/Reports/FIX006P360/delivery-verdict-299.json and artifact-admission-299.json; ios/Reports/DEV006I359/physical-unit-r2-selector-verdict.json, preservation receipts/semantic verdicts and remote-control-r4/r5 results/screens.

## Current gates

- Original3 projects were preserved. Their actual positive deletion, immediate removal and non-reappearance remain open, as does controlled fixture positive UI deletion. Opening groupD3 on299 still reports project unavailable; do not infer the exact original3 failure cause from passing fixtures.
- Installed runtime SHA direct readback remains unproved after host LLDB crashed during attach. Generated build/IPA source5f299 and runtime version299 are separate proved gates. TestFlight client299 installation and ASC website screen observation remain unobserved.
- External Files/permission UI, subtitle Save/Cancel/My Defaults, iPhone physical UI, whole-background0/2 and listening remain open in the live trackers.
