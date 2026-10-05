# Taption 00.02.87 (291)

- Release app version: `00.02.87`
- Document version: `00.02.87-ios`
- App build number: `291`
- Requests: `PRJ006F339`, `REL006D338`.
- Delivery: main source commit/push, signed archive/export, Internal-only TestFlight and actual iPad TestFlight install/launch/readback completed. The earlier290 device Debug install is separate from the291 Release archive and TestFlight installation. App Store submission is outside scope.

## Changes

- Align the compiled English deletion warning with its catalog source so authored Korean clearly states that original videos and separate exported SRT/MOV are preserved. Candidate 290 exposed a stale English constant during its actual confirmation screen; no project was deleted.

- Offer confirmed deletion for group and individual project entries. Group deletion includes its native child projects; original videos and separate exported SRT/MOV files are kept.
- Resolve bookmarks before deletion and allow a listed managed FCPXML whose filename differs from its folder. Delete its document/assets rather than removing unrelated files from the folder.
- Purge deleted group/child identities from both recent openings and the registered group catalog.
- Serialize group deletion with queue publication. Persist a deleted-group marker and per-child edit generation so late saves and cold restore cannot recreate deleted projects. Stop the matching run and invalidate delayed editor saves.
- Retain the previous queue import, latest-main-setting, paired output and original-folder/Photos MOV contracts. Existing user queues are not resumed or deleted automatically.

## Evidence status

- Candidate 290/source f2b1ede311f4c5a989999969f6b330d87f33eb90 completed device Debug build, development install/actual Help SHA, signed archive/export, upload/VALID/INTERNAL_ONLY, Internal group/tester API and browser readbacks and actual iPad TestFlight installation/launch/Help SHA. Browser tester readback reports installed290. Retained app was replaced with a new Taption.app installation path; CoreDevice still reports builtByDeveloper=true, so that attribute alone is not used as proof of distribution origin.
- Candidate 290 actual group context menu had an enabled Delete action and opened its confirmation. The message remained stale English describing media deletion; source/catalog comparison isolated the compiled AppUIStrings literal. Confirmation was dismissed and user groups were not deleted. Matching the literal is the only additional app change for291. Source/catalog equality with a stale-literal negative control and localization check passed.
- Candidate291/source316b766a7c701aea8f1ad4d4f3d7b2efb36c8630 completed main push and signed archive/export. The IPA is137699218 bytes/SHA256 dd5cbb1515fd18218ff92bf86e64c0cff5fc0d1b4b057763f828e24877a7a8df and contains the catalog-matching compiled warning. Upload exited0; ASC build5b4e2e57-4d2c-4d89-930e-fa1717f23507 is VALID/INTERNAL_ONLY. Internal group/tester API and browser screenshots show291 available and the tester installed00.02.87(291). Authored ko/en-US notes were read back.
- Actual iPad TestFlight selection/install, new Taption.app URL, registry291 and Help version/full sourceSHA match the admitted archive. CoreDevice still reports builtByDeveloper=true; that flag alone is not used as distribution-origin evidence. TestFlight automatic updates were restored to the original enabled value after the previous-build installation.
- Candidate291 group Delete was enabled/hittable. Its actual Korean confirmation now explicitly preserves original videos and exported SRT/MOV and includes group children in native-project deletion. The confirmation was dismissed; zero actual projects were deleted.
- Candidate291 physical-r2 command transport failed1/1 with a TestFlight snapshot timeout during the installer transition; this is not a product deletion/crash verdict. After installation, physical-r3 executed exactly RemoteControlUITests/testRemoteControlSession():1 executed/1 passed/0 failed/0 skipped, quit/exit0 and owner lock released. The reused253 UI command host is distinct from the291 app; no new deletion unit test execution is claimed.
- Original57/78 user queues are byte-equivalent JSON before development/290 installation and after actual291 TestFlight install, stopped with automatic foreground resume disabled. Candidate291 delivery, warning, transport and preservation evidence is recorded under ios/Reports/PRJ006F339/physical-r3/ and ios/Reports/REL006D338/. Later documentation commits do not replace the embedded291 app sourceSHA.
- Final documentation/version/catalog/checkpoint and whitespace checks passed. The delivery record and continuation prompt update only temp.md, test.md and this active release note. GitHub main was reported unprotected and Actions had zero runs; absence of CI is not a CI pass. Final documentation commit/push/clean readback is retained in REL006D338/final-git-readback.json.
- Actual deletion, cold reopen, permission-loss/partial-delete retry and newly edited-child republishing require physical observation. Do not delete the owner's real groups to manufacture this evidence.

## Current gates

- QUE005B337 normal289/d359 actual two-SD-input whole background completion failed0/2. Preparation paused for0025;0034 completed VAD after entering background then paused before recognition. Foreground controls completed2/2. Continued-processing submit/handler and GPU signing entitlement were present; raw supportedResources and the second foreground-return process change remain unmeasured. This candidate does not fix that background gate.
- Prior actual 0005–0007 foreground outputs have retained SRT/MOV hashes, actual app-project SRT readback, duration difference at most0.234ms and decoded alpha. SD Files showed the three MOV names. External MOV full-byte hashes, original full hashes, listening, long Photos, resource/frame budget and other temp.md gates remain OPEN. Do not resume the remaining57-file queue automatically.
- Installation/registry, actual version/full-SHA screen, TestFlight VALID, Internal group/tester API and browser readbacks, and TestFlight-client install/launch are distinct delivery gates.
