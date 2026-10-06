# Taption 00.02.94 (298)

- Release app version: `00.02.94`
- Document version: `00.02.94-ios`
- App build number: `298`
- Requests: `GIT006D358`, `DEV006I359`, `FIX006D357`, `PRJ006F339`.
- Source: unchanged deletion behavior from the committed297 fix on main9c63c93528aee78c17138cb4e02d427c342d504d. This owner-requested additional upload needs a unique build after297 was delivered. The clean candidate commit and frozen inputs will be recorded in ios/Reports/GIT006D358/candidate-298.json and source-freeze-before-archive.json; later documentation commits are separate.
- Delivery: explicitly authorized main commit/push and additional TestFlight/Internal distribution. Physical iPad validation is separately authorized and pending its UI-automation prerequisites.

## Changes

- Carry forward297's collection deletion recovery from bound folder bookmarks and one contained parent grant. Preserve a surviving recorded folder; reject ambiguous grants, foreign roots, permission loss and symlink escapes.
- Retain original media and exported captions; protect originals in relocated assets and active exports. Publish successful deletion to Home and persisted catalogs, retaining rejected records for retry.
- Retain deletion target IDs, access observations, error domain/code and catalog counts. No deletion behavior changed after297's passing focused run.
- Retain the settings placement, subtitle defaults review fixes and recognition diagnostics. This additional build changes the version label and committed source provenance only.

## Evidence status

- The4 deletion source/test inputs match FIX006D357 r2 exactly. Reuse18 logical/35 parameterized cases passed, failed0/skipped0/missing0 and selector/argument negative controls. Unchanged tests are not repeated; they do not prove physical behavior.
- Existing297's checkpoint1/1 and VALID/Internal/tester1/IN_BETA_TESTING remain prior-candidate evidence. Its embedded ba1dc1a42436b53ad132447662d8b695f3af259a-dirty source is immutable and is not relabeled as a later main commit.
- Candidate298's fresh Simulator build-for-testing and test-without-building exited0. Exact TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint() executed1/passed1/failed0/skipped0/missing0. Missing-selector negative control and the zero-execution gate passed; all7 source/test/version inputs remained frozen. Expanded Swift driver flags confirm Swift5, disabled sandbox, Lifetimes, bare-slash regex and no index store.
- Canonical298 archive/export, signatures, GPU entitlement, embedded clean source/version/build, upload and ASC processing/Internal group/tester/notes readback are pending.
- Connected iPad registry reads00.02.92(296). Existing57/78 queue bytes/hashes were captured, both stopped/resumeOnForeground=false. UseDestinationArtifacts did not reinstall the target. The first runner attempt lacked a profile output path; the corrected second attempt timed out enabling UI automation. Its xcresult has one synthetic runner failure and zero matching RemoteControl selectors or executed UI commands. Device setting,297 installation and physical deletion remain unproved.
- Prior AVAudioSession warnings, background0/2, external-folder faults and the original3 affected projects remain separate open gates. A new label or successful archive cannot close them.
- Reports/DEV006I359/ preserves registry, queue/catalog baselines, runner artifacts and classifications. Reports/GIT006D358/ preserves Git/candidate/distribution evidence. The replaced297 note remains in Git and the report.
- A focused physical app-test lane will exercise19 exact logical selectors/36 cases: the18 deletion selectors plus the version checkpoint. Every fixture has an owned temporary root/defaults suite or unique private job and does not select the owner's queue. Physical app-test logic and UI screen/gesture observation remain separate gates.

## Current gates

- Build from the clean committed candidate, prove signed artifact admission, upload and confirm VALID/INTERNAL_ONLY, designated Internal membership/tester and IN_BETA_TESTING plus authored Korean/English notes.
- Enable iPad UI automation, read back the installed candidate and exercise controlled confirmation cancellation/deletion/Home immediacy/cold relaunch. Preserve existing queues and user records.
- Actual deletion of the original3 projects, Files/unknown roots, permission loss, partial-delete retry, subtitle Save/Cancel/My Defaults and iPhone physical UI remain unproved until observed.
- Preserve original media, exported captions, existing user projects and57/78 queues. Controlled fixtures do not authorize deleting user projects or resuming their queues.
- Actual iPad whole-background0/2, GPU/expiration diagnosis and listening remain open. Other unfinished outcomes stay in temp.md/test.md.
