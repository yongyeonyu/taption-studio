# Taption 00.02.85 (289)

- Release app version: `00.02.85`
- Document version: `00.02.85-ios`
- App build number: `289`
- Requests: `QUE005F335`, `QUE005S332`.
- Intended delivery: development iPad installation and the approved SD DCIM/DJI_001 MP4 queue run; REL006D338 now authorizes main commit/push, same-candidate iPad reinstall and first289 Internal-only TestFlight upload. Known background and other physical gates remain OPEN.

## Changes

- Keep the queue panel mounted while an empty queue awaits filename-extension selection, so its existing selection sheet can appear for the first MP4/LRF batch.
- Preserve dismissal precedence, deferred admission until the user's choice, cancellation, late-choice rejection and explicit Start. Existing cards and original/derived media are preserved.
- Retain the preceding admission metadata timeout/logging, latest main Auto Caption settings, paired output names, managed project SRT and original-folder/Photos MOV contracts.

## Evidence status

- Clean main app source `d3594d337401a4b2b2fe27c9bed3275904534668`. Exact7 requested focused selectors executed7/passed7/failed0/skipped0 in focused-unit-r1.xcresult. Normal build/signing/test-plugin absence/install/registry and actual Help version/full-SHA readback were verified. Candidate evidence: `ios/Reports/QUE005F335/`.
- Actual extension choice admitted MP457 with no auto-start. Explicit Start produced active Pause and froze one main-settings fingerprint across57 items. The empty-queue extension UI defect is closed. The first2 source reads failed before recognition; a second actual Resume after native SD return also failed0003/0004. Explicit Pause/active Resume retained failed4/paused1/ready52, generated0/57.
- Physical-r5 and physical-r6 each executed1/passed1 exact RemoteControlUITests/testRemoteControlSession() in separate xcresults, then quit/exit0/released their locks. The reused253 command runner is separate from normal289 app identity; command-runner PASS does not prove generation.
- QUE005V336 capture-only selectors executed1/passed1 in each of three separate probe-r1/r2/r3a xcresults; probe-r3 failed temporary diagnostic compilation and executed0. Original test source and the identical signed normal289 binary were restored. Registry readback00.02.85/289 and prior78 items/20 successful-noSpeech records are preserved.

## Current observed delivery

- After the owner confirmed SD reconnection and normal MP4 opening, physical-r7 verified explicit Resume and active Pause. Main settings were VAD + Auto Caption with cut analysis off. The owner then limited this run to approximately three MOVs and requested Stop; the remaining full run belongs to the owner and must not auto-resume.
- 0005/0006/0007 completed with 19/24/16 subtitles. Native Files independently showed the three `_자막.mov` names and sizes in SD DCIM/DJI_001. Retained MOV/SRT hashes match queue proofs; the three actual App Documents/project SRT files match retained SRT hashes. This run does not deliver SRT to SD.
- Apple decoding found transparent and nonzero alpha in all three retained MOVs. Durations are 78.611667/90.09/56.956667 seconds, within 0.234ms of source duration; SRT counts/ranges were checked. The HEVC alpha files use 24/30/22 held subtitle-state samples, not source-FPS constant frame counts.
- Explicit Pause, Stop/dismissal, group reopen without running, editable main settings and final stopped/resumeOnForeground false were observed. Final states: completed3/failed4/paused1/ready49, with no new failures in r7. All57 IDs, preceding four failures and prior78 items/20 successful-noSpeech records are preserved.
- Physical-r7 exact TaptionUITests/RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0, then quit/exit0/released its lock. Actual normal289 Help full SHA matched d3594d337401a4b2b2fe27c9bed3275904534668. Evidence: ios/Reports/QUE005S332/physical-r7/verdict.json, outputs/decoded-alpha and actual SD/Stop/settings/identity readbacks.

## Current gates

- QUE005B337 verified two actual SD MP4s (23.891/20.320 seconds) on normal289 with explicit Resume/active Pause and actual Files foreground/background scene timestamps. Whole background completion failed0/2: preparation paused for0025; VAD completed in background for0034, then recognition handoff paused. Continued-processing registration/submission/handler start occurred and expiration was false. Foreground controls completed2/2 with4/7 captions, retained MOV/SRT proofs and actual project SRT hashes; Apple decoded real alpha and duration difference was at most0.534ms. First/second final cut-analysis settings differ, so this is not a uniform-settings A/B.
- Signed GPU entitlement is present; the effective background-GPU guard is inferred false from current code and observations. Raw supportedResources/request/handler state is unmeasured. A second foreground return started a new process session, restored paused and required explicit Resume; termination cause remains OPEN. Empty filtered crash listing is not absence-of-crash proof. Full background recognition/render/save, direct resource-state measurement and new SD MOV external readback remain OPEN. Evidence: ios/Reports/QUE005B337/physical-r1/verdict.json and exact event/queue/UI/artifact records.
- B337 closed its completed2 test panel and explicitly restored the preceding57 group stopped/resumeOnForeground false. All57 and prior78 item records match r7 baselines. Exact TaptionUITests/RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0, then quit/exit0/released its lock; command transport PASS does not pass the background product gate. Normal app source/version is unchanged.
- SD/provider availability varied before reconnection; root cause among hardware/power/filesystem/OS remains unclassified. Three successful items do not establish a permanent fix or deterministic alias/codec defect.
- No57-file generation proof is claimed. External SD MOV full-byte/hash readback, original full hashes, listening/recognition accuracy, long Photos, group-theme contrast, resource/frame-budget and other physical gates remain OPEN.
- Use physical-r7/verdict.json and queue-final-stopped/prior-final as latest evidence. The remaining full queue is stopped for the owner's settings; do not resume or retry automatically. Source/build, command execution, installation and product output remain separate gates.
