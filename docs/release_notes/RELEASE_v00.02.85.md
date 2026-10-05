# Taption 00.02.85 (289)

- Release app version: `00.02.85`
- Document version: `00.02.85-ios`
- App build number: `289`
- Requests: `QUE005F335`, `QUE005S332`.
- Intended delivery: development iPad installation and the approved SD DCIM/DJI_001 MP4 queue run. No push or TestFlight upload in this cycle.

## Changes

- Keep the queue panel mounted while an empty queue awaits filename-extension selection, so its existing selection sheet can appear for the first MP4/LRF batch.
- Preserve dismissal precedence, deferred admission until the user's choice, cancellation, late-choice rejection and explicit Start. Existing cards and original/derived media are preserved.
- Retain the preceding admission metadata timeout/logging, latest main Auto Caption settings, paired output names, managed project SRT and original-folder/Photos MOV contracts.

## Evidence status

- Normal288/source bd56f61e6d3790472cde631f2f0f50302ca615dc remains the installed app at this cut. After the owner's SD remount, native Files and the app picker displayed DCIM/DJI_001 consistently. Actual admission reads171/171 resolved with video tracks, MP457/LRF57, cancelled0/unresolved0, max136ms. Generation stayed at0 because the empty panel hid the extension-selection host.
- Same physical-r4.xcresult exact RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0. The app was safely relaunched, Files was enabled, and the runner quit/exit0/released its lock before source edits. Command-runner PASS does not prove queue generation.
- Pre-cut generic-r1 build-for-testing passed, named tests executed0. The final test-only dismissal assertion was adjusted afterward; the candidate's focused build/execution must validate that source.
- Required candidate gates: exact7 requested metadata-independent admission/cancel/checkpoint selectors; clean source normal build/sign/install/registry and actual Help version/full-SHA readback; actual first-import extension sheet, MP457 selection, frozen main settings and active Pause/progress after Start; terminal states and external SRT/MOV byte/hash/timing/decoded-alpha with original preservation.
- Existing prior78-item queue and20 successful/noSpeech records, touch/listening, long Photos, prominent group-theme contrast, resource/frame-budget and other physical gates remain OPEN unless separately proved.
- Candidate source and focused evidence: `ios/Reports/QUE005F335/`. SD navigation, admission and actual processing: `ios/Reports/QUE005S332/`. The preceding288 note is retained in the new fix report and Git.
- No289 installation,57-file generation or external output has been proved at this cut.
