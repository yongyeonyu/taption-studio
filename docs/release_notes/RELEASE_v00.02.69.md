# Taption 00.02.69 (273)

- Release app version: `00.02.69`
- Document version: `00.02.69-ios`
- App build number: `273`
- Delivery request: `ALL004E311` / `COR004F310`: main commit/push, TestFlight and iPad.
- Candidate source: recorded before delivery in `ios/Reports/ALL004E311/followup-273/`. Evidence-only commits are separate from app source.

## Changes

- Dismiss current correction suggestions without immediately showing stored alternatives for the same word. Preserve observation history and permit a new confirmed edit to suggest the word again.
- Preserve correction-field and button accessibility identities inside the AI host.
- Retain272's word-only correction learning, original recognition assets, frozen queue settings, group/individual projects, queue cancellation and portrait layout.
- Physical UI harness supports switching to the TestFlight app; this is test infrastructure, not a product feature.

## Evidence status

- Prior272: focused iPad19/19 and Mac static76/76 PASS; real Apple English teh→the example approved. These do not prove273's changed dismissal or UI owner.
- Prior272 physical RemoteControlUITests/testRemoteControlSession() host1/1 PASS. Installed full SHA, portrait three-card viewport, minimized bottom position, repeated toggle/rotation, one-direction queue scrolling and stopped Cancel enabled were observed. Host PASS is not an aggregate product verdict.
- Prior272 ASC VALID/Internal group and tester API plus Chrome screens read back. Target iPad TestFlight installation/origin is still separate.
- Observed272 dismissal/AX defects and restored suggestion history are preserved under Reports/ALL004E311/;738 observations and10 prior dismissals retained.
- 273 focused iPad27/27 PASS,0 failed/0 skipped; four requested suites/checkpoint and both new dismissal regressions matched. Frozen source hashes unchanged. Repository-file source checks were not run on iPad. This dirty-source test run is not a clean install-source claim.
- OPEN273: clean candidate developer build/signing/install/full-SHA, changed correction UI, archive/upload/VALID/Internal group/tester screens and TestFlight iPad install/launch.
- OPEN: recognition-original project save/reopen, real human correction/application/Undo, Korean/English AI quality/listening, group edited-child roundtrip, active queue cancellation/completed archival, performance/memory/thermal/background, external Files/Photos bytes and actual decoded alpha.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4s, including original lossless/A/V/proxy linkage. No simulator restoration.
