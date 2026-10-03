# Taption 00.02.65 (269)

- Release app version: `00.02.65`
- Document version: `00.02.65-ios`
- App build number: `269`
- Delivery request: `COL003I303`; local main commit and iPad development validation. Distribution remains a separate gate. Help and iPhone are deferred.
- Candidate source: `1475bb11a59f8345ac05efee3c600d08756af80d`, clean main admission recorded in `ios/Reports/COL003I303/candidate269-source.json` before the build. Subsequent evidence-only commits do not change installed app provenance.

## Changes

- Persist a collection manifest and native child projects; preserve edits on card switching and selected reanalysis. Restart keeps edited cuts and takes the latest main Auto Caption settings.
- Resolve validated LRF proxies to linked camera originals with exact frame/time correspondence. Unlinked additional proxies fail safely.
- Offer individual, combined or both cut exports from completed visible queue cards. Use immutable edited inputs and preserve source access until export finishes.
- Write ordinal-reserved `_cut_01.mov` and matching SRT; share soft-caption/SRT normalization and clamp captions before child timeline offsetting.
- Preserve exact mixed-frame-rate timeline offsets and audio speed. Mixed formats use flattened reencoding with aspect-preserving composition. Smart-cut copies eligible GOPs and reencodes boundaries; it does not promise byte-lossless output.
- Show iPad cut-export progress and cancellation using the live queue presentation owner. Preserve partial outputs and their journal on cancellation or failure.

## Evidence status

- Prior frozen source evidence: package9/9; app focused r5 51/51 and r7 36/36; cut integration44/44, review18/18 and two focused boundary/presentation checks1/1 each. These are separate cohorts and not a unique summed test count. Exact selectors and source hashes are retained in `ios/Reports/COL003I303/`.
- Combined r5:9 total,8 passed,0 failed,1 skipped; physical encoder confirmation was skipped on Simulator. Actual MOV rendering and audio sync remain OPEN.
- UI r2:2 executed,0 passed,2 failed because the requested portrait device orientation did not produce a portrait app window. Root cause and new cut-popup behavior remain OPEN.
- Candidate static version/document/localization validation PASS. Device build/sign/install/launch, registry and actual Help detail version/build/full SHA readback PASS for269 and the candidate source above.
- Physical source checks:4/4,0 failed/skipped. Exact checkpoint and three composition tests include actual hardware MOV rendering. Pulled output is H.264320x180/30fps/15frames/0.5s; this tiny render has no audio and does not prove camera-media audio sync.
- UI command host r2: exact RemoteControlUITests/testRemoteControlSession()1/1,0 failed/skipped. Newly compiled runner used after r1 failed automation-mode initialization before named test execution. Stale prior command response was excluded. Actual empty-editor portrait window1024x1366; queue-card style/popover validation remains OPEN.
- Original20LRF queue remains byte-identical after install and UI work. Evidence: `ios/Reports/COL003I303/device269-verdict.json` and `device269-summary.md`. No representative21-media output was run; no new push/upload is claimed.
- Read-only iPad preflight: current queue stopped/visible0/archived20, completed17/noSpeech3, preserved152,733byte queue hash. These are prior LRF references, not a verified21-camera-original inventory.
- OPEN: actual21 original/proxy linkage; individual/combined/both rendered output, decoded alpha where relevant, frame/FPS/duration/audio-sync/original-byte checks; external Files/Photos delivery; cut-export termination recovery; save/reopen; rotation/theme/large-font UI; listening/touch,120Hz/240Hz, memory/thermal/background expiration and external-editor roundtrip.
- No new TestFlight upload/ASC visibility/client install is established by this development candidate.
