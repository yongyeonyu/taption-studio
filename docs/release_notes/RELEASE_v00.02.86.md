# Taption 00.02.86 (290)

- Release app version: `00.02.86`
- Document version: `00.02.86-ios`
- App build number: `290`
- Requests: `PRJ006F339`, `REL006D338`.
- Intended delivery: main commit/push, development iPad install and Internal-only TestFlight. App Store submission is outside scope.

## Changes

- Offer confirmed deletion for group and individual project entries. Group deletion includes its native child projects; original videos and separate exported SRT/MOV files are kept.
- Resolve bookmarks before deletion and allow a listed managed FCPXML whose filename differs from its folder. Delete its document/assets rather than removing unrelated files from the folder.
- Purge deleted group/child identities from both recent openings and the registered group catalog.
- Serialize group deletion with queue publication. Persist a deleted-group marker and per-child edit generation so late saves and cold restore cannot recreate deleted projects. Stop the matching run and invalidate delayed editor saves.
- Retain the previous queue import, latest-main-setting, paired output and original-folder/Photos MOV contracts. Existing user queues are not resumed or deleted automatically.

## Evidence status

- Source review identified the group/child UI exclusion, generic-only storage deletion, catalog omission and raw-path deletion. The first device Debug compilation passed before the final publication-generation guard. Localization catalog/resource check passed. Candidate build/sign/install/Help SHA, archive/upload and Internal group/tester readbacks are pending; they must be recorded separately under ios/Reports/PRJ006F339/ and ios/Reports/REL006D338/.
- No new automated test execution is claimed for deletion. Existing 289 focused7 selectors and earlier SD source/output proofs remain evidence for their recorded source/input, not proof of this deletion change. Current user 57/78 queues and output records must remain unchanged.
- Actual deletion, cold reopen, permission-loss/partial-delete retry and newly edited-child republishing require physical observation. Do not delete the owner's real groups to manufacture this evidence.

## Current gates

- QUE005B337 normal289/d359 actual two-SD-input whole background completion failed0/2. Preparation paused for0025;0034 completed VAD after entering background then paused before recognition. Foreground controls completed2/2. Continued-processing submit/handler and GPU signing entitlement were present; raw supportedResources and the second foreground-return process change remain unmeasured. This candidate does not fix that background gate.
- Prior actual 0005–0007 foreground outputs have retained SRT/MOV hashes, actual app-project SRT readback, duration difference at most0.234ms and decoded alpha. SD Files showed the three MOV names. External MOV full-byte hashes, original full hashes, listening, long Photos, resource/frame budget and other temp.md gates remain OPEN. Do not resume the remaining57-file queue automatically.
- Installation/registry, actual version/full-SHA screen, TestFlight VALID, Internal group/tester API and browser readbacks, and TestFlight-client install/launch are distinct delivery gates.
