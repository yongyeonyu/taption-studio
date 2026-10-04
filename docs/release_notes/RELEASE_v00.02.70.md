# Taption 00.02.70 (274)

- Release app version: `00.02.70`
- Document version: `00.02.70-ios`
- App build number: `274`
- Delivery request: `ALL004E311` / `COR004F310`: main commit/push, TestFlight and iPad.
- Candidate source: recorded before delivery in `ios/Reports/ALL004E311/followup-274/`. Evidence-only commits are separate from app source.

## Changes

- Dismiss current correction suggestions without immediately showing stored alternatives for the same word. Preserve observation history and permit a new confirmed edit to suggest the word again.
- Preserve correction-field and button accessibility identities at both the AI host and correction editor roots.
- Retain272's word-only correction learning, original recognition assets, frozen queue settings, group/individual projects, queue cancellation and portrait layout.
- Physical UI harness supports switching to the TestFlight app; this is test infrastructure, not a product feature.

## Evidence status

- Prior272: focused iPad19/19 and Mac static76/76 PASS; real Apple English teh→the example approved. These do not prove273's changed dismissal or UI owner.
- Prior272 physical RemoteControlUITests/testRemoteControlSession() host1/1 PASS. Installed full SHA, portrait three-card viewport, minimized bottom position, repeated toggle/rotation, one-direction queue scrolling and stopped Cancel enabled were observed. Host PASS is not an aggregate product verdict.
- Prior272 ASC VALID/Internal group and tester API plus Chrome screens read back. Target iPad TestFlight installation/origin is still separate.
- Observed272 dismissal/AX defects and restored suggestion history are preserved under Reports/ALL004E311/;738 observations and10 prior dismissals retained.
- Prior273 focused iPad27/27 PASS,0 failed/0 skipped; four requested suites/checkpoint and both new dismissal regressions matched. Unchanged correction-core/view-model26 tests are reusable by source identity;274's version checkpoint is separate. Repository-file source checks were not run on iPad.
- Prior273 signed development install and full-SHA readback1838b677f95282099fef16b55bf8ec7ba501fe84 PASS. Physical host1/1 and Dismiss All fixture behavior PASS, while editor-root child identifiers still failed. No273 archive/upload was attempted;274 adds the remaining root containment.
- 274 named versionMatchesCurrentReleaseCheckpoint()1/1 PASS,0 failed/0 skipped; frozen source matched. Editor-root containment static assertion/negative control PASS, separate from actual child-ID UI proof.
- OPEN274: clean candidate developer build/signing/install/full-SHA, correction fields/Add UI, archive/upload/VALID/Internal group/tester screens and TestFlight iPad install/launch.
- OPEN: recognition-original project save/reopen, real human correction/application/Undo, Korean/English AI quality/listening, group edited-child roundtrip, active queue cancellation/completed archival, performance/memory/thermal/background, external Files/Photos bytes and actual decoded alpha.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4s, including original lossless/A/V/proxy linkage. No simulator restoration.
